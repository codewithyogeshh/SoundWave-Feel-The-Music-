import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:soundwave/features/library/services/library_storage_service.dart';
import 'package:soundwave/features/online/presentation/downloads_screen.dart';
import 'package:soundwave/features/online/services/download_service.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/audio_handler.dart';
import 'package:soundwave/shared/providers/download_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/online_music_provider.dart';

class _QueuedDownloadNotifier extends DownloadNotifier {
  _QueuedDownloadNotifier(this._song);

  final SongModel _song;

  @override
  DownloadState build() {
    return DownloadState(queuedSongs: [_song]);
  }
}

Stream<List<int>> _brokenStream(List<int> first) async* {
  yield first;
  throw const SocketException('connection reset');
}

Future<File> _partFile(String songId) async {
  final dir = await DownloadService.getInAppDirectory();
  return File(
    '${dir.path}/${DownloadService.sanitizeIdForFile(songId)}_320k.m4a.part',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('soundwave_download_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (call) async => tempDir.path);
  });

  tearDown(() async {
    DownloadService.clientFactory = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  const queuedSong = SongModel(
    id: 'queued_song_1',
    title: 'Queued Track',
    artist: 'Test Artist',
    duration: Duration(minutes: 3),
    audioPath: '/tmp/queued_song_1.m4a',
    sourceType: AudioSourceType.file,
  );

  group('Download queue provider', () {
    test('enqueue adds a song and ignores duplicates', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      container.read(downloadProvider.notifier).enqueue(queuedSong);

      expect(container.read(downloadProvider).queuedSongs, [queuedSong]);
      expect(container.read(downloadProvider).queue, [queuedSong]);

      container.read(downloadProvider.notifier).enqueue(queuedSong);
      expect(container.read(downloadProvider).queuedSongs.length, 1);
    });

    test('cancel removes a queued song', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      container.read(downloadProvider.notifier).enqueue(queuedSong);
      expect(container.read(downloadProvider).queuedSongs, [queuedSong]);

      await container.read(downloadProvider.notifier).cancel(queuedSong.id);

      expect(container.read(downloadProvider).queuedSongs, isEmpty);
      expect(container.read(downloadProvider).activeDownloads, isEmpty);
    });

    test('failed downloads keep storage totals accurate', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      const existingSong = SongModel(
        id: 'existing_download',
        title: 'Existing Download',
        artist: 'Test Artist',
        duration: Duration(minutes: 2),
        audioPath: '/tmp/missing_existing_download.m4a',
        sourceType: AudioSourceType.file,
        isLocal: true,
        fileSize: 2048,
      );
      await container
          .read(libraryProvider.notifier)
          .addDownloadedSong(existingSong);
      await container.read(downloadProvider.notifier).refreshStorageUsage();
      expect(container.read(downloadProvider).storageUsageBytes, 2048);

      final result = await container
          .read(downloadProvider.notifier)
          .downloadSong(
            const SongModel(
              id: 'broken_download',
              title: 'Broken Download',
              artist: 'Test Artist',
              duration: Duration(minutes: 1),
              audioPath: '',
              sourceType: AudioSourceType.network,
            ),
            destination: DownloadDestination.inApp,
          );

      expect(result.success, isFalse);
      expect(container.read(downloadProvider).storageUsageBytes, 2048);
    });

    test('processQueue returns zero for an empty queue', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(downloadProvider.notifier)
          .processQueue();
      expect(result, 0);
      expect(container.read(downloadProvider).queuedSongs, isEmpty);
    });
  });

  group('Resumable downloads', () {
    test('resumes a dropped transfer from the bytes on disk', () async {
      final bytes = utf8.encode('abcdefghij');
      final checksum = base64Encode(md5.convert(bytes).bytes);
      final ranges = <String?>[];

      DownloadService.clientFactory = () => MockClient.streaming((
        request,
        _,
      ) async {
        ranges.add(request.headers['Range']);
        if (ranges.length == 1) {
          return http.StreamedResponse(
            _brokenStream(bytes.sublist(0, 4)),
            200,
            contentLength: bytes.length,
            headers: {'content-md5': checksum},
          );
        }
        final start = int.parse(
          RegExp(r'bytes=(\d+)-')
              .firstMatch(request.headers['Range']!)!
              .group(1)!,
        );
        final tail = bytes.sublist(start);
        return http.StreamedResponse(
          Stream.value(tail),
          206,
          contentLength: tail.length,
          headers: {
            'content-range': 'bytes $start-${bytes.length - 1}/${bytes.length}',
            'content-md5': checksum,
          },
        );
      });

      const song = SongModel(
        id: 'resume_song',
        title: 'Resume Song',
        artist: 'Test Artist',
        duration: Duration(minutes: 1),
        audioPath: 'https://example.com/resume.m4a',
        sourceType: AudioSourceType.network,
      );

      final result = await DownloadService.downloadSong(
        song,
        destination: DownloadDestination.inApp,
      );

      expect(result.success, isTrue, reason: result.error);
      // The first attempt starts at zero; the retry asks for the missing tail.
      expect(ranges, [null, 'bytes=4-']);
      expect(await File(result.savedPath!).readAsBytes(), bytes);
    });

    test('retries a server error and verifies the checksum', () async {
      final bytes = utf8.encode('retry-bytes');
      final checksum = base64Encode(md5.convert(bytes).bytes);
      var attempts = 0;

      DownloadService.clientFactory = () => MockClient.streaming((
        request,
        _,
      ) async {
        attempts++;
        if (attempts == 1) {
          return http.StreamedResponse(const Stream<List<int>>.empty(), 503);
        }
        return http.StreamedResponse(
          Stream.value(bytes),
          200,
          contentLength: bytes.length,
          headers: {'content-md5': checksum},
        );
      });

      const song = SongModel(
        id: 'retry_song',
        title: 'Retry Song',
        artist: 'Test Artist',
        duration: Duration(minutes: 1),
        audioPath: 'https://example.com/retry.m4a',
        sourceType: AudioSourceType.network,
      );

      final result = await DownloadService.downloadSong(
        song,
        destination: DownloadDestination.inApp,
      );

      expect(result.success, isTrue, reason: result.error);
      expect(attempts, 2);
      expect(await File(result.savedPath!).readAsBytes(), bytes);
    });

    test('rejects a file whose checksum does not match', () async {
      final bytes = utf8.encode('corrupt-bytes');
      final wrong = base64Encode(md5.convert(utf8.encode('other')).bytes);
      var attempts = 0;

      DownloadService.clientFactory = () =>
          MockClient.streaming((request, _) async {
            attempts++;
            return http.StreamedResponse(
              Stream.value(bytes),
              200,
              contentLength: bytes.length,
              headers: {'content-md5': wrong},
            );
          });

      const song = SongModel(
        id: 'checksum_song',
        title: 'Checksum Song',
        artist: 'Test Artist',
        duration: Duration(minutes: 1),
        audioPath: 'https://example.com/checksum.m4a',
        sourceType: AudioSourceType.network,
      );

      final result = await DownloadService.downloadSong(
        song,
        destination: DownloadDestination.inApp,
      );

      expect(result.success, isFalse);
      expect(result.error, contains('checksum'));
      expect(attempts, DownloadService.maxDownloadAttempts);
      expect(await (await _partFile('checksum_song')).exists(), isFalse);
    });

    test('processQueue downloads a queued song and clears the queue', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final bytes = utf8.encode('queue-bytes');
      DownloadService.clientFactory = () =>
          MockClient.streaming((request, _) async {
            return http.StreamedResponse(
              Stream.value(bytes),
              200,
              contentLength: bytes.length,
              headers: {'content-md5': base64Encode(md5.convert(bytes).bytes)},
            );
          });

      const song = SongModel(
        id: 'queue_download_song',
        title: 'Queue Download',
        artist: 'Test Artist',
        duration: Duration(minutes: 2),
        audioPath: 'https://example.com/queue.m4a',
        sourceType: AudioSourceType.network,
      );

      container.read(downloadProvider.notifier).enqueue(song);
      expect(container.read(downloadProvider).queuedSongs.length, 1);

      final succeeded = await container
          .read(downloadProvider.notifier)
          .processQueue();

      expect(succeeded, 1);
      expect(container.read(downloadProvider).queuedSongs, isEmpty);
      expect(
        container.read(libraryProvider).downloadedSongs.map((s) => s.id),
        contains(song.id),
      );
    });

    test('a failed download stays available for retry', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      DownloadService.clientFactory = () =>
          MockClient.streaming((request, _) async {
            return http.StreamedResponse(const Stream<List<int>>.empty(), 404);
          });

      const song = SongModel(
        id: 'failed_download_song',
        title: 'Failed Download',
        artist: 'Test Artist',
        duration: Duration(minutes: 2),
        audioPath: 'https://example.com/missing.m4a',
        sourceType: AudioSourceType.network,
      );

      container.read(downloadProvider.notifier).enqueue(song);
      final succeeded = await container
          .read(downloadProvider.notifier)
          .processQueue();

      expect(succeeded, 0);
      expect(container.read(downloadProvider).queuedSongs, isEmpty);
      expect(
        container.read(downloadProvider).retryableSongs.map((s) => s.id),
        contains(song.id),
      );
    });
  });

  group('Download queue widget', () {
    testWidgets('queued tile shows retry and cancel controls', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);
      final audioHandler = SoundWaveAudioHandler();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageServiceProvider.overrideWithValue(storage),
            audioHandlerProvider.overrideWithValue(audioHandler),
            onlineTrendingProvider.overrideWith(
              (ref) async => const <SongModel>[],
            ),
            downloadProvider.overrideWith(
              () => _QueuedDownloadNotifier(queuedSong),
            ),
          ],
          child: const MaterialApp(home: DownloadsScreen()),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Queued Track'), findsOneWidget);
      expect(find.byTooltip('Retry'), findsOneWidget);
      expect(find.byTooltip('Cancel'), findsOneWidget);
      expect(find.byTooltip('Start now'), findsNothing);
    });
  });
}

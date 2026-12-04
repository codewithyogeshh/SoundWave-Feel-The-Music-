import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

      final result = await container.read(downloadProvider.notifier).processQueue();
      expect(result, 0);
      expect(container.read(downloadProvider).queuedSongs, isEmpty);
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
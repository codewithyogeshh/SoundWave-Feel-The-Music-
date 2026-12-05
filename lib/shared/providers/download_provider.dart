import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/features/online/services/download_service.dart';
import 'package:soundwave/features/library/services/library_storage_service.dart';
import 'package:soundwave/features/online/services/network_service.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';

class DownloadState {
  final Map<String, double> progressMap; // songId -> progress (0.0 to 1.0)
  final Set<String> activeDownloads; // songIds currently downloading
  final Map<String, SongModel> activeSongs; // songId -> song being downloaded
  final Map<String, String> failedDownloads; // songId -> error message
  final Map<String, SongModel> failedSongs; // songId -> song to retry
  final List<SongModel> queuedSongs; // songs waiting to be downloaded
  final int storageUsageBytes; // bytes used by completed downloads
  final int? freeStorageBytes; // free device bytes, if known
  final String? lastError;
  final bool waitingForWifi; // queue is paused by the Wi-Fi-only setting

  const DownloadState({
    this.progressMap = const {},
    this.activeDownloads = const {},
    this.activeSongs = const {},
    this.failedDownloads = const {},
    this.failedSongs = const {},
    this.queuedSongs = const [],
    this.storageUsageBytes = 0,
    this.freeStorageBytes,
    this.lastError,
    this.waitingForWifi = false,
  });

  bool isDownloading(String songId) => activeDownloads.contains(songId);

  /// Backwards/alternative names for the download queue.
  List<SongModel> get queue => queuedSongs;
  List<SongModel> get pendingSongs => queuedSongs;
  List<SongModel> get pendingDownloads => queuedSongs;
  bool isQueued(String songId) => queuedSongs.any((s) => s.id == songId);

  double getProgress(String songId) => progressMap[songId] ?? 0.0;

  /// Songs that finished with an error and can be retried.
  List<SongModel> get retryableSongs => failedSongs.values.toList();

  DownloadState copyWith({
    Map<String, double>? progressMap,
    Set<String>? activeDownloads,
    Map<String, SongModel>? activeSongs,
    Map<String, String>? failedDownloads,
    Map<String, SongModel>? failedSongs,
    List<SongModel>? queuedSongs,
    int? storageUsageBytes,
    int? freeStorageBytes,
    String? lastError,
    bool? waitingForWifi,
  }) {
    return DownloadState(
      progressMap: progressMap ?? this.progressMap,
      activeDownloads: activeDownloads ?? this.activeDownloads,
      activeSongs: activeSongs ?? this.activeSongs,
      failedDownloads: failedDownloads ?? this.failedDownloads,
      failedSongs: failedSongs ?? this.failedSongs,
      queuedSongs: queuedSongs ?? this.queuedSongs,
      storageUsageBytes: storageUsageBytes ?? this.storageUsageBytes,
      freeStorageBytes: freeStorageBytes ?? this.freeStorageBytes,
      lastError: lastError,
      waitingForWifi: waitingForWifi ?? this.waitingForWifi,
    );
  }
}

class DownloadNotifier extends Notifier<DownloadState> {
  Future<void> _persistChain = Future<void>.value();

  @override
  DownloadState build() {
    try {
      final pending = ref.read(storageServiceProvider).getDownloadQueue();
      if (pending.isNotEmpty) {
        return DownloadState(queuedSongs: pending);
      }
    } catch (_) {
      // Storage is unavailable in some isolated tests.
    }
    return const DownloadState();
  }

  LibraryStorageService? get _storage {
    try {
      return ref.read(storageServiceProvider);
    } catch (_) {
      return null;
    }
  }

  /// Persist pending + in-flight songs. The active track is written first so
  /// a cold start resumes the interrupted download before older queue items.
  void _persistQueue() {
    final storage = _storage;
    if (storage == null) return;
    final songs = <SongModel>[
      ...state.activeSongs.values,
      ...state.queuedSongs,
    ];
    // Serialize writes so a slower earlier save cannot overwrite the latest
    // queue state after a download finishes.
    _persistChain = _persistChain
        .then((_) => storage.saveDownloadQueue(songs))
        .catchError((_) {});
  }

  /// False only when the user enabled Wi-Fi-only downloads and the active
  /// transport is mobile data. Unknown transports (web/tests) are allowed.
  Future<bool> _canDownloadNow() async {
    var wifiOnly = false;
    try {
      wifiOnly = ref.read(wifiOnlyDownloadsProvider);
    } catch (_) {}
    if (!wifiOnly) return true;
    final onWifi = await NetworkService.isWifiOrEthernet();
    return onWifi ?? true;
  }

  static const String wifiOnlyMessage =
      'Wi-Fi only is on — connect to Wi-Fi to download';

  Future<DownloadResult> downloadSong(
    SongModel song, {
    required DownloadDestination destination,
  }) async {
    final songId = song.id;

    if (!await _canDownloadNow()) {
      state = state.copyWith(
        lastError: wifiOnlyMessage,
        waitingForWifi: true,
      );
      return const DownloadResult(
        success: false,
        error: wifiOnlyMessage,
      );
    }

    // Remember what this track already occupies so a retry/overwrite only
    // applies the difference instead of rescanning the whole library later.
    SongModel? previousDownload;
    for (final existing in ref.read(libraryProvider).downloadedSongs) {
      if (existing.id == songId) {
        previousDownload = existing;
        break;
      }
    }
    final previousBytes = previousDownload == null
        ? 0
        : await DownloadService.downloadedBytes(previousDownload);

    // Mark as downloading and clear any previous failure for this track.
    final queued = state.queuedSongs.where((s) => s.id != songId).toList();
    final active = Set<String>.from(state.activeDownloads)..add(songId);
    final progress = Map<String, double>.from(state.progressMap)..[songId] = 0.05;
    final activeSongs = Map<String, SongModel>.from(state.activeSongs)
      ..[songId] = song;
    final failed = Map<String, String>.from(state.failedDownloads)
      ..remove(songId);
    final failedSongs = Map<String, SongModel>.from(state.failedSongs)
      ..remove(songId);

    state = state.copyWith(
      activeDownloads: active,
      progressMap: progress,
      activeSongs: activeSongs,
      failedDownloads: failed,
      failedSongs: failedSongs,
      queuedSongs: queued,
      lastError: null,
      waitingForWifi: false,
    );
    _persistQueue();

    final result = await DownloadService.downloadSong(
      song,
      destination: destination,
      onProgress: (p) {
        final updatedProgress = Map<String, double>.from(state.progressMap)
          ..[songId] = p;
        state = state.copyWith(progressMap: updatedProgress);
      },
    );

    // Remove from active downloads
    final updatedActive = Set<String>.from(state.activeDownloads)..remove(songId);
    final remainingSongs = Map<String, SongModel>.from(state.activeSongs)
      ..remove(songId);
    final finalProgress = Map<String, double>.from(state.progressMap);

    Map<String, String> updatedFailed =
        Map<String, String>.from(state.failedDownloads);
    Map<String, SongModel> updatedFailedSongs =
        Map<String, SongModel>.from(state.failedSongs);

    var currentBytes = 0;
    if (result.success) {
      finalProgress[songId] = 1.0;
      if (result.downloadedSong != null) {
        // Save to library state & storage
        await ref
            .read(libraryProvider.notifier)
            .addDownloadedSong(result.downloadedSong!);
        currentBytes = await DownloadService.downloadedBytes(
          result.downloadedSong!,
        );
      }
    } else if (result.error == 'Download cancelled') {
      finalProgress.remove(songId);
      // A cancelled overwrite may have removed the old file; only count what
      // is still on disk for this track.
      if (previousDownload != null) {
        currentBytes = await DownloadService.downloadedBytes(previousDownload);
      }
    } else {
      finalProgress.remove(songId);
      updatedFailed[songId] = result.error ?? 'Download failed';
      updatedFailedSongs[songId] = song;
      if (previousDownload != null) {
        currentBytes = await DownloadService.downloadedBytes(previousDownload);
      }
    }

    // Apply only this track's difference rather than rescanning every
    // downloaded song after each attempt.
    await _applyStorageDelta(currentBytes - previousBytes);

    state = state.copyWith(
      activeDownloads: updatedActive,
      progressMap: finalProgress,
      activeSongs: remainingSongs,
      failedDownloads: updatedFailed,
      failedSongs: updatedFailedSongs,
      lastError: result.error,
      waitingForWifi: false,
    );
    _persistQueue();

    return result;
  }

  /// Cancel an in-flight or queued download.
  Future<void> cancel(String songId) async {
    DownloadService.cancelDownload(songId);

    final active = Set<String>.from(state.activeDownloads)..remove(songId);
    final progress = Map<String, double>.from(state.progressMap)..remove(songId);
    final activeSongs = Map<String, SongModel>.from(state.activeSongs)
      ..remove(songId);
    final queued = state.queuedSongs.where((s) => s.id != songId).toList();

    state = state.copyWith(
      activeDownloads: active,
      progressMap: progress,
      activeSongs: activeSongs,
      queuedSongs: queued,
      lastError: state.lastError,
    );
    _persistQueue();
  }

  /// Alias kept for callers/tests that use the longer name.
  Future<void> cancelDownload(String songId) => cancel(songId);
  Future<void> cancelDownloadSong(String songId) => cancel(songId);

  /// Add a song to the download queue without starting it immediately.
  void enqueue(SongModel song) {
    if (state.queuedSongs.any((s) => s.id == song.id) ||
        state.isDownloading(song.id)) {
      return;
    }
    state = state.copyWith(queuedSongs: [...state.queuedSongs, song]);
    _persistQueue();
  }

  void enqueueAll(Iterable<SongModel> songs) {
    final queuedIds = state.queuedSongs.map((s) => s.id).toSet();
    final toAdd = songs.where(
      (s) => !queuedIds.contains(s.id) && !state.isDownloading(s.id),
    );
    state = state.copyWith(queuedSongs: [...state.queuedSongs, ...toAdd]);
    _persistQueue();
  }

  void removeFromQueue(String songId) {
    state = state.copyWith(
      queuedSongs: state.queuedSongs.where((s) => s.id != songId).toList(),
    );
    _persistQueue();
  }

  void clearQueue() {
    state = state.copyWith(queuedSongs: const []);
    _persistQueue();
  }

  /// Process every queued download in order, respecting cancellation and the
  /// Wi-Fi-only setting. The queue shrinks one item at a time, so a process
  /// kill leaves the remaining items persisted for the next launch.
  Future<int> processQueue({
    DownloadDestination? destination,
  }) async {
    final DownloadDestination target =
        destination ?? ref.read(downloadDestinationProvider);
    if (state.queuedSongs.isEmpty) return 0;

    if (!await _canDownloadNow()) {
      state = state.copyWith(
        lastError: wifiOnlyMessage,
        waitingForWifi: true,
      );
      return 0;
    }
    state = state.copyWith(waitingForWifi: false);

    var succeeded = 0;
    while (state.queuedSongs.isNotEmpty) {
      final song = state.queuedSongs.first;
      if (DownloadService.isCancelled(song.id)) {
        removeFromQueue(song.id);
        continue;
      }
      final result = await downloadSong(song, destination: target);
      if (result.success) succeeded++;
      if (result.error == wifiOnlyMessage) break;

      // Defensive: downloadSong removes the song from the queue before starts.
      // If that ever changes, drop it here instead of looping forever.
      if (state.queuedSongs.any((s) => s.id == song.id)) {
        removeFromQueue(song.id);
      }
    }
    return succeeded;
  }

  /// Resume whatever was queued or interrupted when the app last stopped.
  Future<int> resumePending() async {
    if (state.queuedSongs.isEmpty) return 0;
    return processQueue();
  }

  Future<int> downloadQueue({DownloadDestination? destination}) =>
      processQueue(destination: destination);

  /// Downloads every song in a playlist (Spotify-like offline playlist).
  /// Songs already queued/downloading are skipped; returns the number that
  /// finished successfully.
  Future<int> downloadPlaylist(
    List<SongModel> songs, {
    DownloadDestination? destination,
  }) async {
    enqueueAll(songs);
    return processQueue(destination: destination);
  }

  /// Adjust the cached storage totals by [delta] bytes without touching the
  /// rest of the downloaded library.
  Future<void> _applyStorageDelta(int delta) async {
    final usage = (state.storageUsageBytes + delta).clamp(0, 1 << 62).toInt();
    final free = state.freeStorageBytes;
    final updatedFree = free == null
        ? null
        : (free - delta).clamp(0, 1 << 62).toInt();
    state = state.copyWith(
      storageUsageBytes: usage,
      freeStorageBytes: updatedFree,
    );
  }

  /// Refresh the storage usage numbers from the current downloaded library.
  Future<void> refreshStorageUsage() async {
    final songs = ref.read(libraryProvider).downloadedSongs;
    var total = 0;
    for (final song in songs) {
      total += await DownloadService.totalDownloadedBytes([song]);
    }
    final free = await DownloadService.deviceFreeBytes();
    state = state.copyWith(
      storageUsageBytes: total,
      freeStorageBytes: free,
    );
  }

  /// Alias used by screens that only want the byte total.
  Future<int> totalDownloadedBytes() async {
    await refreshStorageUsage();
    return state.storageUsageBytes;
  }

  /// Downloads [songs] one after another and returns how many succeeded.
  ///
  /// Sequential on purpose: parallel downloads on a phone connection mostly
  /// make every track slower and the progress bars jump around.
  Future<int> downloadMany(
    Iterable<SongModel> songs, {
    DownloadDestination? destination,
  }) async {
    final DownloadDestination target =
        destination ?? ref.read(downloadDestinationProvider);
    var succeeded = 0;
    for (final song in songs) {
      if (state.isDownloading(song.id)) continue;
      final result = await downloadSong(song, destination: target);
      if (result.success) succeeded++;
    }
    return succeeded;
  }

  Future<void> retry(SongModel song) async {
    await downloadSong(song, destination: ref.read(downloadDestinationProvider));
  }

  Future<void> retryAll() async {
    // Retries must land where the user chose, not always in app storage.
    final destination = ref.read(downloadDestinationProvider);
    for (final song in state.retryableSongs) {
      await downloadSong(song, destination: destination);
    }
  }

  Future<void> dismissFailure(String songId) async {
    final failed = Map<String, String>.from(state.failedDownloads)
      ..remove(songId);
    final failedSongs = Map<String, SongModel>.from(state.failedSongs)
      ..remove(songId);
    state = state.copyWith(failedDownloads: failed, failedSongs: failedSongs);
  }

  Future<void> removeDownload(SongModel song) async {
    await DownloadService.deleteDownload(song);
    await ref.read(libraryProvider.notifier).removeDownloadedSong(song.id);
    final finalProgress = Map<String, double>.from(state.progressMap)
      ..remove(song.id);
    final failed = Map<String, String>.from(state.failedDownloads)
      ..remove(song.id);
    final failedSongs = Map<String, SongModel>.from(state.failedSongs)
      ..remove(song.id);
    state = state.copyWith(
      progressMap: finalProgress,
      failedDownloads: failed,
      failedSongs: failedSongs,
    );
  }

  /// Removes several downloads in one pass, used by the batch action in the
  /// Downloads screen.
  Future<void> removeDownloads(Iterable<SongModel> songs) async {
    for (final song in songs) {
      await removeDownload(song);
    }
  }
}

final downloadProvider = NotifierProvider<DownloadNotifier, DownloadState>(
  DownloadNotifier.new,
);

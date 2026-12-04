import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/features/online/services/download_service.dart';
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
    );
  }
}

class DownloadNotifier extends Notifier<DownloadState> {
  @override
  DownloadState build() {
    return const DownloadState();
  }

  Future<DownloadResult> downloadSong(
    SongModel song, {
    required DownloadDestination destination,
  }) async {
    final songId = song.id;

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
    );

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
    );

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
  }

  void enqueueAll(Iterable<SongModel> songs) {
    final queuedIds = state.queuedSongs.map((s) => s.id).toSet();
    final toAdd = songs.where(
      (s) => !queuedIds.contains(s.id) && !state.isDownloading(s.id),
    );
    state = state.copyWith(queuedSongs: [...state.queuedSongs, ...toAdd]);
  }

  void removeFromQueue(String songId) {
    state = state.copyWith(
      queuedSongs: state.queuedSongs.where((s) => s.id != songId).toList(),
    );
  }

  void clearQueue() {
    state = state.copyWith(queuedSongs: const []);
  }

  /// Process every queued download in order, respecting cancellation.
  Future<int> processQueue({
    DownloadDestination? destination,
  }) async {
    final DownloadDestination target =
        destination ?? ref.read(downloadDestinationProvider);
    var succeeded = 0;
    final snapshot = List<SongModel>.from(state.queuedSongs);
    state = state.copyWith(queuedSongs: const []);
    for (final song in snapshot) {
      if (DownloadService.isCancelled(song.id)) continue;
      final result = await downloadSong(song, destination: target);
      if (result.success) succeeded++;
    }
    return succeeded;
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

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soundwave/core/constants/sample_music_data.dart';
import 'package:soundwave/features/library/models/playlist_model.dart';
import 'package:soundwave/features/player/models/song_model.dart';

/// Queue + position captured when the app last saved its playback state.
class SavedPlaybackSession {
  final List<SongModel> queue;
  final int index;
  final Duration position;

  const SavedPlaybackSession({
    required this.queue,
    required this.index,
    required this.position,
  });
}

class LibraryStorageService {
  static const String _keyPlaylists = 'sw_playlists';
  static const String _keyFavorites = 'sw_favorites';
  static const String _keyRecentlyPlayed = 'sw_recently_played';
  static const String _keyRecentlyPlayedSongs = 'sw_recently_played_songs';
  static const String _keyRecentlyPlayedTimes = 'sw_recently_played_at';
  static const String _keyRecentSearches = 'sw_recent_searches';
  static const String _keyTotalSongsPlayed = 'sw_stats_songs_played';
  static const String _keyUserProfile = 'sw_user_profile';
  static const String _keyAudioPrompted = 'sw_audio_prompted';
  static const String _keyLocalSongs = 'sw_local_songs_cache';
  static const String _keyDownloadedSongs = 'sw_downloaded_songs';
  static const String _keyLastQueue = 'sw_last_queue';
  static const String _keyLastIndex = 'sw_last_index';
  static const String _keyLastPositionMs = 'sw_last_position_ms';
  static const String _keyPlaybackSpeed = 'sw_playback_speed';
  static const String _keyPlaybackPitch = 'sw_playback_pitch';
  static const String _keySkipSilence = 'sw_skip_silence';
  static const String _keyPlaybackVolume = 'sw_playback_volume';
  static const String _keyAudioFadeMs = 'sw_audio_fade_ms';
  static const String _keyCrossfadeEnabled = 'sw_crossfade_enabled';
  static const String _keyCrossfadeMs = 'sw_crossfade_ms';
  static const String _keyDownloadDestination = 'sw_download_destination';
  static const String _keyDownloadQueue = 'sw_download_queue_v1';
  static const String _keyWifiOnlyDownloads = 'sw_wifi_only_downloads';
  static const String _keyListenedSeconds = 'sw_stats_listened_seconds';
  static const String _keyPauseOnUnplug = 'sw_pause_on_headphone_unplug';
  static const String _keyBatterySaver = 'sw_battery_saver';
  static const String _keyLiquidGlass = 'sw_liquid_glass';
  static const String _keyHighQualityStreams = 'sw_high_quality_streams';
  static const String _keyOfflineMode = 'sw_offline_mode';
  static const String _keyPauseOnLowBattery = 'sw_pause_on_low_battery';
  static const String _keyStopWhenSwipedAway = 'sw_stop_on_task_removed';
  static const String _keySleepTimerMinutes = 'sw_sleep_timer_minutes';
  static const String _keyShuffleEnabled = 'sw_shuffle_enabled';
  static const String _keyRepeatMode = 'sw_repeat_mode';
  static const String _keyLyricsCache = 'sw_lyrics_cache_v1';
  static const String _keyRomanizedLyricsCache = 'sw_romanized_lyrics_v1';
  static const String _keyTranslatedLyricsCache = 'sw_translated_lyrics_v1';
  static const String _keyLyricsTranslationLanguage = 'sw_lyrics_translation_language';
  static const String _keyLyricsOffsets = 'sw_lyrics_offsets_v1';
  static const String _keySkipCountsSongs = 'sw_skip_counts_songs';
  static const String _keySkipCountsArtists = 'sw_skip_counts_artists';
  static const String _keySkipCountsGenres = 'sw_skip_counts_genres';

  /// Enough lyrics for a long offline session without bloating preferences.
  static const int _lyricsCacheLimit = 150;

  final SharedPreferences _prefs;

  SharedPreferences get prefs => _prefs;

  LibraryStorageService(this._prefs);

  static Future<LibraryStorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LibraryStorageService(prefs);
  }

  // --- DOWNLOADED SONGS PERSISTENCE ---
  List<SongModel> getDownloadedSongs() {
    final raw = _prefs.getStringList(_keyDownloadedSongs);
    if (raw == null || raw.isEmpty) return [];
    try {
      return raw.map((str) => SongModel.fromJson(str)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDownloadedSong(SongModel song) async {
    final current = getDownloadedSongs();
    current.removeWhere((s) => s.id == song.id);
    current.insert(0, song);
    final raw = current.map((s) => s.toJson()).toList();
    await _prefs.setStringList(_keyDownloadedSongs, raw);
  }

  Future<void> removeDownloadedSong(String songId) async {
    final current = getDownloadedSongs();
    current.removeWhere((s) => s.id == songId);
    final raw = current.map((s) => s.toJson()).toList();
    await _prefs.setStringList(_keyDownloadedSongs, raw);
  }

  bool isSongDownloaded(String songId) {
    final current = getDownloadedSongs();
    return current.any((s) => s.id == songId);
  }

  // --- DOWNLOAD QUEUE PERSISTENCE ---
  /// Songs that were queued or in flight when the app last stopped. They are
  /// restored as a pending queue so a killed process does not lose them.
  List<SongModel> getDownloadQueue() {
    final raw = _prefs.getStringList(_keyDownloadQueue);
    if (raw == null || raw.isEmpty) return [];
    try {
      final unique = <String, SongModel>{};
      for (final entry in raw) {
        final song = SongModel.fromJson(entry);
        unique[song.id] = song;
      }
      return unique.values.toList(growable: false);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDownloadQueue(Iterable<SongModel> songs) async {
    final unique = <String, SongModel>{};
    for (final song in songs) {
      unique[song.id] = song;
    }
    await _prefs.setStringList(
      _keyDownloadQueue,
      unique.values.map((s) => s.toJson()).toList(),
    );
  }

  Future<void> clearDownloadQueue() async {
    await _prefs.remove(_keyDownloadQueue);
  }

  /// Downloads wait for a Wi-Fi/ethernet connection when this is enabled.
  bool getWifiOnlyDownloads() {
    return _prefs.getBool(_keyWifiOnlyDownloads) ?? true;
  }

  Future<void> setWifiOnlyDownloads(bool value) async {
    await _prefs.setBool(_keyWifiOnlyDownloads, value);
  }

  // --- LOCAL SONGS PERSISTENCE ---
  List<SongModel> getLocalSongs() {
    final raw = _prefs.getStringList(_keyLocalSongs);
    if (raw == null || raw.isEmpty) return [];
    try {
      return raw.map((str) => SongModel.fromJson(str)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveLocalSongs(List<SongModel> songs) async {
    final raw = songs.map((s) => s.toJson()).toList();
    await _prefs.setStringList(_keyLocalSongs, raw);
  }

  // --- LAST PLAYBACK SESSION (resume where the user left off) ---
  SavedPlaybackSession? getPlaybackSession() {
    final raw = _prefs.getStringList(_keyLastQueue);
    if (raw == null || raw.isEmpty) return null;
    try {
      final songs = raw.map((s) => SongModel.fromJson(s)).toList();
      if (songs.isEmpty) return null;
      final index = (_prefs.getInt(_keyLastIndex) ?? 0).clamp(
        0,
        songs.length - 1,
      );
      final positionMs = _prefs.getInt(_keyLastPositionMs) ?? 0;
      return SavedPlaybackSession(
        queue: songs,
        index: index,
        position: Duration(milliseconds: positionMs < 0 ? 0 : positionMs),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> savePlaybackSession({
    required List<SongModel> queue,
    required int index,
    required Duration position,
  }) async {
    if (queue.isEmpty) return;
    final safeIndex = index.clamp(0, queue.length - 1);
    await _prefs.setStringList(
      _keyLastQueue,
      queue.map((s) => s.toJson()).toList(),
    );
    await _prefs.setInt(_keyLastIndex, safeIndex);
    await _prefs.setInt(_keyLastPositionMs, position.inMilliseconds);
  }

  Future<void> clearPlaybackSession() async {
    await _prefs.remove(_keyLastQueue);
    await _prefs.remove(_keyLastIndex);
    await _prefs.remove(_keyLastPositionMs);
  }

  // --- PLAYBACK SPEED ---
  double getPlaybackSpeed() {
    final speed = _prefs.getDouble(_keyPlaybackSpeed) ?? 1.0;
    return speed.clamp(0.5, 2.5);
  }

  Future<void> savePlaybackSpeed(double speed) async {
    await _prefs.setDouble(_keyPlaybackSpeed, speed.clamp(0.5, 2.5));
  }

  // --- PLAYBACK PITCH ---
  double getPlaybackPitch() {
    final pitch = _prefs.getDouble(_keyPlaybackPitch) ?? 1.0;
    return pitch.clamp(0.5, 2.0);
  }

  Future<void> savePlaybackPitch(double pitch) async {
    await _prefs.setDouble(_keyPlaybackPitch, pitch.clamp(0.5, 2.0));
  }

  /// Whether ExoPlayer should jump over silent passages during playback.
  /// Android-only effect; defaults to off.
  bool getSkipSilenceEnabled() {
    return _prefs.getBool(_keySkipSilence) ?? false;
  }

  Future<void> setSkipSilenceEnabled(bool value) async {
    await _prefs.setBool(_keySkipSilence, value);
  }

  /// iOS-style translucent material surfaces (blur, translucency, highlights)
  /// across the app. Defaults to off to keep rendering cheap on low-end devices.
  bool getLiquidGlass() {
    return _prefs.getBool(_keyLiquidGlass) ?? false;
  }

  Future<void> setLiquidGlass(bool value) async {
    await _prefs.setBool(_keyLiquidGlass, value);
  }

  // --- PLAYBACK VOLUME ---
  double getPlaybackVolume() {
    final volume = _prefs.getDouble(_keyPlaybackVolume) ?? 1.0;
    return volume.clamp(0.0, 1.0);
  }

  Future<void> savePlaybackVolume(double volume) async {
    await _prefs.setDouble(_keyPlaybackVolume, volume.clamp(0.0, 1.0));
  }

  // --- PLAYLISTS ---
  List<PlaylistModel> getPlaylists() {
    final raw = _prefs.getStringList(_keyPlaylists);
    if (raw == null || raw.isEmpty) {
      final initial = SampleMusicData.initialPlaylists;
      savePlaylists(initial);
      return initial;
    }
    try {
      final loaded = raw
          .map((jsonStr) => PlaylistModel.fromJson(jsonStr))
          .toList();
      // Purge any legacy dummy playlists from earlier builds
      final cleaned = loaded
          .where(
            (p) =>
                p.id == 'pl_my_downloads' ||
                p.id == 'pl_my_favorites' ||
                p.isCustom,
          )
          .toList();

      if (cleaned.isEmpty) {
        final initial = SampleMusicData.initialPlaylists;
        savePlaylists(initial);
        return initial;
      }
      return cleaned;
    } catch (_) {
      return SampleMusicData.initialPlaylists;
    }
  }

  Future<void> savePlaylists(List<PlaylistModel> playlists) async {
    final raw = playlists.map((p) => p.toJson()).toList();
    await _prefs.setStringList(_keyPlaylists, raw);
  }

  // --- FAVORITES ---
  Set<String> getFavoriteIds() {
    final list = _prefs.getStringList(_keyFavorites);
    return list?.toSet() ?? <String>{};
  }

  Future<void> saveFavoriteIds(Set<String> ids) async {
    await _prefs.setStringList(_keyFavorites, ids.toList());
  }

  // --- RECENTLY PLAYED ---
  List<String> getRecentlyPlayedIds() {
    return _prefs.getStringList(_keyRecentlyPlayed) ?? [];
  }

  Future<void> addRecentlyPlayed(String songId) async {
    List<String> list = List.from(getRecentlyPlayedIds());
    list.remove(songId);
    list.insert(0, songId);
    if (list.length > 100) {
      list = list.sublist(0, 100);
    }
    await _prefs.setStringList(_keyRecentlyPlayed, list);
    await incrementTotalSongsPlayed();
  }

  /// Full songs (not just ids) so history also works for online tracks that
  /// are not in the device library.
  List<SongModel> getRecentlyPlayedSongs() {
    final raw = _prefs.getStringList(_keyRecentlyPlayedSongs);
    if (raw == null || raw.isEmpty) return [];
    try {
      return raw.map((str) => SongModel.fromJson(str)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addRecentlyPlayedSong(SongModel song) async {
    if (song.id.isEmpty) return;
    final current = getRecentlyPlayedSongs();
    current.removeWhere((s) => s.id == song.id);
    current.insert(0, song);
    final trimmed = current.length > 100 ? current.sublist(0, 100) : current;
    await _prefs.setStringList(
      _keyRecentlyPlayedSongs,
      trimmed.map((s) => s.toJson()).toList(),
    );
    // Remember when each track was played so the list can be grouped by day.
    final times = getRecentlyPlayedTimes();
    final keptIds = trimmed.map((s) => s.id).toSet();
    times.removeWhere((id, _) => !keptIds.contains(id));
    times[song.id] = DateTime.now().millisecondsSinceEpoch;
    await _saveRecentlyPlayedTimes(times);
    // Keeps the id list and play-count stats in step with the history.
    await addRecentlyPlayed(song.id);
  }

  /// Last played time (epoch millis) for every remembered song id.
  Map<String, int> getRecentlyPlayedTimes() {
    final raw = _prefs.getString(_keyRecentlyPlayedTimes);
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      final result = <String, int>{};
      decoded.forEach((key, value) {
        if (key is String && value is int) result[key] = value;
      });
      return result;
    } catch (_) {
      return <String, int>{};
    }
  }

  Future<void> _saveRecentlyPlayedTimes(Map<String, int> times) async {
    await _prefs.setString(_keyRecentlyPlayedTimes, jsonEncode(times));
  }

  Future<void> clearRecentlyPlayedSongs() async {
    await _prefs.remove(_keyRecentlyPlayedSongs);
    await _prefs.remove(_keyRecentlyPlayed);
    await _prefs.remove(_keyRecentlyPlayedTimes);
  }

  // --- SKIP TRACKING (plays shorter than 30 seconds) ---
  Map<String, int> getSkipCountsSongs() =>
      _readSkipCounts(_keySkipCountsSongs);

  Map<String, int> getSkipCountsArtists() =>
      _readSkipCounts(_keySkipCountsArtists);

  Map<String, int> getSkipCountsGenres() =>
      _readSkipCounts(_keySkipCountsGenres);

  Map<String, int> _readSkipCounts(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), (v as num).toInt()),
        );
      }
    } catch (_) {}
    return {};
  }

  Future<void> incrementSkipCount({
    required String songId,
    required String artist,
    required String genre,
  }) async {
    if (songId.isNotEmpty) {
      await _incrementSkipCount(_keySkipCountsSongs, songId);
    }
    final artistKey = artist.split(',').first.split('&').first.trim().toLowerCase();
    if (artistKey.isNotEmpty) {
      await _incrementSkipCount(_keySkipCountsArtists, artistKey);
    }
    final genreKey = genre.trim().toLowerCase();
    if (genreKey.isNotEmpty) {
      await _incrementSkipCount(_keySkipCountsGenres, genreKey);
    }
  }

  Future<void> _incrementSkipCount(String key, String id) async {
    final counts = _readSkipCounts(key);
    counts[id] = (counts[id] ?? 0) + 1;
    await _prefs.setString(key, jsonEncode(counts));
  }

  // --- RECENT SEARCHES ---
  List<String> getRecentSearches() {
    return _prefs.getStringList(_keyRecentSearches) ?? [];
  }

  Future<void> addRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    List<String> searches = List.from(getRecentSearches());
    searches.remove(trimmed);
    searches.insert(0, trimmed);
    if (searches.length > 20) {
      searches = searches.sublist(0, 20);
    }
    await _prefs.setStringList(_keyRecentSearches, searches);
  }

  Future<void> clearRecentSearches() async {
    await _prefs.remove(_keyRecentSearches);
  }

  // --- STATS ---
  int getTotalSongsPlayed() {
    return _prefs.getInt(_keyTotalSongsPlayed) ?? 0;
  }

  Future<void> incrementTotalSongsPlayed() async {
    final current = getTotalSongsPlayed();
    await _prefs.setInt(_keyTotalSongsPlayed, current + 1);
  }

  /// Total time music has actually been playing, kept across launches.
  int getListenedSeconds() {
    return _prefs.getInt(_keyListenedSeconds) ?? 0;
  }

  Future<void> addListenedSeconds(int seconds) async {
    if (seconds <= 0) return;
    await _prefs.setInt(
      _keyListenedSeconds,
      getListenedSeconds() + seconds,
    );
  }

  // --- PLAYBACK & BATTERY PREFERENCES ---

  /// Defaults to true: unplugging headphones has always paused playback.
  bool getPauseOnHeadphoneUnplug() {
    return _prefs.getBool(_keyPauseOnUnplug) ?? true;
  }

  Future<void> setPauseOnHeadphoneUnplug(bool value) async {
    await _prefs.setBool(_keyPauseOnUnplug, value);
  }

  /// How long the volume takes to rise/fall around playback, in milliseconds.
  /// 0 turns the fade off; the shipped default is 700 ms.
  int getAudioFadeMs() {
    return (_prefs.getInt(_keyAudioFadeMs) ?? 700).clamp(0, 5000);
  }

  Future<void> setAudioFadeMs(int value) async {
    await _prefs.setInt(_keyAudioFadeMs, value.clamp(0, 5000));
  }

  /// Blends the end of one song into the start of the next. On by default.
  bool getCrossfadeEnabled() {
    return _prefs.getBool(_keyCrossfadeEnabled) ?? true;
  }

  Future<void> setCrossfadeEnabled(bool value) async {
    await _prefs.setBool(_keyCrossfadeEnabled, value);
  }

  /// Length of the crossfade in milliseconds. 0 keeps the instant handover
  /// but turns the volume blend off. The shipped default is 4 seconds.
  int getCrossfadeMs() {
    return (_prefs.getInt(_keyCrossfadeMs) ?? 4000).clamp(0, 12000);
  }

  Future<void> setCrossfadeMs(int value) async {
    await _prefs.setInt(_keyCrossfadeMs, value.clamp(0, 12000));
  }

  /// Where downloads go: 'inApp' (SoundWave's own offline store) or 'phone'
  /// (/Music/SoundWave). Chosen once in Settings, so every download is direct.
  String getDownloadDestination() {
    final saved = _prefs.getString(_keyDownloadDestination);
    return saved == 'phone' ? 'phone' : 'inApp';
  }

  Future<void> setDownloadDestination(String value) async {
    await _prefs.setString(_keyDownloadDestination, value == 'phone' ? 'phone' : 'inApp');
  }

  bool getBatterySaver() {
    return _prefs.getBool(_keyBatterySaver) ?? false;
  }

  Future<void> setBatterySaver(bool value) async {
    await _prefs.setBool(_keyBatterySaver, value);
  }

  /// Online tracks stream at 320 kbps unless the user picks data saver.
  bool getHighQualityStreams() {
    return _prefs.getBool(_keyHighQualityStreams) ?? true;
  }

  Future<void> setHighQualityStreams(bool value) async {
    await _prefs.setBool(_keyHighQualityStreams, value);
  }

  /// When true, the app never touches the network: only local and downloaded
  /// audio is used, and online search/trending are disabled.
  bool getOfflineMode() {
    return _prefs.getBool(_keyOfflineMode) ?? false;
  }

  Future<void> setOfflineMode(bool value) async {
    await _prefs.setBool(_keyOfflineMode, value);
  }

  /// Defaults to true: stop at 15% so the last percent is not spent on music.
  bool getPauseOnLowBattery() {
    return _prefs.getBool(_keyPauseOnLowBattery) ?? true;
  }

  Future<void> setPauseOnLowBattery(bool value) async {
    await _prefs.setBool(_keyPauseOnLowBattery, value);
  }

  /// Defaults to false: swiping the app away keeps background music playing.
  bool getStopWhenSwipedAway() {
    return _prefs.getBool(_keyStopWhenSwipedAway) ?? false;
  }

  Future<void> setStopWhenSwipedAway(bool value) async {
    await _prefs.setBool(_keyStopWhenSwipedAway, value);
  }

  /// Sleep-timer length the user picked last, offered first next time.
  int getSleepTimerMinutes() {
    return _prefs.getInt(_keySleepTimerMinutes) ?? 30;
  }

  Future<void> setSleepTimerMinutes(int minutes) async {
    if (minutes <= 0) return;
    await _prefs.setInt(_keySleepTimerMinutes, minutes);
  }

  /// Shuffle and repeat are remembered so the next launch keeps the same mood.
  bool getShuffleEnabled() {
    return _prefs.getBool(_keyShuffleEnabled) ?? false;
  }

  Future<void> setShuffleEnabled(bool value) async {
    await _prefs.setBool(_keyShuffleEnabled, value);
  }

  /// One of `none`, `all` or `one`.
  String getRepeatMode() {
    return _prefs.getString(_keyRepeatMode) ?? 'none';
  }

  Future<void> setRepeatMode(String mode) async {
    await _prefs.setString(_keyRepeatMode, mode);
  }

  // --- OFFLINE LYRICS CACHE ---
  //
  // Lyrics used to be fetched from LRCLIB on every player open, which meant a
  // blank karaoke pane the moment the phone lost signal. Every successful
  // fetch is now cached by song id so lyrics open instantly and work offline.
  Map<String, dynamic> _readJsonObject(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = json.decode(raw);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  String? getCachedLyrics(String cacheKey) {
    final entry = _readJsonObject(_keyLyricsCache)[cacheKey];
    if (entry is String) {
      return entry.isEmpty ? null : entry;
    }
    // Legacy entries were stored as {"lrc": ..., "at": ...}.
    if (entry is Map && entry['lrc'] is String) {
      final lrc = entry['lrc'] as String;
      return lrc.isEmpty ? null : lrc;
    }
    return null;
  }

  int getCachedLyricsCount() => _readJsonObject(_keyLyricsCache).length;

  /// On-device size of the cached lyrics payload, shown in Profile.
  int getCachedLyricsBytes() {
    final raw = _prefs.getString(_keyLyricsCache);
    if (raw == null || raw.isEmpty) return 0;
    return utf8.encode(raw).length;
  }

  Future<void> putCachedLyrics(String cacheKey, String lrc) async {
    if (cacheKey.isEmpty || lrc.trim().isEmpty) return;
    final cache = _readJsonObject(_keyLyricsCache);
    // Re-inserting keeps map order, so remove first to mark this entry newest.
    cache.remove(cacheKey);
    cache[cacheKey] = lrc;

    // JSON object order is insertion order in Dart, so the first keys are the
    // oldest lyrics and are dropped first once the cache is full.
    if (cache.length > _lyricsCacheLimit) {
      final excess = cache.length - _lyricsCacheLimit;
      for (final key in cache.keys.take(excess).toList()) {
        cache.remove(key);
      }
    }

    await _prefs.setString(_keyLyricsCache, json.encode(cache));
  }

  Future<void> clearCachedLyrics() async {
    await _prefs.remove(_keyLyricsCache);
  }

  // --- ROMANIZED LYRICS CACHE ---
  //
  // Romanized (Latin-script) rendering of non-Latin lyrics, keyed by track id.
  // Stored as a JSON array aligned with the original lyric lines; null entries
  // mean "no romanization for this line".
  List<String?>? getCachedRomanization(String trackId) {
    if (trackId.isEmpty) return null;
    final raw = _prefs.getString('$_keyRomanizedLyricsCache::$trackId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is List) {
        return decoded.map((e) => e is String ? e : null).toList();
      }
    } catch (_) {}
    return null;
  }

  Future<void> putCachedRomanization(
    String trackId,
    List<String?> lines,
  ) async {
    if (trackId.isEmpty) return;
    final hasAny = lines.any((l) => l != null && l.trim().isNotEmpty);
    if (!hasAny) return;
    try {
      await _prefs.setString(
        '$_keyRomanizedLyricsCache::$trackId',
        json.encode(lines),
      );
    } catch (_) {}
  }

  // --- TRANSLATED LYRICS CACHE ---
  //
  // Translated lyric lines for a chosen target language, keyed by track id +
  // language code. Stored as a JSON array aligned with the original lyric
  // lines; null entries mean "no translation for this line".
  List<String?>? getCachedTranslation(String trackId, String languageCode) {
    if (trackId.isEmpty || languageCode.isEmpty) return null;
    final raw = _prefs.getString(
      '$_keyTranslatedLyricsCache::$trackId::$languageCode',
    );
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is List) {
        return decoded.map((e) => e is String ? e : null).toList();
      }
    } catch (_) {}
    return null;
  }

  Future<void> putCachedTranslation(
    String trackId,
    String languageCode,
    List<String?> lines,
  ) async {
    if (trackId.isEmpty || languageCode.isEmpty) return;
    final hasAny = lines.any((l) => l != null && l.trim().isNotEmpty);
    if (!hasAny) return;
    try {
      await _prefs.setString(
        '$_keyTranslatedLyricsCache::$trackId::$languageCode',
        json.encode(lines),
      );
    } catch (_) {}
  }

  // --- LYRICS TRANSLATION LANGUAGE ---
  String getLyricsTranslationLanguage() {
    final saved = _prefs.getString(_keyLyricsTranslationLanguage);
    return (saved == null || saved.isEmpty) ? 'en' : saved;
  }

  Future<void> setLyricsTranslationLanguage(String code) async {
    if (code.isEmpty) return;
    await _prefs.setString(_keyLyricsTranslationLanguage, code);
  }

  // --- LYRICS SYNC OFFSET ---
  //
  // Streaming services master lyrics slightly differently from each release,
  // so the user can nudge the karaoke timing per song. Kept between launches.
  int getLyricsOffsetMs(String songId) {
    final value = _readJsonObject(_keyLyricsOffsets)[songId];
    final offset = value is int ? value : int.tryParse('$value') ?? 0;
    return offset.clamp(-10000, 10000);
  }

  Future<void> setLyricsOffsetMs(String songId, int offsetMs) async {
    if (songId.isEmpty) return;
    final offsets = _readJsonObject(_keyLyricsOffsets);
    final clamped = offsetMs.clamp(-10000, 10000);
    if (clamped == 0) {
      offsets.remove(songId);
    } else {
      offsets[songId] = clamped;
    }
    await _prefs.setString(_keyLyricsOffsets, json.encode(offsets));
  }

  // --- USER PROFILE ---
  Map<String, dynamic> getUserProfile() {
    final raw = _prefs.getString(_keyUserProfile);
    if (raw != null) {
      try {
        final profile = json.decode(raw) as Map<String, dynamic>;
        if (profile['username'] == 'Alex Vance') {
          profile['username'] = 'My Music';
          saveUserProfile(profile);
        }
        return profile;
      } catch (_) {}
    }
    return {
      'username': 'My Music',
      'email': 'Device Offline Library',
      'avatarUrl': '',
      'equalizerPreset': 'Vibrant Bass Boost',
    };
  }

  Future<void> saveUserProfile(Map<String, dynamic> profile) async {
    await _prefs.setString(_keyUserProfile, json.encode(profile));
  }

  // --- AUDIO PERMISSION ONBOARDING PROMPT ---
  bool hasPromptedAudioPermission() {
    return _prefs.getBool(_keyAudioPrompted) ?? false;
  }

  Future<void> setPromptedAudioPermission(bool value) async {
    await _prefs.setBool(_keyAudioPrompted, value);
  }
}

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
      final decoded = json.decode(raw);
      if (decoded is Map) {
        return decoded.map(
          ¡¬°Ø¤€ôø5…Á¹ÑÉä¡¬¹Ñ½MÑÉ¥¹œ ¤°€¡Ø…Ì¹Õ´¤¹Ñ½%¹Ð ¤¤°(€€€€€€€€¤ì(€€€€€ô(€€€ô…Ñ €¡|¤íô(€€€É•ÑÕÉ¸íôì(€ô((€ÕÑÕÉ”ñÙ½¥ø¥¹É•µ•¹ÑM­¥Á½Õ¹Ð¡ì(€€€É•ÅÕ¥É•MÑÉ¥¹œÍ½¹%°(€€€É•ÅÕ¥É•MÑÉ¥¹œ…ÉÑ¥ÍÐ°(€€€É•ÅÕ¥É•MÑÉ¥¹œ•¹É”°(€ô¤…Íå¹Œì(€€€¥˜€¡Í½¹%¹¥Í9½ÑµÁÑä¤ì(€€€€€…Ý…¥Ð}¥¹É•µ•¹ÑM­¥Á½Õ¹Ð¡}­•åM­¥Á½Õ¹ÑÍM½¹Ì°Í½¹%¤ì(€€€ô(€€€™¥¹…°…ÉÑ¥ÍÑ-•ä€ô…ÉÑ¥ÍÐ¹ÍÁ±¥Ð œ°œ¤¹™¥ÉÍÐ¹ÍÁ±¥Ð œ˜œ¤¹™¥ÉÍÐ¹ÑÉ¥´ ¤¹Ñ½1½Ý•É…Í” ¤ì(€€€¥˜€¡…ÉÑ¥ÍÑ-•ä¹¥Í9½ÑµÁÑä¤ì(€€€€€…Ý…¥Ð}¥¹É•µ•¹ÑM­¥Á½Õ¹Ð¡}­•åM­¥Á½Õ¹ÑÍÉÑ¥ÍÑÌ°…ÉÑ¥ÍÑ-•ä¤ì(€€€ô(€€€™¥¹…°•¹É•-•ä€ô•¹É”¹ÑÉ¥´ ¤¹Ñ½1½Ý•É…Í” ¤ì(€€€¥˜€¡•¹É•-•ä¹¥Í9½ÑµÁÑä¤ì(€€€€€…Ý…¥Ð}¥¹É•µ•¹ÑM­¥Á½Õ¹Ð¡}­•åM­¥Á½Õ¹ÑÍ•¹É•Ì°•¹É•-•ä¤ì(€€€ô(€ô((€ÕÑÕÉ”ñÙ½¥ø}¥¹É•µ•¹ÑM­¥Á½Õ¹Ð¡MÑÉ¥¹œ­•ä°MÑÉ¥¹œ¥¤…Íå¹Œì(€€€™¥¹…°½Õ¹ÑÌ€ô}É•…‘M­¥Á½Õ¹ÑÌ¡­•ä¤ì(€€€½Õ¹ÑÍm¥‘t€ô€¡½Õ¹ÑÍm¥‘t€üü€À¤€¬€Äì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡­•ä°©Í½¹¹½‘”¡½Õ¹ÑÌ¤¤ì(€ô((€€¼¼€´´´I9PMI!L€´´´(€1¥ÍÐñMÑÉ¥¹œø•ÑI••¹ÑM•…É¡•Ì ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•ÑMÑÉ¥¹1¥ÍÐ¡}­•åI••¹ÑM•…É¡•Ì¤€üümtì(€ô((€ÕÑÕÉ”ñÙ½¥ø…‘‘I••¹ÑM•…É ¡MÑÉ¥¹œÅÕ•Éä¤…Íå¹Œì(€€€™¥¹…°ÑÉ¥µµ•€ôÅÕ•Éä¹ÑÉ¥´ ¤ì(€€€¥˜€¡ÑÉ¥µµ•¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€1¥ÍÐñMÑÉ¥¹œøÍ•…É¡•Ì€ô1¥ÍÐ¹™É½´¡•ÑI••¹ÑM•…É¡•Ì ¤¤ì(€€€Í•…É¡•Ì¹É•µ½Ù”¡ÑÉ¥µµ•¤ì(€€€Í•…É¡•Ì¹¥¹Í•ÉÐ À°ÑÉ¥µµ•¤ì(€€€¥˜€¡Í•…É¡•Ì¹±•¹Ñ €ø€ÈÀ¤ì(€€€€€Í•…É¡•Ì€ôÍ•…É¡•Ì¹ÍÕ‰±¥ÍÐ À°€ÈÀ¤ì(€€€ô(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹1¥ÍÐ¡}­•åI••¹ÑM•…É¡•Ì°Í•…É¡•Ì¤ì(€ô((€ÕÑÕÉ”ñÙ½¥ø±•…ÉI••¹ÑM•…É¡•Ì ¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹É•µ½Ù”¡}­•åI••¹ÑM•…É¡•Ì¤ì(€ô((€€¼¼€´´´MQQL€´´´(€¥¹Ð•ÑQ½Ñ…±M½¹ÍA±…å• ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ%¹Ð¡}­•åQ½Ñ…±M½¹ÍA±…å•¤€üü€Àì(€ô((€ÕÑÕÉ”ñÙ½¥ø¥¹É•µ•¹ÑQ½Ñ…±M½¹ÍA±…å• ¤…Íå¹Œì(€€€™¥¹…°ÕÉÉ•¹Ð€ô•ÑQ½Ñ…±M½¹ÍA±…å• ¤ì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ%¹Ð¡}­•åQ½Ñ…±M½¹ÍA±…å•°ÕÉÉ•¹Ð€¬€Ä¤ì(€ô((€€¼¼¼Q½Ñ…°Ñ¥µ”µÕÍ¥Œ¡…Ì…ÑÕ…±±ä‰••¸Á±…å¥¹œ°­•ÁÐ…É½ÍÌ±…Õ¹¡•Ì¸(€¥¹Ð•Ñ1¥ÍÑ•¹•‘M•½¹‘Ì ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ%¹Ð¡}­•å1¥ÍÑ•¹•‘M•½¹‘Ì¤€üü€Àì(€ô((€ÕÑÕÉ”ñÙ½¥ø…‘‘1¥ÍÑ•¹•‘M•½¹‘Ì¡¥¹ÐÍ•½¹‘Ì¤…Íå¹Œì(€€€¥˜€¡Í•½¹‘Ì€ðô€À¤É•ÑÕÉ¸ì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ%¹Ð (€€€€€}­•å1¥ÍÑ•¹•‘M•½¹‘Ì°(€€€€€•Ñ1¥ÍÑ•¹•‘M•½¹‘Ì ¤€¬Í•½¹‘Ì°(€€€€¤ì(€ô((€€¼¼€´´´A1e	,€˜	QQIdAII9L€´´´((€€¼¼¼•™…Õ±ÑÌÑ¼ÑÉÕ”èÕ¹Á±Õ¥¹œ¡•…‘Á¡½¹•Ì¡…Ì…±Ý…åÌÁ…ÕÍ•Á±…å‰…¬¸(€‰½½°•ÑA…ÕÍ•=¹!•…‘Á¡½¹•U¹Á±Õœ ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•åA…ÕÍ•=¹U¹Á±Õœ¤€üüÑÉÕ”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑA…ÕÍ•=¹!•…‘Á¡½¹•U¹Á±Õœ¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•åA…ÕÍ•=¹U¹Á±Õœ°Ù…±Õ”¤ì(€ô((€€¼¼¼!½Ü±½¹œÑ¡”Ù½±Õµ”Ñ…­•ÌÑ¼É¥Í”½™…±°…É½Õ¹Á±…å‰…¬°¥¸µ¥±±¥Í•½¹‘Ì¸(€€¼¼¼€ÀÑÕÉ¹ÌÑ¡”™…‘”½™˜ìÑ¡”Í¡¥ÁÁ•‘•™…Õ±Ð¥Ì€ÜÀÀµÌ¸(€¥¹Ð•ÑÕ‘¥½…‘•5Ì ¤ì(€€€É•ÑÕÉ¸€¡}ÁÉ•™Ì¹•Ñ%¹Ð¡}­•åÕ‘¥½…‘•5Ì¤€üü€ÜÀÀ¤¹±…µÀ À°€ÔÀÀÀ¤ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑÕ‘¥½…‘•5Ì¡¥¹ÐÙ…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ%¹Ð¡}­•åÕ‘¥½…‘•5Ì°Ù…±Õ”¹±…µÀ À°€ÔÀÀÀ¤¤ì(€ô((€€¼¼¼]¡•É”‘½Ý¹±½…‘Ì¼è€¥¹ÁÀœ€¡M½Õ¹‘]…Ù”Ì½Ý¸½™™±¥¹”ÍÑ½É”¤½È€Á¡½¹”œ(€€¼¼¼€ ½5ÕÍ¥Œ½M½Õ¹‘]…Ù”¤¸¡½Í•¸½¹”¥¸M•ÑÑ¥¹Ì°Í¼•Ù•Éä‘½Ý¹±½…¥Ì‘¥É•Ð¸(€MÑÉ¥¹œ•Ñ½Ý¹±½…‘•ÍÑ¥¹…Ñ¥½¸ ¤ì(€€€™¥¹…°Í…Ù•€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡}­•å½Ý¹±½…‘•ÍÑ¥¹…Ñ¥½¸¤ì(€€€É•ÑÕÉ¸Í…Ù•€ôô€Á¡½¹”œ€ü€Á¡½¹”œ€è€¥¹ÁÀœì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ½Ý¹±½…‘•ÍÑ¥¹…Ñ¥½¸¡MÑÉ¥¹œÙ…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•å½Ý¹±½…‘•ÍÑ¥¹…Ñ¥½¸°Ù…±Õ”€ôô€Á¡½¹”œ€ü€Á¡½¹”œ€è€¥¹ÁÀœ¤ì(€ô((€‰½½°•Ñ	…ÑÑ•ÉåM…Ù•È ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•å	…ÑÑ•ÉåM…Ù•È¤€üü™…±Í”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ	…ÑÑ•ÉåM…Ù•È¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•å	…ÑÑ•ÉåM…Ù•È°Ù…±Õ”¤ì(€ô((€€¼¼¼=¹±¥¹”ÑÉ…­ÌÍÑÉ•…´…Ð€ÌÈÀ­‰ÁÌÕ¹±•ÍÌÑ¡”ÕÍ•ÈÁ¥­Ì‘…Ñ„Í…Ù•È¸(€‰½½°•Ñ!¥¡EÕ…±¥ÑåMÑÉ•…µÌ ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•å!¥¡EÕ…±¥ÑåMÑÉ•…µÌ¤€üüÑÉÕ”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ!¥¡EÕ…±¥ÑåMÑÉ•…µÌ¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•å!¥¡EÕ…±¥ÑåMÑÉ•…µÌ°Ù…±Õ”¤ì(€ô((€€¼¼¼]¡•¸ÑÉÕ”°Ñ¡”…ÁÀ¹•Ù•ÈÑ½Õ¡•ÌÑ¡”¹•ÑÝ½É¬è½¹±ä±½…°…¹‘½Ý¹±½…‘•(€€¼¼¼…Õ‘¥¼¥ÌÕÍ•°…¹½¹±¥¹”Í•…É ½ÑÉ•¹‘¥¹œ…É”‘¥Í…‰±•¸(€‰½½°•Ñ=™™±¥¹•5½‘” ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•å=™™±¥¹•5½‘”¤€üü™…±Í”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ=™™±¥¹•5½‘”¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•å=™™±¥¹•5½‘”°Ù…±Õ”¤ì(€ô((€€¼¼¼•™…Õ±ÑÌÑ¼ÑÉÕ”èÍÑ½À…Ð€ÄÔ”Í¼Ñ¡”±…ÍÐÁ•É•¹Ð¥Ì¹½ÐÍÁ•¹Ð½¸µÕÍ¥Œ¸(€‰½½°•ÑA…ÕÍ•=¹1½Ý	…ÑÑ•Éä ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•åA…ÕÍ•=¹1½Ý	…ÑÑ•Éä¤€üüÑÉÕ”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑA…ÕÍ•=¹1½Ý	…ÑÑ•Éä¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•åA…ÕÍ•=¹1½Ý	…ÑÑ•Éä°Ù…±Õ”¤ì(€ô((€€¼¼¼•™…Õ±ÑÌÑ¼™…±Í”èÍÝ¥Á¥¹œÑ¡”…ÁÀ…Ý…ä­••ÁÌ‰…­É½Õ¹µÕÍ¥ŒÁ±…å¥¹œ¸(€‰½½°•ÑMÑ½Á]¡•¹MÝ¥Á•‘Ý…ä ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•åMÑ½Á]¡•¹MÝ¥Á•‘Ý…ä¤€üü™…±Í”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑMÑ½Á]¡•¹MÝ¥Á•‘Ý…ä¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•åMÑ½Á]¡•¹MÝ¥Á•‘Ý…ä°Ù…±Õ”¤ì(€ô((€€¼¼¼M±••ÀµÑ¥µ•È±•¹Ñ Ñ¡”ÕÍ•ÈÁ¥­•±…ÍÐ°½™™•É•™¥ÉÍÐ¹•áÐÑ¥µ”¸(€¥¹Ð•ÑM±••ÁQ¥µ•É5¥¹ÕÑ•Ì ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ%¹Ð¡}­•åM±••ÁQ¥µ•É5¥¹ÕÑ•Ì¤€üü€ÌÀì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑM±••ÁQ¥µ•É5¥¹ÕÑ•Ì¡¥¹Ðµ¥¹ÕÑ•Ì¤…Íå¹Œì(€€€¥˜€¡µ¥¹ÕÑ•Ì€ðô€À¤É•ÑÕÉ¸ì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ%¹Ð¡}­•åM±••ÁQ¥µ•É5¥¹ÕÑ•Ì°µ¥¹ÕÑ•Ì¤ì(€ô((€€¼¼¼M¡Õ™™±”…¹É•Á•…Ð…É”É•µ•µ‰•É•Í¼Ñ¡”¹•áÐ±…Õ¹ ­••ÁÌÑ¡”Í…µ”µ½½¸(€‰½½°•ÑM¡Õ™™±•¹…‰±• ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•åM¡Õ™™±•¹…‰±•¤€üü™…±Í”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑM¡Õ™™±•¹…‰±•¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•åM¡Õ™™±•¹…‰±•°Ù…±Õ”¤ì(€ô((€€¼¼¼=¹”½˜¹½¹•€°…±±€½È½¹•€¸(€MÑÉ¥¹œ•ÑI•Á•…Ñ5½‘” ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡}­•åI•Á•…Ñ5½‘”¤€üü€¹½¹”œì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑI•Á•…Ñ5½‘”¡MÑÉ¥¹œµ½‘”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•åI•Á•…Ñ5½‘”°µ½‘”¤ì(€ô((€€¼¼€´´´=1%91eI%L!€´´´(€€¼¼(€€¼¼1åÉ¥ÌÕÍ•Ñ¼‰”™•Ñ¡•™É½´1I1%½¸•Ù•ÉäÁ±…å•È½Á•¸°Ý¡¥ µ•…¹Ð„(€€¼¼‰±…¹¬­…É…½­”Á…¹”Ñ¡”µ½µ•¹ÐÑ¡”Á¡½¹”±½ÍÐÍ¥¹…°¸Ù•ÉäÍÕ•ÍÍ™Õ°(€€¼¼™•Ñ ¥Ì¹½Ü…¡•‰äÍ½¹œ¥Í¼±åÉ¥Ì½Á•¸¥¹ÍÑ…¹Ñ±ä…¹Ý½É¬½™™±¥¹”¸(€5…ÀñMÑÉ¥¹œ°‘å¹…µ¥Œø}É•…‘)Í½¹=‰©•Ð¡MÑÉ¥¹œ­•ä¤ì(€€€™¥¹…°É…Ü€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡­•ä¤ì(€€€¥˜€¡É…Ü€ôô¹Õ±°ñðÉ…Ü¹¥ÍµÁÑä¤É•ÑÕÉ¸€ñMÑÉ¥¹œ°‘å¹…µ¥Œùíôì(€€€ÑÉäì(€€€€€™¥¹…°‘•½‘•€ô©Í½¸¹‘•½‘”¡É…Ü¤ì(€€€€€É•ÑÕÉ¸‘•½‘•¥Ì5…ÀñMÑÉ¥¹œ°‘å¹…µ¥Œø€ü‘•½‘•€è€ñMÑÉ¥¹œ°‘å¹…µ¥Œùíôì(€€€ô…Ñ €¡|¤ì(€€€€€É•ÑÕÉ¸€ñMÑÉ¥¹œ°‘å¹…µ¥Œùíôì(€€€ô(€ô((€MÑÉ¥¹œü•Ñ…¡•‘1åÉ¥Ì¡MÑÉ¥¹œ…¡•-•ä¤ì(€€€™¥¹…°•¹ÑÉä€ô}É•…‘)Í½¹=‰©•Ð¡}­•å1åÉ¥Í…¡”¥m…¡•-•åtì(€€€¥˜€¡•¹ÑÉä¥ÌMÑÉ¥¹œ¤ì(€€€€€É•ÑÕÉ¸•¹ÑÉä¹¥ÍµÁÑä€ü¹Õ±°€è•¹ÑÉäì(€€€ô(€€€€¼¼1•…ä•¹ÑÉ¥•ÌÝ•É”ÍÑ½É•…Ìì‰±ÉŒˆè€¸¸¸°€‰…Ðˆè€¸¸¹ô¸(€€€¥˜€¡•¹ÑÉä¥Ì5…À€˜˜•¹ÑÉål±ÉŒt¥ÌMÑÉ¥¹œ¤ì(€€€€€™¥¹…°±ÉŒ€ô•¹ÑÉål±ÉŒt…ÌMÑÉ¥¹œì(€€€€€É•ÑÕÉ¸±ÉŒ¹¥ÍµÁÑä€ü¹Õ±°€è±ÉŒì(€€€ô(€€€É•ÑÕÉ¸¹Õ±°ì(€ô((€¥¹Ð•Ñ…¡•‘1åÉ¥Í½Õ¹Ð ¤€ôø}É•…‘)Í½¹=‰©•Ð¡}­•å1åÉ¥Í…¡”¤¹±•¹Ñ ì((€€¼¼¼=¸µ‘•Ù¥”Í¥é”½˜Ñ¡”…¡•±åÉ¥ÌÁ…å±½…°Í¡½Ý¸¥¸AÉ½™¥±”¸(€¥¹Ð•Ñ…¡•‘1åÉ¥Í	åÑ•Ì ¤ì(€€€™¥¹…°É…Ü€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡}­•å1åÉ¥Í…¡”¤ì(€€€¥˜€¡É…Ü€ôô¹Õ±°ñðÉ…Ü¹¥ÍµÁÑä¤É•ÑÕÉ¸€Àì(€€€É•ÑÕÉ¸ÕÑ˜à¹•¹½‘”¡É…Ü¤¹±•¹Ñ ì(€ô((€ÕÑÕÉ”ñÙ½¥øÁÕÑ…¡•‘1åÉ¥Ì¡MÑÉ¥¹œ…¡•-•ä°MÑÉ¥¹œ±ÉŒ¤…Íå¹Œì(€€€¥˜€¡…¡•-•ä¹¥ÍµÁÑäñð±ÉŒ¹ÑÉ¥´ ¤¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€™¥¹…°…¡”€ô}É•…‘)Í½¹=‰©•Ð¡}­•å1åÉ¥Í…¡”¤ì(€€€€¼¼I”µ¥¹Í•ÉÑ¥¹œ­••ÁÌµ…À½É‘•È°Í¼É•µ½Ù”™¥ÉÍÐÑ¼µ…É¬Ñ¡¥Ì•¹ÑÉä¹•Ý•ÍÐ¸(€€€…¡”¹É•µ½Ù”¡…¡•-•ä¤ì(€€€…¡•m…¡•-•åt€ô±ÉŒì((€€€€¼¼)M=8½‰©•Ð½É‘•È¥Ì¥¹Í•ÉÑ¥½¸½É‘•È¥¸…ÉÐ°Í¼Ñ¡”™¥ÉÍÐ­•åÌ…É”Ñ¡”(€€€€¼¼½±‘•ÍÐ±åÉ¥Ì…¹…É”‘É½ÁÁ•™¥ÉÍÐ½¹”Ñ¡”…¡”¥Ì™Õ±°¸(€€€¥˜€¡…¡”¹±•¹Ñ €ø}±åÉ¥Í…¡•1¥µ¥Ð¤ì(€€€€€™¥¹…°•á•ÍÌ€ô…¡”¹±•¹Ñ €´}±åÉ¥Í…¡•1¥µ¥Ðì(€€€€€™½È€¡™¥¹…°­•ä¥¸…¡”¹­•åÌ¹Ñ…­”¡•á•ÍÌ¤¹Ñ½1¥ÍÐ ¤¤ì(€€€€€€€…¡”¹É•µ½Ù”¡­•ä¤ì(€€€€€ô(€€€ô((€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•å1åÉ¥Í…¡”°©Í½¸¹•¹½‘”¡…¡”¤¤ì(€ô((€ÕÑÕÉ”ñÙ½¥ø±•…É…¡•‘1åÉ¥Ì ¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹É•µ½Ù”¡}­•å1åÉ¥Í…¡”¤ì(€ô((€€¼¼€´´´I=59%i1eI%L!€´´´(€€¼¼(€€¼¼I½µ…¹¥é•€¡1…Ñ¥¸µÍÉ¥ÁÐ¤É•¹‘•É¥¹œ½˜¹½¸µ1…Ñ¥¸±åÉ¥Ì°­•å•‰äÑÉ…¬¥¸(€€¼¼MÑ½É•…Ì„)M=8…ÉÉ…ä…±¥¹•Ý¥Ñ Ñ¡”½É¥¥¹…°±åÉ¥Œ±¥¹•Ìì¹Õ±°•¹ÑÉ¥•Ì(€€¼¼µ•…¸€‰¹¼É½µ…¹¥é…Ñ¥½¸™½ÈÑ¡¥Ì±¥¹”ˆ¸(€1¥ÍÐñMÑÉ¥¹œüøü•Ñ…¡•‘I½µ…¹¥é…Ñ¥½¸¡MÑÉ¥¹œÑÉ…­%¤ì(€€€¥˜€¡ÑÉ…­%¹¥ÍµÁÑä¤É•ÑÕÉ¸¹Õ±°ì(€€€™¥¹…°É…Ü€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ œ‘}­•åI½µ…¹¥é•‘1åÉ¥Í…¡”èè‘ÑÉ…­%œ¤ì(€€€¥˜€¡É…Ü€ôô¹Õ±°ñðÉ…Ü¹¥ÍµÁÑä¤É•ÑÕÉ¸¹Õ±°ì(€€€ÑÉäì(€€€€€™¥¹…°‘•½‘•€ô©Í½¸¹‘•½‘”¡É…Ü¤ì(€€€€€¥˜€¡‘•½‘•¥Ì1¥ÍÐ¤ì(€€€€€€€É•ÑÕÉ¸‘•½‘•¹µ…À ¡”¤€ôø”¥ÌMÑÉ¥¹œ€ü”€è¹Õ±°¤¹Ñ½1¥ÍÐ ¤ì(€€€€€ô(€€€ô…Ñ €¡|¤íô(€€€É•ÑÕÉ¸¹Õ±°ì(€ô((€ÕÑÕÉ”ñÙ½¥øÁÕÑ…¡•‘I½µ…¹¥é…Ñ¥½¸ (€€€MÑÉ¥¹œÑÉ…­%°(€€€1¥ÍÐñMÑÉ¥¹œüø±¥¹•Ì°(€€¤…Íå¹Œì(€€€¥˜€¡ÑÉ…­%¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€™¥¹…°¡…Í¹ä€ô±¥¹•Ì¹…¹ä ¡°¤€ôø°€„ô¹Õ±°€˜˜°¹ÑÉ¥´ ¤¹¥Í9½ÑµÁÑä¤ì(€€€¥˜€ …¡…Í¹ä¤É•ÑÕÉ¸ì(€€€ÑÉäì(€€€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ (€€€€€€€€œ‘}­•åI½µ…¹¥é•‘1åÉ¥Í…¡”èè‘ÑÉ…­%œ°(€€€€€€€©Í½¸¹•¹½‘”¡±¥¹•Ì¤°(€€€€€€¤ì(€€€ô…Ñ €¡|¤íô(€ô((€€¼¼€´´´QI9M1Q1eI%L!€´´´(€€¼¼(€€¼¼QÉ…¹Í±…Ñ•±åÉ¥Œ±¥¹•Ì™½È„¡½Í•¸Ñ…É•Ð±…¹Õ…”°­•å•‰äÑÉ…¬¥€¬(€€¼¼±…¹Õ…”½‘”¸MÑ½É•…Ì„)M=8…ÉÉ…ä…±¥¹•Ý¥Ñ Ñ¡”½É¥¥¹…°±åÉ¥Œ(€€¼¼±¥¹•Ìì¹Õ±°•¹ÑÉ¥•Ìµ•…¸€‰¹¼ÑÉ…¹Í±…Ñ¥½¸™½ÈÑ¡¥Ì±¥¹”ˆ¸(€1¥ÍÐñMÑÉ¥¹œüøü•Ñ…¡•‘QÉ…¹Í±…Ñ¥½¸¡MÑÉ¥¹œÑÉ…­%°MÑÉ¥¹œ±…¹Õ…•½‘”¤ì(€€€¥˜€¡ÑÉ…­%¹¥ÍµÁÑäñð±…¹Õ…•½‘”¹¥ÍµÁÑä¤É•ÑÕÉ¸¹Õ±°ì(€€€™¥¹…°É…Ü€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ (€€€€€€œ‘}­•åQÉ…¹Í±…Ñ•‘1åÉ¥Í…¡”èè‘ÑÉ…­%èè‘±…¹Õ…•½‘”œ°(€€€€¤ì(€€€¥˜€¡É…Ü€ôô¹Õ±°ñðÉ…Ü¹¥ÍµÁÑä¤É•ÑÕÉ¸¹Õ±°ì(€€€ÑÉäì(€€€€€™¥¹…°‘•½‘•€ô©Í½¸¹‘•½‘”¡É…Ü¤ì(€€€€€¥˜€¡‘•½‘•¥Ì1¥ÍÐ¤ì(€€€€€€€É•ÑÕÉ¸‘•½‘•¹µ…À ¡”¤€ôø”¥ÌMÑÉ¥¹œ€ü”€è¹Õ±°¤¹Ñ½1¥ÍÐ ¤ì(€€€€€ô(€€€ô…Ñ €¡|¤íô(€€€É•ÑÕÉ¸¹Õ±°ì(€ô((€ÕÑÕÉ”ñÙ½¥øÁÕÑ…¡•‘QÉ…¹Í±…Ñ¥½¸ (€€€MÑÉ¥¹œÑÉ…­%°(€€€MÑÉ¥¹œ±…¹Õ…•½‘”°(€€€1¥ÍÐñMÑÉ¥¹œüø±¥¹•Ì°(€€¤…Íå¹Œì(€€€¥˜€¡ÑÉ…­%¹¥ÍµÁÑäñð±…¹Õ…•½‘”¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€™¥¹…°¡…Í¹ä€ô±¥¹•Ì¹…¹ä ¡°¤€ôø°€„ô¹Õ±°€˜˜°¹ÑÉ¥´ ¤¹¥Í9½ÑµÁÑä¤ì(€€€¥˜€ …¡…Í¹ä¤É•ÑÕÉ¸ì(€€€ÑÉäì(€€€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ (€€€€€€€€œ‘}­•åQÉ…¹Í±…Ñ•‘1åÉ¥Í…¡”èè‘ÑÉ…­%èè‘±…¹Õ…•½‘”œ°(€€€€€€€©Í½¸¹•¹½‘”¡±¥¹•Ì¤°(€€€€€€¤ì(€€€ô…Ñ €¡|¤íô(€ô((€€¼¼€´´´1eI%LQI9M1Q%=819U€´´´(€MÑÉ¥¹œ•Ñ1åÉ¥ÍQÉ…¹Í±…Ñ¥½¹1…¹Õ…” ¤ì(€€€™¥¹…°Í…Ù•€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡}­•å1åÉ¥ÍQÉ…¹Í±…Ñ¥½¹1…¹Õ…”¤ì(€€€É•ÑÕÉ¸€¡Í…Ù•€ôô¹Õ±°ñðÍ…Ù•¹¥ÍµÁÑä¤€ü€•¸œ€èÍ…Ù•ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ1åÉ¥ÍQÉ…¹Í±…Ñ¥½¹1…¹Õ…”¡MÑÉ¥¹œ½‘”¤…Íå¹Œì(€€€¥˜€¡½‘”¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•å1åÉ¥ÍQÉ…¹Í±…Ñ¥½¹1…¹Õ…”°½‘”¤ì(€ô((€€¼¼€´´´1eI%LMe9=MP€´´´(€€¼¼(€€¼¼MÑÉ•…µ¥¹œÍ•ÉÙ¥•Ìµ…ÍÑ•È±åÉ¥ÌÍ±¥¡Ñ±ä‘¥™™•É•¹Ñ±ä™É½´•… É•±•…Í”°(€€¼¼Í¼Ñ¡”ÕÍ•È…¸¹Õ‘”Ñ¡”-…É…½­”Ñ¥µ¥¹œÁ•ÈÍ½¹œ¸-•ÁÐ‰•ÑÝ••¸±…Õ¹¡•Ì¸(€¥¹Ð•Ñ1åÉ¥Í=™™Í•Ñ5Ì¡MÑÉ¥¹œÍ½¹%¤ì(€€€™¥¹…°Ù…±Õ”€ô}É•…‘)Í½¹=‰©•Ð¡}­•å1åÉ¥Í=™™Í•ÑÌ¥mÍ½¹%‘tì(€€€™¥¹…°½™™Í•Ð€ôÙ…±Õ”¥Ì¥¹Ð€üÙ…±Õ”€è¥¹Ð¹ÑÉåA…ÉÍ” œ‘Ù…±Õ”œ¤€üü€Àì(€€€É•ÑÕÉ¸½™™Í•Ð¹±…µÀ ´ÄÀÀÀÀ°€ÄÀÀÀÀ¤ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•Ñ1åÉ¥Í=™™Í•Ñ5Ì¡MÑÉ¥¹œÍ½¹%°¥¹Ð½™™Í•Ñ5Ì¤…Íå¹Œì(€€€¥˜€¡Í½¹%¹¥ÍµÁÑä¤É•ÑÕÉ¸ì(€€€™¥¹…°½™™Í•ÑÌ€ô}É•…‘)Í½¹=‰©•Ð¡}­•å1åÉ¥Í=™™Í•ÑÌ¤ì(€€€™¥¹…°±…µÁ•€ô½™™Í•Ñ5Ì¹±…µÀ ´ÄÀÀÀÀ°€ÄÀÀÀÀ¤ì(€€€¥˜€¡±…µÁ•€ôô€À¤ì(€€€€€½™™Í•ÑÌ¹É•µ½Ù”¡Í½¹%¤ì(€€€ô•±Í”ì(€€€€€½™™Í•ÑÍmÍ½¹%‘t€ô±…µÁ•ì(€€€ô(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•å1åÉ¥Í=™™Í•ÑÌ°©Í½¸¹•¹½‘”¡½™™Í•ÑÌ¤¤ì(€ô((€€¼¼€´´´UMHAI=%1€´´´(€5…ÀñMÑÉ¥¹œ°‘å¹…µ¥Œø•ÑUÍ•ÉAÉ½™¥±” ¤ì(€€€™¥¹…°É…Ü€ô}ÁÉ•™Ì¹•ÑMÑÉ¥¹œ¡}­•åUÍ•ÉAÉ½™¥±”¤ì(€€€¥˜€¡É…Ü€„ô¹Õ±°¤ì(€€€€€ÑÉäì(€€€€€€€™¥¹…°ÁÉ½™¥±”€ô©Í½¸¹‘•½‘”¡É…Ü¤…Ì5…ÀñMÑÉ¥¹œ°‘å¹…µ¥Œøì(€€€€€€€¥˜€¡ÁÉ½™¥±•lÕÍ•É¹…µ”t€ôô€±•àY…¹”œ¤ì(€€€€€€€€€ÁÉ½™¥±•lÕÍ•É¹…µ”t€ô€5ä5ÕÍ¥Œœì(€€€€€€€€€Í…Ù•UÍ•ÉAÉ½™¥±”¡ÁÉ½™¥±”¤ì(€€€€€€€ô(€€€€€€€É•ÑÕÉ¸ÁÉ½™¥±”ì(€€€€€ô…Ñ €¡|¤íô(€€€ô(€€€É•ÑÕÉ¸ì(€€€€€€ÕÍ•É¹…µ”œè€5ä5ÕÍ¥Œœ°(€€€€€€•µ…¥°œè€•Ù¥”=™™±¥¹”1¥‰É…Éäœ°(€€€€€€…Ù…Ñ…ÉUÉ°œè€œœ°(€€€€€€•ÅÕ…±¥é•ÉAÉ•Í•Ðœè€Y¥‰É…¹Ð	…ÍÌ	½½ÍÐœ°(€€€ôì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ…Ù•UÍ•ÉAÉ½™¥±”¡5…ÀñMÑÉ¥¹œ°‘å¹…µ¥ŒøÁÉ½™¥±”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•ÑMÑÉ¥¹œ¡}­•åUÍ•ÉAÉ½™¥±”°©Í½¸¹•¹½‘”¡ÁÉ½™¥±”¤¤ì(€ô((€€¼¼€´´´U%<AI5%MM%=8=9	=I%9AI=5AP€´´´(€‰½½°¡…ÍAÉ½µÁÑ•‘Õ‘¥½A•Éµ¥ÍÍ¥½¸ ¤ì(€€€É•ÑÕÉ¸}ÁÉ•™Ì¹•Ñ	½½°¡}­•åÕ‘¥½AÉ½µÁÑ•¤€üü™…±Í”ì(€ô((€ÕÑÕÉ”ñÙ½¥øÍ•ÑAÉ½µÁÑ•‘Õ‘¥½A•Éµ¥ÍÍ¥½¸¡‰½½°Ù…±Õ”¤…Íå¹Œì(€€€…Ý…¥Ð}ÁÉ•™Ì¹Í•Ñ	½½°¡}­•åÕ‘¥½AÉ½µÁÑ•°Ù…±Õ”¤ì(€ô)ô
import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';

/// Android MediaStore cover art, kept in one shared place.
///
/// The cover widget asks this service for the artwork, and the player backdrop
/// reads the same bytes back for its colours. One cover is therefore queried
/// once and never downloaded again.
class DeviceArtworkService {
  DeviceArtworkService._();

  static const int _cacheLimit = 48;
  static final Map<String, Uint8List?> _cache = {};

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Artwork bytes that are already loaded, or null when they are not.
  ///
  /// This never starts a query, so it is safe to call on every rebuild.
  static Uint8List? peek({int? songId, int? albumId}) {
    if (songId != null) {
      final bytes = _cache['song_$songId'];
      if (bytes != null && bytes.isNotEmpty) return bytes;
    }
    if (albumId != null) {
      final bytes = _cache['album_$albumId'];
      if (bytes != null && bytes.isNotEmpty) return bytes;
    }
    return null;
  }

  static void remember({
    int? songId,
    int? albumId,
    required Uint8List bytes,
  }) {
    if (bytes.isEmpty) return;
    if (songId != null) _cache['song_$songId'] = bytes;
    if (albumId != null) _cache['album_$albumId'] = bytes;
    while (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// MediaStore cover for [songId] (audio) or [albumId] (album).
  ///
  /// Loaded artwork is reused, so a second call costs nothing. Returns null
  /// outside Android or when MediaStore has no cover.
  static Future<Uint8List?> load({
    int? songId,
    int? albumId,
    required double size,
  }) async {
    if (!_isAndroid || (songId == null && albumId == null)) return null;
    final loaded = peek(songId: songId, albumId: albumId);
    if (loaded != null) return loaded;

    final px = (size * 2).clamp(120.0, 600.0).toInt();
    final query = OnAudioQuery();
    if (songId != null) {
      final data = await _query(query, songId, ArtworkType.AUDIO, px);
      if (data != null) {
        remember(songId: songId, albumId: albumId, bytes: data);
        return data;
      }
    }
    if (albumId != null) {
      final data = await _query(query, albumId, ArtworkType.ALBUM, px);
      if (data != null) {
        remember(songId: songId, albumId: albumId, bytes: data);
        return data;
      }
    }
    return null;
  }

  static Future<Uint8List?> _query(
    OnAudioQuery query,
    int id,
    ArtworkType type,
    int px,
  ) async {
    try {
      final data = await query.queryArtwork(
        id,
        type,
        format: ArtworkFormat.JPEG,
        size: px,
        quality: 85,
      );
      if (data != null && data.isNotEmpty) return data;
    } catch (e) {
      debugPrint('MediaStore artwork skipped for $type $id: $e');
    }
    return null;
  }

  /// Test hook: drops the shared cache.
  @visibleForTesting
  static void clearCache() => _cache.clear();
}

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:soundwave/core/services/device_artwork_service.dart';
import 'package:soundwave/core/widgets/album_artwork.dart';

/// Two colours taken from the current cover art.
///
/// They are used as soft background light behind the player, so the screen
/// picks up the mood of the artwork like the LastWave player does. The colours
/// are deliberately tuned to stay readable under white text.
class ArtworkPalette {
  final Color primary;
  final Color secondary;

  const ArtworkPalette({required this.primary, required this.secondary});

  static const ArtworkPalette fallback = ArtworkPalette(
    primary: Color(0xFF7C5CFF),
    secondary: Color(0xFF28C8D8),
  );

  @override
  bool operator ==(Object other) =>
      other is ArtworkPalette &&
      other.primary.value == primary.value &&
      other.secondary.value == secondary.value;

  @override
  int get hashCode => Object.hash(primary.value, secondary.value);
}

/// Reads the dominant colours from a track cover, on the device, with no new
/// package and no image upload.
///
/// Network covers are never downloaded again: the colours come from the same
/// image the player already shows, so the phone spends no extra data. Local
/// covers are read from their file.
///
/// Results are kept in memory so scrolling and rebuilding the player never
/// decodes the same cover twice. A cover that cannot be read (a missing file, a
/// bundled asset) is remembered as "no palette" for the session, which stops
/// the player from retrying it on every rebuild.
class ArtworkPaletteService {
  ArtworkPaletteService._();

  static const int _cacheLimit = 32;
  static const Duration _decodeTimeout = Duration(seconds: 8);
  static const int _sampleSize = 32;

  static final Map<String, ArtworkPalette?> _cache = {};

  /// Palette for [artworkPath] (a local file, a `file://` URI or an `https`
  /// URL). Returns null when the cover cannot be read or holds no usable
  /// colour.
  static Future<ArtworkPalette?> load(String? artworkPath) async {
    final key = artworkPath?.trim() ?? '';
    if (key.isEmpty || key.startsWith('assets/') || key.startsWith('asset://')) {
      return null;
    }
    if (_cache.containsKey(key)) return _cache[key];

    // Network cover: take the colours from the image the player already shows.
    // Never start a second download for a palette.
    if (_isNetwork(key)) {
      ArtworkPalette? palette;
      try {
        palette = await _paletteFromLoadedCover(key);
      } catch (e) {
        debugPrint('Artwork palette skipped for $key: $e');
      }
      // A miss is not remembered: the cover may still be downloading.
      if (palette != null) _remember(key, palette);
      return palette;
    }

    ArtworkPalette? palette;
    try {
      final bytes = await _readBytes(key);
      if (bytes != null && bytes.isNotEmpty) {
        palette = await _paletteFromBytes(bytes);
      }
    } catch (e) {
      debugPrint('Artwork palette skipped for $key: $e');
    }

    _remember(key, palette);
    return palette;
  }

  /// Palette from the Android MediaStore cover, once the cover widget has
  /// loaded it. Nothing is downloaded and nothing is queried twice: a cover
  /// that is not on screen yet gives null, and the player tries again.
  static Future<ArtworkPalette?> loadFromDeviceArtwork({
    int? songId,
    int? albumId,
  }) async {
    if (songId == null && albumId == null) return null;
    final key = 'media:${songId ?? ''}:${albumId ?? ''}';
    if (_cache.containsKey(key)) return _cache[key];

    final bytes = DeviceArtworkService.peek(songId: songId, albumId: albumId);
    if (bytes == null || bytes.isEmpty) return null;

    ArtworkPalette? palette;
    try {
      palette = await _paletteFromBytes(bytes);
    } catch (e) {
      debugPrint('Device artwork palette skipped for $key: $e');
    }
    if (palette != null) _remember(key, palette);
    return palette;
  }

  static bool _isNetwork(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  static void _remember(String key, ArtworkPalette? palette) {
    _cache[key] = palette;
    if (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Bytes of a cover file that is already on the phone.
  static Future<Uint8List?> _readBytes(String path) async {
    final localPath = AlbumArtwork.extractLocalFilePath(path);
    if (kIsWeb || localPath == null) {
      // MediaStore and network artwork are loaded by the widgets, not by path.
      return null;
    }
    final file = File(localPath);
    if (!file.existsSync()) return null;
    return file.readAsBytes();
  }

  /// Colours from the cover that is already in the image cache.
  ///
  /// The player cover uses the same [CachedNetworkImageProvider], so Flutter
  /// hands back the very image on screen: no new request and no new bytes. When
  /// the cover is not loaded yet, this returns null and downloads nothing.
  static Future<ArtworkPalette?> _paletteFromLoadedCover(String url) async {
    final provider = CachedNetworkImageProvider(url);
    final imageCache = PaintingBinding.instance.imageCache;
    if (!imageCache.containsKey(provider)) return null;

    final stream = provider.resolve(ImageConfiguration.empty);
    final completer = Completer<ui.Image?>();
    final listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (_, __) {
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    final ui.Image? image;
    try {
      image = await completer.future.timeout(
        _decodeTimeout,
        onTimeout: () => null,
      );
    } finally {
      stream.removeListener(listener);
    }
    // The image belongs to the cache: only the small copy is disposed.
    if (image == null) return null;
    return _paletteFromImage(image);
  }

  /// Shrinks the loaded cover to [_sampleSize] before reading its pixels, so a
  /// large cover does not copy megabytes of memory.
  static Future<ArtworkPalette?> _paletteFromImage(ui.Image image) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(
        0,
        0,
        _sampleSize.toDouble(),
        _sampleSize.toDouble(),
      ),
      Paint()..filterQuality = FilterQuality.low,
    );
    final picture = recorder.endRecording();
    ui.Image? small;
    try {
      small = await picture.toImage(_sampleSize, _sampleSize);
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return _pickColors(data.buffer.asUint8List());
    } finally {
      small?.dispose();
      picture.dispose();
    }
  }

  static Future<ArtworkPalette?> _paletteFromBytes(Uint8List bytes) async {
    final codec = await ui
        .instantiateImageCodec(
          bytes,
          targetWidth: _sampleSize,
          targetHeight: _sampleSize,
        )
        .timeout(_decodeTimeout);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return _pickColors(data.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }

  /// Groups pixels into 30° hue buckets and keeps the bucket that is both
  /// common and colourful. Grey pixels (very low saturation) are ignored so a
  /// black-and-white cover does not tint the whole screen grey.
  static ArtworkPalette? _pickColors(Uint8List rgba) {
    final count = rgba.length ~/ 4;
    if (count == 0) return null;

    final hueCounts = <int, int>{};
    final hueRed = <int, double>{};
    final hueGreen = <int, double>{};
    final hueBlue = <int, double>{};

    for (var i = 0; i < count; i++) {
      final offset = i * 4;
      final alpha = rgba[offset + 3];
      if (alpha < 32) continue;

      final color = Color.fromARGB(
        255,
        rgba[offset],
        rgba[offset + 1],
        rgba[offset + 2],
      );
      final hsv = HSVColor.fromColor(color);
      if (hsv.saturation < 0.18) continue;

      // Mid-dark shades look best as background light; near-white pixels are
      // usually glare on the artwork and would wash the screen out.
      final valueWeight = 1.0 - (hsv.value - 0.6).abs();
      if (valueWeight <= 0) continue;

      final bucket = (hsv.hue / 30).floor() % 12;
      final weight = hsv.saturation * valueWeight;
      hueCounts[bucket] = (hueCounts[bucket] ?? 0) + 1;
      hueRed[bucket] = (hueRed[bucket] ?? 0) + color.r * weight;
      hueGreen[bucket] = (hueGreen[bucket] ?? 0) + color.g * weight;
      hueBlue[bucket] = (hueBlue[bucket] ?? 0) + color.b * weight;
    }

    if (hueCounts.isEmpty) return null;

    var bestBucket = -1;
    var bestScore = 0.0;
    hueCounts.forEach((bucket, hits) {
      final score = hits.toDouble();
      if (score > bestScore) {
        bestScore = score;
        bestBucket = bucket;
      }
    });
    if (bestBucket < 0 || bestScore == 0) return null;

    double hits = hueCounts[bestBucket]!.toDouble();
    final raw = Color.fromARGB(
      255,
      (hueRed[bestBucket]! / hits).round().clamp(0, 255),
      (hueGreen[bestBucket]! / hits).round().clamp(0, 255),
      (hueBlue[bestBucket]! / hits).round().clamp(0, 255),
    );

    final baseHsv = HSVColor.fromColor(raw);
    final primary = baseHsv
        .withSaturation(baseHsv.saturation.clamp(0.52, 0.85))
        .withValue(baseHsv.value.clamp(0.62, 0.88))
        .toColor();
    final secondary = HSVColor.fromColor(primary)
        .withHue((baseHsv.hue + 42) % 360)
        .withSaturation(baseHsv.saturation.clamp(0.5, 0.8))
        .withValue(baseHsv.value.clamp(0.55, 0.8))
        .toColor();

    return ArtworkPalette(primary: primary, secondary: secondary);
  }

  /// Test hook: drops the session cache.
  @visibleForTesting
  static void clearCache() => _cache.clear();
}

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/core/services/artwork_palette_service.dart';
import 'package:soundwave/core/services/device_artwork_service.dart';

Future<Uint8List> _coverPng(Color color) async {
  final image = _paintImage(color);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

ui.Image _paintImage(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 64, 64),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  return picture.toImageSync(64, 64);
}

/// Paints a solid cover and encodes it as a real PNG, then reads the palette
/// back through the same path a downloaded cover uses (a file on disk).
Future<String> _writeCover(Directory dir, String name, Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 64, 64),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(64, 64);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('${dir.path}/$name.png');
    await file.writeAsBytes(data!.buffer.asUint8List());
    return file.path;
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    ArtworkPaletteService.clearCache();
    DeviceArtworkService.clearCache();
    tempDir = Directory.systemTemp.createTempSync('sw_palette_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('takes a readable colour from a blue cover', () async {
    final path = await _writeCover(tempDir, 'blue', const Color(0xFF1E5FD0));

    final palette = await ArtworkPaletteService.load(path);

    expect(palette, isNotNull);
    final hue = HSVColor.fromColor(palette!.primary).hue;
    expect(hue, inInclusiveRange(195, 245));
    final hsv = HSVColor.fromColor(palette.primary);
    expect(hsv.saturation, greaterThanOrEqualTo(0.5));
    expect(hsv.value, inInclusiveRange(0.6, 0.9));
    expect(palette.secondary, isNot(palette.primary));
  });

  test('ignores a grey cover instead of tinting the screen grey', () async {
    final path = await _writeCover(tempDir, 'grey', const Color(0xFF808080));

    final palette = await ArtworkPaletteService.load(path);

    expect(palette, isNull);
  });

  test('missing file gives no palette and is cached as empty', () async {
    final path = '${tempDir.path}/nope.png';

    expect(await ArtworkPaletteService.load(path), isNull);
    expect(await ArtworkPaletteService.load(path), isNull);
  });

  test('takes colours from the cover the player already loaded', () async {
    const url = 'https://example.com/already-loaded.jpg';
    final image = _paintImage(const Color(0xFF1E5FD0));
    final provider = CachedNetworkImageProvider(url);
    PaintingBinding.instance.imageCache.putIfAbsent(
      provider,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image)),
      ),
    );

    final palette = await ArtworkPaletteService.load(url);

    expect(palette, isNotNull);
    expect(
      HSVColor.fromColor(palette!.primary).hue,
      inInclusiveRange(195, 245),
    );
    PaintingBinding.instance.imageCache.clear();
    image.dispose();
  });

  test('a cover that is not loaded gives no palette and starts no download',
      () async {
    const url = 'https://example.com/not-loaded-yet.jpg';
    final provider = CachedNetworkImageProvider(url);

    expect(await ArtworkPaletteService.load(url), isNull);
    // A download would show up as a tracked image in Flutter's image cache.
    expect(PaintingBinding.instance.imageCache.statusForKey(provider).tracked,
        isFalse);
  });

  test('takes colours from the MediaStore cover the widget loaded', () async {
    DeviceArtworkService.remember(
      songId: 42,
      albumId: 7,
      bytes: await _coverPng(const Color(0xFF1E5FD0)),
    );

    final palette =
        await ArtworkPaletteService.loadFromDeviceArtwork(songId: 42);

    expect(palette, isNotNull);
    expect(
      HSVColor.fromColor(palette!.primary).hue,
      inInclusiveRange(195, 245),
    );
    // The album id shares the same bytes, so it gives the same colour.
    expect(
      await ArtworkPaletteService.loadFromDeviceArtwork(albumId: 7),
      palette,
    );
  });

  test('a MediaStore cover that is not loaded gives no palette', () async {
    expect(
      await ArtworkPaletteService.loadFromDeviceArtwork(songId: 99),
      isNull,
    );
  });
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Downloads a release APK and hands it to the Android package installer.
///
/// Because every release is signed with the same key, Android installs the new
/// version on top of the old one — no uninstall, no data loss.
class ApkInstaller {
  ApkInstaller._();

  static const MethodChannel _channel = MethodChannel('soundwave/installer');

  /// How long the update server may stay silent before the download fails
  /// instead of leaving the dialog spinning forever.
  static const Duration _connectTimeout = Duration(seconds: 30);
  static const Duration _stallTimeout = Duration(seconds: 20);

  /// Anything smaller than this cannot be a real SoundWave APK, so a truncated
  /// download or an error page is rejected before Android sees it.
  static const int _minimumApkBytes = 1024 * 1024;

  /// Downloads [url] into the app cache and returns the saved file.
  static Future<File> download(
    String url,
    String version, {
    void Function(double progress)? onProgress,
  }) async {
    final cache = await getTemporaryDirectory();
    final dir = Directory('${cache.path}/updates');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final file = File('${dir.path}/soundwave-$version.apk');
    if (await file.exists()) {
      await file.delete();
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await client.send(request).timeout(_connectTimeout);
      if (response.statusCode != 200) {
        throw Exception('Download failed (HTTP ${response.statusCode}).');
      }

      final contentType = (response.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/html') ||
          contentType.contains('application/json')) {
        throw Exception('The update server returned a web page, not an APK.');
      }

      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        // Fails after a stalled socket instead of waiting on it indefinitely.
        await for (final chunk in response.stream.timeout(_stallTimeout)) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }

      if (received == 0) {
        throw Exception('The update download was empty.');
      }
      await _verifyApk(file);
    } finally {
      client.close();
    }

    return file;
  }

  /// Rejects a file that is too small or is not a zip archive, because an APK
  /// is always a zip. Without this a saved error page is handed to the package
  /// installer, which then fails with an unreadable parse error.
  static Future<void> _verifyApk(File file) async {
    final length = await file.length();
    if (length < _minimumApkBytes) {
      await file.delete();
      throw Exception('The downloaded update is incomplete ($length bytes).');
    }

    final raf = await file.open();
    late final bool isZip;
    try {
      final header = await raf.read(4);
      isZip = header.length == 4 &&
          header[0] == 0x50 &&
          header[1] == 0x4B &&
          header[2] == 0x03 &&
          header[3] == 0x04;
    } finally {
      await raf.close();
    }

    if (!isZip) {
      await file.delete();
      throw Exception('The downloaded update is not a valid APK.');
    }
  }

  /// Opens the system installer for [apk]. Returns `false` when Android first
  /// needs the user to allow installing from SoundWave (that settings screen is
  /// opened instead), so the caller can ask the user to try again.
  static Future<bool> install(File apk) async {
    final opened = await _channel.invokeMethod<bool>('installApk', {
      'path': apk.path,
    });
    return opened ?? false;
  }
}

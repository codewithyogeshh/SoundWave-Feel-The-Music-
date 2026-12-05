import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:soundwave/features/update/services/apk_checksum.dart';

/// Downloads a release APK, verifies it against the checksum published with the
/// release and hands it to the Android package installer.
///
/// A download whose bytes do not match the published SHA-256 is never installed:
/// it is deleted and fetched again, and when that retry also fails the update is
/// stopped with [ApkChecksumException].
///
/// Because every release is signed with the same key, Android installs the new
/// version on top of the old one — no uninstall, no data loss.
class ApkInstaller {
  ApkInstaller._();

  static const MethodChannel _channel = MethodChannel('soundwave/installer');

  /// One retry, so a corrupted transfer gets a second chance before the update
  /// is abandoned.
  static const int _maxDownloadAttempts = 2;

  /// Downloads [url] into the app cache, verifies it and returns the saved file.
  ///
  /// The expected SHA-256 comes from [expectedSha256] (GitHub's asset `digest`)
  /// or, when that is missing, from the small `checksumUrl` sidecar file.
  static Future<File> download(
    String url,
    String version, {
    String? expectedSha256,
    String? checksumUrl,
    void Function(double progress)? onProgress,
    http.Client? client,
  }) async {
    final expected =
        ApkChecksum.parse(expectedSha256) ??
        await _checksumFromSidecar(checksumUrl, client);

    if (expected == null) {
      throw const ApkChecksumException(
        'This release has no published checksum, so the update was not '
        'installed. Use “Open in browser” to download it instead.',
      );
    }

    for (var attempt = 1; attempt <= _maxDownloadAttempts; attempt++) {
      final file = await _downloadOnce(
        url,
        version,
        onProgress: onProgress,
        client: client,
      );
      final actual = await ApkChecksum.ofFile(file);

      if (actual == expected) {
        debugPrint('ApkInstaller: checksum verified on attempt $attempt');
        return file;
      }

      debugPrint(
        'ApkInstaller: checksum mismatch on attempt $attempt '
        '(expected $expected, got $actual)',
      );
      await _deleteQuietly(file);
    }

    throw const ApkChecksumException(
      'The update file did not match its published checksum after two '
      'downloads, so nothing was installed. Tap Update now to try again on a '
      'stable connection.',
    );
  }

  /// Fetches the checksum published next to the APK (`<apk>.sha256`).
  static Future<String?> _checksumFromSidecar(
    String? url,
    http.Client? injected,
  ) async {
    if (url == null || url.isEmpty) return null;

    final client = injected ?? http.Client();
    try {
      final response = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      return ApkChecksum.parse(response.body);
    } catch (error) {
      debugPrint('ApkInstaller: checksum file unavailable: $error');
      return null;
    } finally {
      // An injected client is owned by the caller and reused across attempts.
      if (injected == null) client.close();
    }
  }

  /// One full transfer of [url] into the app cache.
  static Future<File> _downloadOnce(
    String url,
    String version, {
    void Function(double progress)? onProgress,
    http.Client? client,
  }) async {
    final cache = await getTemporaryDirectory();
    final dir = Directory('${cache.path}/updates');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final file = File('${dir.path}/soundwave-$version.apk');
    await _deleteQuietly(file);

    final httpClient = client ?? http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await httpClient.send(request);
      if (response.statusCode != 200) {
        throw Exception('Download failed (HTTP ${response.statusCode}).');
      }

      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }
    } finally {
      // An injected client is owned by the caller and reused across attempts.
      if (client == null) httpClient.close();
    }

    return file;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (error) {
      debugPrint('ApkInstaller: could not remove ${file.path}: $error');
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

import 'dart:io';

import 'package:crypto/crypto.dart';

/// Raised when an update APK cannot be trusted, so nothing is installed.
class ApkChecksumException implements Exception {
  const ApkChecksumException(this.message);

  /// User-facing explanation of why the update was stopped.
  final String message;

  @override
  String toString() => message;
}

/// SHA-256 helpers for update APKs.
///
/// The checksum comes from the GitHub release itself: either the asset's
/// `digest` field (`sha256:abc…`) or the `.apk.sha256` file published next to
/// the APK. Both are turned into the same lowercase hex string.
class ApkChecksum {
  ApkChecksum._();

  static final RegExp _hex64 = RegExp(r'^[0-9a-f]{64}$');

  /// Reads a SHA-256 out of [raw], which may be a plain digest, GitHub's
  /// `sha256:<hex>` digest, or a `sha256sum` line (`<hex>  file.apk`).
  /// Returns `null` when no valid SHA-256 is present.
  static String? parse(String? raw) {
    if (raw == null) return null;

    var text = raw.trim().toLowerCase();
    if (text.isEmpty) return null;
    if (text.startsWith('sha256:')) {
      text = text.substring('sha256:'.length).trim();
    }

    final first = text.split(RegExp(r'\s+')).first;
    return _hex64.hasMatch(first) ? first : null;
  }

  /// SHA-256 of [file] as lowercase hex. The file is streamed, so an 80 MB APK
  /// is never held in memory.
  static Future<String> ofFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// True when the bytes of [file] match [expected].
  static Future<bool> matches(File file, String expected) async {
    final wanted = parse(expected);
    if (wanted == null) return false;
    return await ofFile(file) == wanted;
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

enum DownloadChecksumAlgorithm { md5, sha256 }

/// A checksum the download server published for the whole file.
///
/// CDNs expose the value in different headers. This class reads the common
/// ones and then hashes the finished file once, so a partial or corrupted
/// transfer never becomes an offline track.
class DownloadChecksum {
  const DownloadChecksum(this.algorithm, this.expectedHex);

  final DownloadChecksumAlgorithm algorithm;

  /// Lowercase hex digest of the whole file.
  final String expectedHex;

  /// Reads a checksum from [headers], or returns null when the server did not
  /// publish one. Size checks still apply in that case.
  static DownloadChecksum? fromHeaders(Map<String, String> headers) {
    final lower = <String, String>{
      for (final entry in headers.entries) entry.key.toLowerCase(): entry.value,
    };

    final contentMd5 = lower['content-md5'];
    if (contentMd5 != null) {
      final hex = _base64ToHex(contentMd5);
      if (hex != null && hex.length == 32) {
        return DownloadChecksum(DownloadChecksumAlgorithm.md5, hex);
      }
    }

    // RFC 3230 `Digest` and RFC 9530 `Content-Digest`.
    for (final key in const ['digest', 'content-digest']) {
      final value = lower[key];
      if (value == null) continue;
      final parsed = _parseDigestList(value);
      if (parsed != null) return parsed;
    }

    // Google Cloud Storage and S3 publish one or more hashes this way.
    final googleHash = lower['x-goog-hash'];
    if (googleHash != null) {
      final parsed = _parseDigestList(googleHash);
      if (parsed != null) return parsed;
    }

    final amzSha256 = lower['x-amz-checksum-sha256'];
    if (amzSha256 != null) {
      final hex = _base64ToHex(amzSha256);
      if (hex != null && hex.length == 64) {
        return DownloadChecksum(DownloadChecksumAlgorithm.sha256, hex);
      }
    }

    for (final key in const ['x-checksum-sha256', 'x-content-sha256']) {
      final value = lower[key]?.trim().toLowerCase();
      if (value != null && _isHex(value, 64)) {
        return DownloadChecksum(DownloadChecksumAlgorithm.sha256, value);
      }
    }

    // A plain MD5 ETag (quoted or not) is a weak but useful integrity signal.
    final etag = lower['etag'];
    if (etag != null) {
      var candidate = etag.trim();
      if (candidate.startsWith('W/')) candidate = candidate.substring(2);
      if (candidate.length >= 2 &&
          candidate.startsWith('"') &&
          candidate.endsWith('"')) {
        candidate = candidate.substring(1, candidate.length - 1);
      }
      final hex = candidate.toLowerCase();
      if (_isHex(hex, 32)) {
        return DownloadChecksum(DownloadChecksumAlgorithm.md5, hex);
      }
    }

    return null;
  }

  /// True when the bytes of [file] match [expectedHex].
  Future<bool> matches(File file) async {
    final digest = await _hasher.bind(file.openRead()).first;
    return digest.toString() == expectedHex;
  }

  Hash get _hasher =>
      algorithm == DownloadChecksumAlgorithm.sha256 ? sha256 : md5;

  static DownloadChecksum? _parseDigestList(String raw) {
    for (final part in raw.split(',')) {
      final trimmed = part.trim();
      final equals = trimmed.indexOf('=');
      if (equals <= 0) continue;

      final name = trimmed.substring(0, equals).trim().toLowerCase();
      var value = trimmed.substring(equals + 1).trim();
      // RFC 9530 wraps the value in colons: sha-256=:base64:
      if (value.length >= 2 && value.startsWith(':') && value.endsWith(':')) {
        value = value.substring(1, value.length - 1);
      }

      if (name == 'sha-256' || name == 'sha256') {
        final hex = _base64ToHex(value) ?? _plainHex(value, 64);
        if (hex != null) {
          return DownloadChecksum(DownloadChecksumAlgorithm.sha256, hex);
        }
      } else if (name == 'md5') {
        final hex = _base64ToHex(value) ?? _plainHex(value, 32);
        if (hex != null) {
          return DownloadChecksum(DownloadChecksumAlgorithm.md5, hex);
        }
      }
    }
    return null;
  }

  static String? _plainHex(String value, int length) {
    final hex = value.trim().toLowerCase();
    return _isHex(hex, length) ? hex : null;
  }

  static bool _isHex(String value, int length) =>
      value.length == length && RegExp(r'^[0-9a-f]+$').hasMatch(value);

  static String? _base64ToHex(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    try {
      final bytes = base64.decode(base64.normalize(trimmed));
      return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    } catch (_) {
      return null;
    }
  }
}

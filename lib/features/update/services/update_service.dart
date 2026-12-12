import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:soundwave/features/update/services/apk_checksum.dart';

/// A GitHub release that is newer than the build installed on the phone.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.currentVersion,
    required this.downloadUrl,
    required this.releaseUrl,
    this.sha256,
    this.checksumUrl,
  });

  /// Latest release version without the leading `v`, e.g. `1.3.2`.
  final String version;

  /// Version of the running build, e.g. `1.3.1`.
  final String currentVersion;

  /// Direct `.apk` asset of the release when available, otherwise its page.
  final String downloadUrl;

  /// Human-facing release page.
  final String releaseUrl;

  /// SHA-256 of the APK published with the release (GitHub's asset `digest`),
  /// lowercase hex. The install is refused when the download does not match it.
  final String? sha256;

  /// The `<apk>.sha256` asset of the release, used when [sha256] is missing.
  final String? checksumUrl;
}

/// Best-effort check of the public GitHub releases feed, so the app can tell
/// the user about a newer APK without anyone hunting for it by hand.
class UpdateService {
  UpdateService._();

  static const String _owner = 'codewithyogeshh';
  static const String _repo = 'SoundWave-Feel-The-Music-';
  static const String _latestReleaseApi =
      'https://api.github.com/repos/$_owner/$_repo/releases/latest';

  /// Version baked in by the release workflow
  /// (`flutter build apk --dart-define=SOUNDWAVE_VERSION=1.7.97`). It has no
  /// default, so a release build without the define skips the update check
  /// instead of guessing a version.
  static const String _buildVersion = String.fromEnvironment(
    'SOUNDWAVE_VERSION',
  );

  /// Debug-only fallback so the update flow can be exercised on a dev build
  /// without a release `--dart-define`. Never used in release builds.
  static const String _debugFallbackVersion = '1.7.97';

  /// Debug-only override: pretend the build is this version, so an up-to-date
  /// dev build can still show the update popup.
  static const String _debugVersionOverride = String.fromEnvironment(
    'SOUNDWAVE_DEBUG_VERSION',
  );

  static String? _cachedVersion;

  /// Reads the installed version once and remembers it.
  ///
  /// A release build normally carries `SOUNDWAVE_VERSION`. Store builds (for
  /// example Orion Store) have no such define, so they fall back to the APK's
  /// real `versionName`. That keeps the update popup working for every
  /// installer.
  static Future<String?> resolveInstalledVersion() async {
    final cached = _cachedVersion;
    if (cached != null) return cached;

    final defined = _buildVersion.trim();
    if (defined.isNotEmpty) {
      _cachedVersion = defined;
      return defined;
    }

    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      if (version.isNotEmpty) {
        _cachedVersion = version;
        return version;
      }
    } catch (e) {
      debugPrint('UpdateService: PackageInfo unavailable: $e');
    }

    if (kDebugMode) {
      final override = _debugVersionOverride.trim();
      _cachedVersion = override.isNotEmpty ? override : _debugFallbackVersion;
      return _cachedVersion;
    }
    return null;
  }

  /// The last resolved version, or the build define when resolution has not
  /// run yet. `null` means there is no version to compare.
  static String? get installedVersion {
    final cached = _cachedVersion;
    if (cached != null) return cached;
    final defined = _buildVersion.trim();
    return defined.isEmpty ? null : defined;
  }

  /// Returns the newer release, or `null` when the app is up to date, offline,
  /// or not running as the Android APK (web builds have nothing to update).
  static Future<UpdateInfo?> check() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;

    final installed = await resolveInstalledVersion();
    if (installed == null) return null;

    try {
      final response = await http
          .get(
            Uri.parse(_latestReleaseApi),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'SoundWave-App',
            },
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        debugPrint('UpdateService: GitHub answered ${response.statusCode}');
        return null;
      }

      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return null;
      return parseRelease(body, installed);
    } catch (e) {
      // Offline or rate-limited: this check is optional, never block the app.
      debugPrint('UpdateService: update check skipped: $e');
      return null;
    }
  }

  /// Turns a GitHub release JSON object into an [UpdateInfo] when it is newer
  /// than [installed], otherwise `null`.
  @visibleForTesting
  static UpdateInfo? parseRelease(Map<String, dynamic> body, String installed) {
    final tag = (body['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) return null;

    final latest = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (!isNewer(latest, installed)) return null;

    final releaseUrl =
        (body['html_url'] as String?) ??
        'https://github.com/$_owner/$_repo/releases/latest';

    var downloadUrl = releaseUrl;
    String? sha256;
    String? checksumUrl;
    final assets = body['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map &&
            asset['name'] is String &&
            asset['browser_download_url'] is String &&
            (asset['name'] as String).toLowerCase().endsWith('.apk')) {
          downloadUrl = asset['browser_download_url'] as String;
          sha256 = ApkChecksum.parse(asset['digest'] as String?);
          break;
        }
      }

      if (sha256 == null) {
        for (final asset in assets) {
          if (asset is Map &&
              asset['name'] is String &&
              asset['browser_download_url'] is String &&
              (asset['name'] as String).toLowerCase().endsWith('.sha256')) {
            checksumUrl = asset['browser_download_url'] as String;
            break;
          }
        }
      }
    }

    return UpdateInfo(
      version: latest,
      currentVersion: installed,
      downloadUrl: downloadUrl,
      releaseUrl: releaseUrl,
      sha256: sha256,
      checksumUrl: checksumUrl,
    );
  }

  /// True when [candidate] is a higher release than [installed]
  /// (`1.3.2` > `1.3.1`, `1.4` > `1.3.9`).
  @visibleForTesting
  static bool isNewer(String candidate, String installed) {
    final latest = _segments(candidate);
    final current = _segments(installed);
    final length = latest.length > current.length
        ? latest.length
        : current.length;

    for (var i = 0; i < length; i++) {
      final left = i < latest.length ? latest[i] : 0;
      final right = i < current.length ? current[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  static List<int> _segments(String version) {
    final core = version.split('+').first.split('-').first.trim();
    return core
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soundwave/features/maintenance/models/maintenance_config.dart';

/// Reads the maintenance switch from a config-only branch of the public
/// repository and keeps the last answer on the phone.
///
/// The file lives on its own branch, not on `main`, so changing the switch
/// never starts a release build.
///
/// The app is offline-first, so a failed request never blocks it: the cached
/// answer is used for [maxCacheAge], and after that the app starts normally
/// instead of locking the user out during an internet outage.
class MaintenanceService {
  MaintenanceService._();

  /// Override with `--dart-define=SOUNDWAVE_MAINTENANCE_URL=...` when the
  /// config file lives somewhere else.
  static const String configUrl = String.fromEnvironment(
    'SOUNDWAVE_MAINTENANCE_URL',
    defaultValue:
        'https://raw.githubusercontent.com/codewithyogeshh/'
        'SoundWave-Feel-The-Music-/config/maintenance.json',
  );

  static const Duration requestTimeout = Duration(seconds: 6);
  static const Duration maxCacheAge = Duration(hours: 2);

  static const String _cacheKey = 'sw_maintenance_config_v1';
  static const String _cacheAtKey = 'sw_maintenance_config_at_v1';

  /// Fetches the current switch. Returns null when the phone is offline, the
  /// request is slow, or the file is not valid JSON.
  static Future<MaintenanceConfig?> fetch() async {
    try {
      final uri = Uri.parse(
        '$configUrl?v=${DateTime.now().millisecondsSinceEpoch}',
      );
      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
              'User-Agent': 'SoundWave-App',
            },
          )
          .timeout(requestTimeout);

      if (response.statusCode != 200) {
        debugPrint(
          'MaintenanceService: server answered ${response.statusCode}',
        );
        return null;
      }

      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map<String, dynamic>) return null;
      return MaintenanceConfig.fromJson(body);
    } catch (e) {
      debugPrint('MaintenanceService: check skipped: $e');
      return null;
    }
  }

  /// Last successful answer, or null when it is too old to trust.
  static MaintenanceConfig? readCache(SharedPreferences prefs) {
    try {
      final savedAt = prefs.getInt(_cacheAtKey);
      if (savedAt == null) return null;
      final age = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(savedAt),
      );
      if (age > maxCacheAge) return null;

      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return null;
      final body = jsonDecode(raw);
      if (body is! Map<String, dynamic>) return null;
      return MaintenanceConfig.fromJson(body);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeCache(
    SharedPreferences prefs,
    MaintenanceConfig config,
  ) async {
    await prefs.setString(_cacheKey, jsonEncode(config.toJson()));
    await prefs.setInt(_cacheAtKey, DateTime.now().millisecondsSinceEpoch);
  }
}

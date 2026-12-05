import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Reports the active network transport so downloads can respect the
/// "Wi-Fi only" preference without adding a connectivity plugin.
class NetworkService {
  static const MethodChannel _channel = MethodChannel('soundwave/network');

  /// True for Wi-Fi or ethernet, false for mobile data, null when the platform
  /// cannot answer (tests, web, unsupported platforms). Callers should treat
  /// null as unknown and allow the download.
  static Future<bool?> isWifiOrEthernet() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<bool>('isWifiOrEthernet');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// Remote maintenance switch for the app.
///
/// The file `maintenance.json` on the `config` branch of the repository is read
/// at runtime, so maintenance can start or stop without publishing a new APK.
class MaintenanceConfig {
  const MaintenanceConfig({
    this.enabled = false,
    this.title = 'SoundWave is getting better',
    this.message =
        'We are improving the app to make it faster and smoother. '
        'Please come back in a few minutes.',
    this.allowOfflinePlayback = true,
    this.endsAt,
  });

  /// Switch used until the first remote answer arrives.
  static const MaintenanceConfig disabled = MaintenanceConfig();

  final bool enabled;
  final String title;
  final String message;

  /// When true the user may still play downloaded and local songs while the
  /// online part of the app is paused.
  final bool allowOfflinePlayback;

  /// Optional time after which maintenance stops by itself.
  final DateTime? endsAt;

  /// True only while the switch is on and [endsAt] (when set) has not passed.
  bool get activeNow {
    if (!enabled) return false;
    final end = endsAt;
    return end == null || end.isAfter(DateTime.now());
  }

  factory MaintenanceConfig.fromJson(Map<String, dynamic> json) {
    final end = _asText(json['endsAt']);
    final title = _asText(json['title']);
    final message = _asText(json['message']);
    return MaintenanceConfig(
      enabled: _asBool(json['enabled']),
      title: title == null || title.isEmpty ? disabled.title : title,
      message: message == null || message.isEmpty ? disabled.message : message,
      allowOfflinePlayback: json.containsKey('allowOfflinePlayback')
          ? _asBool(json['allowOfflinePlayback'])
          : disabled.allowOfflinePlayback,
      endsAt: end == null || end.isEmpty
          ? null
          : DateTime.tryParse(end)?.toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'title': title,
    'message': message,
    'allowOfflinePlayback': allowOfflinePlayback,
    'endsAt': endsAt?.toUtc().toIso8601String(),
  };

  /// Accepts real booleans and the strings "true"/"false"/"1"/"0", so a hand
  /// edited config file can never crash the app.
  static bool _asBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final text = value.trim().toLowerCase();
      return text == 'true' || text == '1' || text == 'yes' || text == 'on';
    }
    return false;
  }

  static String? _asText(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }
}

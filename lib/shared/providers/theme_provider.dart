import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';

final themeProvider = NotifierProvider<ThemeNotifier, AppThemeType>(ThemeNotifier.new);

class ThemeNotifier extends Notifier<AppThemeType> {
  /// Preference key for the chosen app theme. Public so startup can reconcile
  /// the Liquid Glass flag with the saved theme before the first frame.
  static const String themePrefKey = 'soundwave_app_theme';

  @override
  AppThemeType build() {
    final storage = ref.read(storageServiceProvider);
    final saved = storage.prefs.getString(themePrefKey);
    if (saved != null) {
      try {
        return AppThemeType.values.firstWhere(
          (t) => t.name == saved,
          orElse: () => AppThemeType.midnightOled,
        );
      } catch (_) {
        return AppThemeType.midnightOled;
      }
    }
    return AppThemeType.midnightOled;
  }

  Future<void> setTheme(AppThemeType theme) async {
    state = theme;
    final storage = ref.read(storageServiceProvider);
    await storage.prefs.setString(themePrefKey, theme.name);
    // Choosing the Liquid Glass theme enables the translucent surface material;
    // any other theme returns to the standard surfaces.
    try {
      await ref
          .read(liquidGlassProvider.notifier)
          .setEnabled(theme == AppThemeType.liquidGlass);
    } catch (_) {}
  }
}

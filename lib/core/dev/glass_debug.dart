import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// How the app should treat the Liquid Glass material while measuring.
///
/// [theme] is the real behaviour: the material follows the chosen theme. The
/// other two are for scrolling the same list with and without the expensive
/// panes and comparing frame times — [glass] forces the material on, [flat]
/// turns it off and drops every backdrop blur.
enum GlassDebugMode {
  theme,
  glass,
  flat;

  String get label => switch (this) {
        GlassDebugMode.theme => 'Glass: theme',
        GlassDebugMode.glass => 'Glass: on',
        GlassDebugMode.flat => 'Glass: flat',
      };
}

/// Build-time opt-in, so a shipped APK stays clean by default.
///
/// Pass `--dart-define=SOUNDWAVE_GLASS_DEBUG=true` to keep the pill (the Build
/// APK workflow has a checkbox that adds it), which builds a normally signed
/// release APK that can be installed over the existing app for measuring. With
/// the define absent the value is false at compile time, so a plain
/// `flutter build apk --release` — what every normal release runs — never shows
/// it.
bool get glassDebugToggleAvailable =>
    const bool.fromEnvironment('SOUNDWAVE_GLASS_DEBUG');

final glassDebugModeProvider =
    NotifierProvider<GlassDebugModeNotifier, GlassDebugMode>(
  GlassDebugModeNotifier.new,
);

/// In memory only, so a restart always lands back on the saved theme.
class GlassDebugModeNotifier extends Notifier<GlassDebugMode> {
  @override
  GlassDebugMode build() => GlassDebugMode.theme;

  void cycle() {
    final next = (state.index + 1) % GlassDebugMode.values.length;
    state = GlassDebugMode.values[next];
  }
}

/// True while the flat baseline is forced. Glass panes read this so they skip
/// the BackdropFilter pass instead of blurring the screen being measured.
final glassDebugBlurOffProvider = Provider<bool>(
  (ref) => ref.watch(glassDebugModeProvider) == GlassDebugMode.flat,
);

/// Small pill that cycles theme → glass on → flat, for A/B measuring scroll
/// frame times on a real device. It drives the same flag the whole app already
/// listens to, so the background wash and the player bars follow immediately.
///
/// It hugs the left edge and sits in the middle of the screen, so it never
/// covers an app bar action or the mini player. A long press folds it into a
/// small dot; a tap on the dot brings the pill back.
class GlassDebugBadge extends ConsumerStatefulWidget {
  const GlassDebugBadge({super.key});

  @override
  ConsumerState<GlassDebugBadge> createState() => _GlassDebugBadgeState();
}

class _GlassDebugBadgeState extends ConsumerState<GlassDebugBadge> {
  /// Folded away by the user for this session, so a long scroll has no
  /// overlay on top of it.
  bool _folded = false;

  void _cycleMode() {
    HapticFeedback.selectionClick();
    final notifier = ref.read(glassDebugModeProvider.notifier);
    notifier.cycle();
    final wantsGlass = switch (ref.read(glassDebugModeProvider)) {
      GlassDebugMode.theme =>
        ref.read(themeProvider) == AppThemeType.liquidGlass,
      GlassDebugMode.glass => true,
      GlassDebugMode.flat => false,
    };
    ref.read(liquidGlassProvider.notifier).setEnabled(wantsGlass);
  }

  @override
  Widget build(BuildContext context) {
    if (!glassDebugToggleAvailable) return const SizedBox.shrink();

    final mode = ref.watch(glassDebugModeProvider);
    final accent = switch (mode) {
      GlassDebugMode.theme => Colors.white70,
      GlassDebugMode.glass => const Color(0xFF64D2FF),
      GlassDebugMode.flat => const Color(0xFFFFB86B),
    };

    return SafeArea(
      child: Align(
        alignment: Alignment.centerLeft,
        child: _folded
            ? _Dot(onTap: () => setState(() => _folded = false))
            : _Pill(
                label: mode.label,
                accent: accent,
                onTap: _cycleMode,
                onLongPress: () {
                  HapticFeedback.selectionClick();
                  setState(() => _folded = true);
                },
              ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.accent,
    required this.onTap,
    required this.onLongPress,
  });

  final String label;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(20)),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.fromLTRB(7, 5, 9, 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(20),
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.layers_rounded, size: 12, color: accent),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: accent,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the pill leaves behind after a long press: a small tap target on the
/// edge that stays out of the way of the content being measured.
class _Dot extends StatelessWidget {
  const _Dot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(20)),
        onTap: onTap,
        child: Container(
          width: 18,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.32),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(20),
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Icon(
            Icons.layers_rounded,
            size: 10,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}

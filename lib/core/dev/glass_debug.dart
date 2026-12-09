import 'dart:async';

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
/// small dot; a tap on the dot brings the pill back. The pill also shows the
/// frames per second of the last second, so the modes can be compared as
/// numbers instead of by eye.
class GlassDebugBadge extends ConsumerStatefulWidget {
  const GlassDebugBadge({super.key});

  @override
  ConsumerState<GlassDebugBadge> createState() => _GlassDebugBadgeState();
}

class _GlassDebugBadgeState extends ConsumerState<GlassDebugBadge> {
  /// Folded away by the user for this session, so a long scroll has no
  /// overlay on top of it.
  bool _folded = false;

  /// Frames per second of the last second, or null before the first reading.
  int? _fps;
  final List<double> _frameSpans = <double>[];
  Timer? _fpsTimer;

  @override
  void initState() {
    super.initState();
    // A normal release build has no pill, so it also pays nothing for the
    // frame timings.
    if (!glassDebugToggleAvailable) return;
    WidgetsBinding.instance.addTimingsCallback(_collectFrameTimings);
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) => _readFps());
  }

  @override
  void dispose() {
    if (glassDebugToggleAvailable) {
      WidgetsBinding.instance.removeTimingsCallback(_collectFrameTimings);
    }
    _fpsTimer?.cancel();
    super.dispose();
  }

  void _collectFrameTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      _frameSpans.add(timing.totalSpan.inMicroseconds / 1000000);
    }
  }

  void _readFps() {
    if (!mounted || _frameSpans.isEmpty) return;
    final total = _frameSpans.fold<double>(0, (sum, span) => sum + span);
    final frames = _frameSpans.length;
    _frameSpans.clear();
    if (total <= 0) return;
    setState(() => _fps = (frames / total).round());
  }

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

  void _fold() {
    HapticFeedback.selectionClick();
    setState(() => _folded = true);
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
    final fps = _fps;
    final label = fps == null ? mode.label : '${mode.label} · ${fps}fps';

    return SafeArea(
      child: Align(
        alignment: Alignment.centerLeft,
        child: _GlassToggle(
          folded: _folded,
          accent: accent,
          label: label,
          onTap: _folded ? () => setState(() => _folded = false) : _cycleMode,
          onLongPress: _folded ? null : _fold,
        ),
      ),
    );
  }
}

/// One rounded tab on the left edge. It is wide enough to show the current
/// mode when open, and shrinks to a small dot when the user wants the screen
/// back. Both states share the same box, so the style lives in one place.
class _GlassToggle extends StatelessWidget {
  const _GlassToggle({
    required this.folded,
    required this.accent,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });

  static const _shape = BorderRadius.horizontal(right: Radius.circular(20));

  final bool folded;
  final Color accent;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.layers_rounded,
      size: folded ? 10 : 12,
      color: folded ? Colors.white.withValues(alpha: 0.7) : accent,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: _shape,
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          alignment: Alignment.centerLeft,
          child: Container(
            height: 34,
            width: folded ? 18 : null,
            padding: folded
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: folded ? 0.32 : 0.55),
              borderRadius: _shape,
              border: Border.all(
                color: Colors.white.withValues(alpha: folded ? 0.16 : 0.22),
              ),
            ),
            child: folded
                ? Center(child: icon)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      icon,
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
      ),
    );
  }
}

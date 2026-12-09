import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// How the app should treat the Liquid Glass material while measuring.
///
/// [theme] is the real behaviour: the material follows the chosen theme. [glass]
/// forces the material on and [flat] turns it off and drops every backdrop
/// blur, so the same list can be scrolled in both states and compared.
enum GlassDebugMode {
  theme,
  glass,
  flat;

  String get label => switch (this) {
        GlassDebugMode.theme => 'Theme',
        GlassDebugMode.glass => 'Glass',
        GlassDebugMode.flat => 'Flat',
      };
}

/// Build-time opt-in, so a shipped APK stays clean by default.
///
/// Pass `--dart-define=SOUNDWAVE_GLASS_DEBUG=true` to keep the panel (the Build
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

  void select(GlassDebugMode mode) {
    state = mode;
  }
}

/// True while the flat baseline is forced. Glass panes read this so they skip
/// the BackdropFilter pass instead of blurring the screen being measured.
final glassDebugBlurOffProvider = Provider<bool>(
  (ref) => ref.watch(glassDebugModeProvider) == GlassDebugMode.flat,
);

/// Small panel on the left edge with one chip per mode and the frame rate of
/// the last second, so the modes can be compared as numbers instead of by eye.
/// A long press folds it into a small dot; a tap on the dot brings it back.
///
/// It hugs the left edge and sits in the middle of the screen, so it never
/// covers an app bar action or the mini player.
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
    // A normal release build has no panel, so it also pays nothing for the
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

  void _select(GlassDebugMode mode) {
    HapticFeedback.selectionClick();
    ref.read(glassDebugModeProvider.notifier).select(mode);
    final wantsGlass = switch (mode) {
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

    return SafeArea(
      child: Align(
        alignment: Alignment.centerLeft,
        child: _GlassPanel(
          folded: _folded,
          mode: mode,
          fps: _fps,
          onOpen: () => setState(() => _folded = false),
          onFold: _fold,
          onSelect: _select,
        ),
      ),
    );
  }
}

/// One rounded tab on the left edge. Open it shows a chip per mode plus the
/// frame rate. Folded it shrinks to a small dot. Both states share the same
/// box, so the style lives in one place.
class _GlassPanel extends StatelessWidget {
  const _GlassPanel({
    required this.folded,
    required this.mode,
    required this.fps,
    required this.onOpen,
    required this.onFold,
    required this.onSelect,
  });

  static const _shape = BorderRadius.horizontal(right: Radius.circular(20));

  final bool folded;
  final GlassDebugMode mode;
  final int? fps;
  final VoidCallback onOpen;
  final VoidCallback onFold;
  final ValueChanged<GlassDebugMode> onSelect;

  Color _accent(GlassDebugMode mode) => switch (mode) {
        GlassDebugMode.theme => Colors.white70,
        GlassDebugMode.glass => const Color(0xFF64D2FF),
        GlassDebugMode.flat => const Color(0xFFFFB86B),
      };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onLongPress: folded ? null : onFold,
        onTap: folded ? onOpen : null,
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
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
                ? Center(
                    child: Icon(
                      Icons.layers_rounded,
                      size: 10,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.layers_rounded,
                        size: 12,
                        color: _accent(mode),
                      ),
                      const SizedBox(width: 6),
                      for (final value in GlassDebugMode.values)
                        _GlassModeChip(
                          label: value.label,
                          active: value == mode,
                          accent: _accent(value),
                          onTap: () => onSelect(value),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        fps == null ? '--' : '${fps}fps',
                        style: TextStyle(
                          color: _accent(mode),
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

/// One mode selector inside the panel. The active chip gets a light fill so
/// the current state is readable at a glance.
class _GlassModeChip extends StatelessWidget {
  const _GlassModeChip({
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: 0.28)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? accent : Colors.white.withValues(alpha: 0.68),
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }
}

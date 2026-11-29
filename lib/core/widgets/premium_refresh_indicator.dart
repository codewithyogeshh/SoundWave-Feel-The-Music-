import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// Pull-to-refresh with the app's own loader: a glowing gradient arc spinning
/// around the equalizer mark instead of the default grey circle.
class PremiumRefreshIndicator extends ConsumerStatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const PremiumRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  @override
  ConsumerState<PremiumRefreshIndicator> createState() =>
      _PremiumRefreshIndicatorState();
}

class _PremiumRefreshIndicatorState
    extends ConsumerState<PremiumRefreshIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  bool _visible = false;

  Future<void> _run() async {
    _show();
    _spin.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _hide();
        _spin.stop();
        _spin.value = 0;
      }
    }
  }

  void _show() {
    if (!mounted) return;
    if (!_spin.isAnimating) _spin.repeat();
    if (_visible) return;
    setState(() => _visible = true);
  }

  void _hide() {
    if (!_spin.isAnimating || _visible) {
      _spin.stop();
      _spin.value = 0;
    }
    if (!_visible || !mounted) return;
    setState(() => _visible = false);
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);

    return RefreshIndicator.noSpinner(
      onRefresh: _run,
      onStatusChange: (status) {
        switch (status) {
          case RefreshIndicatorStatus.drag:
          case RefreshIndicatorStatus.armed:
          case RefreshIndicatorStatus.snap:
            _show();
          case RefreshIndicatorStatus.canceled:
          case RefreshIndicatorStatus.done:
            _hide();
          case RefreshIndicatorStatus.refresh:
          case null:
            break;
        }
      },
      child: Stack(
        children: [
          widget.child,
          if (_visible)
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(child: _PremiumRefreshLoader(theme: theme, spin: _spin)),
              ),
            ),
        ],
      ),
    );
  }
}

class _PremiumRefreshLoader extends StatelessWidget {
  final AppThemeType theme;
  final AnimationController spin;

  const _PremiumRefreshLoader({required this.theme, required this.spin});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.secondaryBackground.withValues(alpha: 0.72),
        border: Border.all(
          color: theme.highlightColor.withValues(alpha: 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.primaryAccent.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SizedBox(
        width: 34,
        height: 34,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: spin,
              builder: (context, _) {
                return Transform.rotate(
                  angle: spin.value * 2 * math.pi,
                  child: CustomPaint(
                    size: const Size(34, 34),
                    painter: _PremiumArcPainter(
                      from: theme.primaryAccent,
                      to: theme.highlightColor,
                    ),
                  ),
                );
              },
            ),
            Icon(
              Icons.graphic_eq_rounded,
              size: 15,
              color: theme.primaryAccent,
            ),
          ],
        ),
      ),
    );
  }
}

class _PremiumArcPainter extends CustomPainter {
  final Color from;
  final Color to;

  _PremiumArcPainter({required this.from, required this.to});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [from.withValues(alpha: 0.1), from, to],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);

    canvas.drawArc(rect, -math.pi / 2, math.pi * 1.35, false, paint);
  }

  @override
  bool shouldRepaint(covariant _PremiumArcPainter oldDelegate) {
    return oldDelegate.from != from || oldDelegate.to != to;
  }
}

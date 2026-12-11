import 'package:flutter/material.dart';
import 'package:soundwave/app/theme/theme_model.dart';

/// Light glass wash for the strip that holds the mini player and the bottom
/// navigation bar.
///
/// The page keeps its own colours. This strip only adds a slow white fade, a
/// hair of the theme accent and a fine grain layer, so the space under and
/// between the panes reads as lit glass instead of a black band.
class BottomGlassWash extends StatelessWidget {
  const BottomGlassWash({
    super.key,
    required this.theme,
    required this.child,
  });

  final AppThemeType theme;
  final Widget child;

  /// How much of the theme accent is mixed into the white, so a warm theme
  /// gets a warm wash and a cool theme gets a cool one.
  static const double _accentMix = 0.16;

  /// Height of the fade above the panes. Long enough that the top edge melts
  /// into the page instead of drawing a line.
  static const double _fadeHeight = 44;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final reduceTransparency = media.highContrast;

    // When a sheet or a full screen sits on top of the page, the strip pulls
    // back so two glass layers do not stack into a grey haze.
    final route = ModalRoute.of(context);
    final covered = route != null && !route.isCurrent;

    final duration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 260);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: covered ? 1 : 0),
      duration: duration,
      curve: Curves.easeOut,
      builder: (context, dim, _) {
        if (reduceTransparency) {
          return Container(
            padding: const EdgeInsets.only(top: _fadeHeight),
            decoration: BoxDecoration(
              color: Color.lerp(
                theme.deepBackground,
                theme.secondaryBackground,
                0.45,
              ),
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
              ),
            ),
            child: child,
          );
        }

        // The wash gets stronger toward the bottom and fades out slowly at the
        // top, so the eye never finds an edge on the page.
        const stops = <double>[0.0, 0.16, 0.40, 0.68, 1.0];
        // Stronger near the bottom, so the strip behind the panes is lit glass
        // instead of a black band on a dark page.
        const alphas = <double>[0.0, 0.02, 0.06, 0.12, 0.19];
        final scale = 1 - (0.55 * dim);
        final tint = Color.lerp(Colors.white, theme.primaryAccent, _accentMix)!;

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: stops,
              colors: [
                for (final alpha in alphas) tint.withValues(alpha: alpha * scale),
              ],
            ),
          ),
          child: Stack(
            children: [
              // Grain sits behind the panes. It breaks the faint bands that a
              // low alpha gradient shows on a dark OLED screen.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _GlassGrainPainter(alpha: 0.020 * scale),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: _fadeHeight),
                child: child,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Fixed lattice of 1 pixel dots. The offsets come from arithmetic, not a
/// random source, so the pattern is stable between frames and costs nothing
/// while the page scrolls.
class _GlassGrainPainter extends CustomPainter {
  const _GlassGrainPainter({required this.alpha});

  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0) return;
    final paint = Paint()..color = Colors.white.withValues(alpha: alpha);
    const step = 6.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        final dx = ((x * 37) % 5) - 2;
        final dy = ((y * 53) % 5) - 2;
        canvas.drawRect(Rect.fromLTWH(x + dx, y + dy, 1.0, 1.0), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GlassGrainPainter oldDelegate) =>
      oldDelegate.alpha != alpha;
}

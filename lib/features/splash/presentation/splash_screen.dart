import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/theme_model.dart';

/// Animated launch screen shown for the first moment of the session.
///
/// The whole sequence is driven by one [AnimationController], so nothing is
/// left running after [onFinished] fires: the rings expand, the glass logo
/// settles in, the wordmark lifts out of a blur-like fade and the progress
/// rail fills, then the parent cross-fades the app in underneath.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.theme,
    required this.onFinished,
    this.duration = const Duration(milliseconds: 2000),
  });

  final AppThemeType theme;
  final VoidCallback onFinished;
  final Duration duration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_finished || _controller.isAnimating) return;
    // Respect the platform "reduce motion" setting: land on the app instead of
    // playing the full choreography.
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward();
    });
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Normalised progress of one leg of the timeline.
  double _leg(double begin, double end) {
    final t = ((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;

    return Scaffold(
      backgroundColor: theme.primaryBackground,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: theme.backgroundGradient),
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            Positioned.fill(child: _buildGlow(theme)),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SplashSparkPainter(
                    progress: _controller,
                    color: theme.highlightColor,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final logoIn = _leg(0.02, 0.42);
                  final wordIn = _leg(0.20, 0.56);
                  final tagIn = _leg(0.34, 0.68);
                  final barIn = _leg(0.46, 0.94);
                  final contentOut = _leg(0.90, 1.0);

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: Offset(0, -14 * contentOut),
                        child: Opacity(
                          opacity: 1 - contentOut,
                          child: Column(
                            children: [
                              _buildLogo(theme, logoIn),
                              const SizedBox(height: 30),
                              _buildWordmark(theme, wordIn),
                              const SizedBox(height: 12),
                              Opacity(
                                opacity: tagIn,
                                child: Transform.translate(
                                  offset: Offset(0, 12 * (1 - tagIn)),
                                  child: Text(
                                    'FEEL THE MUSIC',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 5.5 - 2.0 * tagIn,
                                      color: AppColors.textSecondary
                                          .withValues(alpha: 0.82),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                                            const SizedBox(height: 40),

                      _buildProgress(theme, barIn, contentOut),
                      const SizedBox(height: 34),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlow(AppThemeType theme) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final breathe = 0.5 + 0.5 * math.sin(_controller.value * math.pi);
        return Stack(
          children: [
            Positioned(
              top: -110,
              left: -80,
              child: _SplashBlob(
                size: 340,
                color: theme.primaryAccent,
                opacity: 0.20 + 0.10 * breathe,
              ),
            ),
            Positioned(
              bottom: -130,
              right: -90,
              child: _SplashBlob(
                size: 380,
                color: theme.secondaryAccent,
                opacity: 0.16 + 0.10 * breathe,
              ),
            ),
            Positioned(
              top: 120,
              right: -120,
              child: _SplashBlob(
                size: 260,
                color: theme.highlightColor,
                opacity: 0.10,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLogo(AppThemeType theme, double progress) {
    final scale = 0.55 + 0.45 * progress;
    final glow = (0.35 + 0.65 * progress).clamp(0.0, 1.0);

    return SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Expanding halo rings once the badge has landed.
          for (final ring in const [
            (delay: 0.30, end: 0.85),
            (delay: 0.48, end: 1.0),
          ])
            Builder(
              builder: (context) {
                final t = ((_controller.value - ring.delay) /
                        (ring.end - ring.delay))
                    .clamp(0.0, 1.0);
                if (t <= 0) return const SizedBox.shrink();
                final eased = Curves.easeOutCubic.transform(t);
                return Opacity(
                  opacity: (1 - eased) * 0.55,
                  child: Transform.scale(
                    scale: 1.0 + eased * 0.9,
                    child: Container(
                      width: 128,
                      height: 128,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.highlightColor.withValues(alpha: 0.55),
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          // Static hairline ring that frames the badge.
          Container(
            width: 156,
            height: 156,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: theme.highlightColor.withValues(alpha: 0.16),
              ),
            ),
          ),
          Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: progress,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(34),
                  gradient: theme.primaryGradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.primaryAccent.withValues(alpha: 0.55 * glow),
                      blurRadius: 46,
                      spreadRadius: 6,
                    ),
                    BoxShadow(
                      color: theme.highlightColor.withValues(alpha: 0.28 * glow),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 52,
                  color: theme.onPrimaryGradient,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWordmark(AppThemeType theme, double progress) {
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(0, 16 * (1 - progress)),
        child: ShaderMask(
          shaderCallback: (rect) {
            final gradient = LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Colors.white,
                Color.lerp(
                  theme.highlightColor,
                  Colors.white,
                  0.15,
                )!,
                theme.primaryAccent,
              ],
            );
            return gradient.createShader(rect);
          },
          blendMode: BlendMode.srcIn,
          child: Text(
            'SoundWave',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6 - 1.4 * progress,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgress(AppThemeType theme, double fill, double contentOut) {
    return Opacity(
      opacity: (1 - contentOut) * (0.35 + 0.65 * fill),
      child: Column(
        children: [
          SizedBox(
            width: 132,
            height: 4,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: fill.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: theme.accentGradient,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: theme.highlightColor.withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Tuning your library',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
              color: AppColors.textMuted.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

/// A soft blurred-looking radial light. Drawn with a gradient instead of a
/// blur filter so the launch frame stays cheap on low-end devices.
class _SplashBlob extends StatelessWidget {
  const _SplashBlob({
    required this.size,
    required this.color,
    required this.opacity,
  });

  final double size;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: opacity * 0.25),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );
  }
}

/// A few slow, faint stars that drift upward with the timeline, so the launch
/// screen never reads as a flat still image.
class _SplashSparkPainter extends CustomPainter {
  _SplashSparkPainter({required this.progress, required this.color})
      : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  static const List<(double dx, double dy, double size, double speed)> _sparks =
      [
    (0.12, 0.78, 1.6, 0.9),
    (0.24, 0.64, 1.1, 0.6),
    (0.38, 0.86, 1.8, 0.75),
    (0.55, 0.72, 1.2, 1.0),
    (0.68, 0.88, 1.5, 0.55),
    (0.82, 0.68, 1.0, 0.85),
    (0.9, 0.82, 1.7, 0.65),
    (0.46, 0.56, 0.9, 0.5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final paint = Paint();
    for (final (dx, dy, radius, speed) in _sparks) {
      final lift = (t * speed * 90) % size.height;
      final y = (dy * size.height - lift);
      final twinkle = (math.sin((t * 6 + dx * 10) * math.pi) + 1) / 2;
      paint.color = color.withValues(alpha: 0.10 + 0.32 * twinkle);
      canvas.drawCircle(Offset(dx * size.width, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SplashSparkPainter oldDelegate) => false;
}

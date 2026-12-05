import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/theme_model.dart';

/// Animated launch screen shown for the first moment of the session.
///
/// The whole sequence is driven by one [AnimationController], so nothing is
/// left running after [onFinished] fires. The choreography is intentionally
/// loud: a drifting starfield, a rotating neon ring, pulsing beat rings, a
/// dancing equalizer badge, a shimmering wordmark and a glowing progress rail.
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

  double _leg(double begin, double end, [Curve curve = Curves.easeOutCubic]) {
    final t = ((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0);
    return curve.transform(t);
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
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SplashFieldPainter(
                    progress: _controller,
                    color: theme.highlightColor,
                    accent: theme.primaryAccent,
                  ),
                ),
              ),
            ),
            Positioned.fill(child: _buildGlow(theme)),
            SafeArea(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final logoIn = _leg(0.00, 0.38);
                  final ringIn = _leg(0.10, 0.50);
                  final wordIn = _leg(0.22, 0.60);
                  final tagIn = _leg(0.36, 0.72);
                  final barIn = _leg(0.44, 0.96);
                  final contentOut = _leg(0.90, 1.0, Curves.easeInCubic);

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: Offset(0, -18 * contentOut),
                        child: Opacity(
                          opacity: (1 - contentOut).clamp(0.0, 1.0),
                          child: Column(
                            children: [
                              _buildLogo(theme, logoIn, ringIn),
                              const SizedBox(height: 34),
                              _buildWordmark(theme, wordIn),
                              const SizedBox(height: 12),
                              Opacity(
                                opacity: tagIn,
                                child: Transform.translate(
                                  offset: Offset(0, 14 * (1 - tagIn)),
                                  child: Text(
                                    'F E E L   T H E   M U S I C',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 3.0 + 2.5 * tagIn,
                                      color: AppColors.textSecondary
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 44),
                      _buildProgress(theme, barIn, contentOut),
                      const SizedBox(height: 36),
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
        final t = _controller.value;
        final breathe = 0.5 + 0.5 * math.sin(t * math.pi * 2);
        return Stack(
          children: [
            Positioned(
              top: -120 + 18 * math.sin(t * math.pi * 2),
              left: -90 + 14 * math.cos(t * math.pi * 2),
              child: _SplashBlob(
                size: 360,
                color: theme.primaryAccent,
                opacity: 0.26 + 0.12 * breathe,
              ),
            ),
            Positioned(
              bottom: -150 + 16 * math.cos(t * math.pi * 2),
              right: -100 + 12 * math.sin(t * math.pi * 2),
              child: _SplashBlob(
                size: 400,
                color: theme.secondaryAccent,
                opacity: 0.20 + 0.10 * breathe,
              ),
            ),
            Positioned(
              top: 100,
              right: -130,
              child: _SplashBlob(
                size: 280,
                color: theme.highlightColor,
                opacity: 0.12,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLogo(AppThemeType theme, double logoIn, double ringIn) {
    final scale = 0.4 + 0.6 * Curves.elasticOut.transform(logoIn.clamp(0.0, 1.0));
    final glow = (0.3 + 0.7 * logoIn).clamp(0.0, 1.0);

    return SizedBox(
      width: 210,
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Rotating neon ring.
          Opacity(
            opacity: ringIn,
            child: Transform.rotate(
              angle: _controller.value * math.pi * 2,
              child: Container(
                width: 196,
                height: 196,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      Colors.transparent,
                      theme.highlightColor.withValues(alpha: 0.0),
                      theme.highlightColor.withValues(alpha: 0.85),
                      theme.primaryAccent.withValues(alpha: 0.9),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.35, 0.55, 0.75, 1.0],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2.2),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.primaryBackground.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Pulsing beat rings.
          for (var i = 0; i < 3; i++)
            Builder(
              builder: (context) {
                final t = ((_controller.value - (0.22 + i * 0.10)) / 0.55)
                    .clamp(0.0, 1.0);
                if (t <= 0) return const SizedBox.shrink();
                final eased = Curves.easeOutCubic.transform(t);
                return Opacity(
                  opacity: (1 - eased) * 0.6,
                  child: Transform.scale(
                    scale: 1.0 + eased * (1.1 + i * 0.25),
                    child: Container(
                      width: 124,
                      height: 124,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.highlightColor.withValues(alpha: 0.7),
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          // Static hairline frame.
          Container(
            width: 162,
            height: 162,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: theme.highlightColor.withValues(alpha: 0.18),
              ),
            ),
          ),
          // Core badge with dancing equalizer.
          Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: logoIn.clamp(0.0, 1.0),
              child: Container(
                width: 118,
                height: 118,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(36),
                  gradient: theme.primaryGradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.primaryAccent.withValues(alpha: 0.6 * glow),
                      blurRadius: 52,
                      spreadRadius: 8,
                    ),
                    BoxShadow(
                      color: theme.highlightColor.withValues(alpha: 0.32 * glow),
                      blurRadius: 26,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Center(
                  child: _Equalizer(
                    progress: _controller.value,
                    color: theme.onPrimaryGradient,
                    glow: theme.highlightColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWordmark(AppThemeType theme, double progress) {
    final shimmer = Alignment.lerp(
      const Alignment(-1.6, 0),
      const Alignment(1.6, 0),
      progress.clamp(0.0, 1.0),
    )!;
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(0, 18 * (1 - progress)),
        child: ShaderMask(
          shaderCallback: (rect) {
            return LinearGradient(
              begin: shimmer,
              end: Alignment(shimmer.x + 1.2, 0),
              colors: [
                Colors.white.withValues(alpha: 0.7),
                Colors.white,
                theme.highlightColor,
                theme.primaryAccent,
                Colors.white.withValues(alpha: 0.7),
              ],
              stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
            ).createShader(rect);
          },
          blendMode: BlendMode.srcIn,
          child: Text(
            'SoundWave',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2 - 1.0 * progress,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgress(AppThemeType theme, double fill, double contentOut) {
    return Opacity(
      opacity: (1 - contentOut) * (0.3 + 0.7 * fill),
      child: Column(
        children: [
          SizedBox(
            width: 150,
            height: 6,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: fill.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: theme.accentGradient,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: theme.highlightColor.withValues(alpha: 0.7),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                  ),
                ),
                // Glowing head.
                Positioned(
                  left: (150 * fill.clamp(0.0, 1.0)) - 6,
                  top: -3,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: theme.highlightColor.withValues(alpha: 0.9),
                          blurRadius: 14,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'TUNING YOUR LIBRARY',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 2.4,
              color: AppColors.textMuted.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _Equalizer extends StatelessWidget {
  const _Equalizer({
    required this.progress,
    required this.color,
    required this.glow,
  });

  final double progress;
  final Color color;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 62,
      height: 46,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(7, (i) {
          final phase = progress * math.pi * 5 + i * 0.85;
          final h = 10.0 + 26.0 * (0.5 + 0.5 * math.sin(phase)).abs();
          return Container(
            width: 5,
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: color,
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: 0.55),
                  blurRadius: 8,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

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
            color.withValues(alpha: opacity * 0.3),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );
  }
}

class _SplashFieldPainter extends CustomPainter {
  _SplashFieldPainter({
    required this.progress,
    required this.color,
    required this.accent,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final Color accent;

  static const List<(double x, double y, double r, double speed, double phase)> _dots =
      [
    (0.08, 0.18, 1.4, 0.7, 0.0),
    (0.18, 0.82, 1.0, 0.5, 1.2),
    (0.28, 0.42, 1.6, 0.9, 2.4),
    (0.36, 0.68, 1.2, 0.6, 0.7),
    (0.44, 0.24, 1.8, 1.0, 3.1),
    (0.52, 0.90, 1.1, 0.55, 1.9),
    (0.60, 0.52, 1.5, 0.8, 2.7),
    (0.68, 0.30, 1.3, 0.75, 0.4),
    (0.76, 0.74, 1.7, 0.95, 1.5),
    (0.84, 0.46, 1.0, 0.65, 2.2),
    (0.92, 0.86, 1.4, 0.85, 0.9),
    (0.12, 0.56, 0.9, 0.5, 3.6),
    (0.48, 0.12, 1.2, 0.7, 2.8),
    (0.72, 0.14, 1.0, 0.6, 1.1),
    (0.88, 0.20, 1.6, 0.9, 3.3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final paint = Paint();
    for (final (dx, dy, radius, speed, phase) in _dots) {
      final lift = (t * speed * 110 + phase * 20) % size.height;
      final y = (dy * size.height - lift);
      final twinkle = (math.sin((t * 7 + dx * 12 + phase) * math.pi) + 1) / 2;
      paint.color = color.withValues(alpha: 0.12 + 0.30 * twinkle);
      canvas.drawCircle(Offset(dx * size.width, y), radius, paint);

      // occasional bright accent sparkles.
      if (twinkle > 0.82) {
        paint.color = accent.withValues(alpha: 0.55 * (twinkle - 0.82) * 5);
        canvas.drawCircle(Offset(dx * size.width, y), radius * 2.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SplashFieldPainter oldDelegate) => false;
}

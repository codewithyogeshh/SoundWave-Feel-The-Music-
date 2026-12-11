import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/core/dev/glass_debug.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';

class GlassCard extends ConsumerStatefulWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final BoxBorder? border;
  final List<BoxShadow>? shadows;
  final double? width;
  final double? height;
  final bool enablePressScale;
  final bool enableHaptics;

  /// Draws a soft white hairline along the top edge, like light catching the
  /// lip of a glass pane. Null means "decide by size": large panes such as the
  /// mini player and the bottom bar get it, small tiles stay plain.
  final bool? specularEdge;

  /// Extra frost for the hero panes (mini player, bottom bar) in Liquid Glass
  /// mode: it scales the blur, the white sheen and the rim. 1.0 keeps the
  /// shared look, so every other card stays as it is.
  final double glassBoost;

  /// Extra white body for the hero panes. The page under the panes can be
  /// black, and a nearly clear pane then reads as a black slab. 0.0 keeps the
  /// shared fill, so every other card stays as it is.
  final double frostOpacity;

  /// Use the caller's shadows in Liquid Glass mode instead of the shared soft
  /// one. The hero panes pass their own list (or an empty one) so no black
  /// shadow sits behind the glass.
  final bool respectShadows;

  const GlassCard({
    super.key,
    required this.child,
    this.borderRadius = 22.0,
    this.blur = 16.0,
    this.color,
    this.borderColor,
    this.padding,
    this.margin,
    this.onTap,
    this.gradient,
    this.border,
    this.shadows,
    this.width,
    this.height,
    this.enablePressScale = true,
    this.enableHaptics = false,
    this.specularEdge,
    this.glassBoost = 1.0,
    this.frostOpacity = 0.0,
    this.respectShadows = false,
  });

  @override
  ConsumerState<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends ConsumerState<GlassCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    // Press sinks quickly and releases with a soft spring, so tapping a card
    // feels weighted instead of snapping between two sizes.
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.962).animate(
      CurvedAnimation(
        parent: _pressController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutBack.flipped,
      ),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    if (widget.onTap != null && widget.enablePressScale) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _pressController.forward();
      }
      if (widget.enableHaptics) {
        HapticFeedback.lightImpact();
      }
    }
  }

  void _handleTapUp(TapUpDetails _) {
    if (widget.onTap != null && widget.enablePressScale) {
      _pressController.reverse();
    }
  }

  void _handleTapCancel() {
    if (widget.onTap != null && widget.enablePressScale) {
      _pressController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final liquidGlass = ref.watch(liquidGlassProvider);
    // Dev-only: the flat baseline keeps the material off *and* drops the blur,
    // so a list can be scrolled with and without the panes for frame timing.
    final debugBlurOff = ref.watch(glassDebugBlurOffProvider);
    // Accessibility: when the phone asks for less transparency, every pane
    // turns into a solid surface. Text stays readable and the blur cost goes
    // away on weak hardware.
    final reduceTransparency = MediaQuery.of(context).highContrast;
    // Large panes get the specular line unless a caller turns it off.
    final showSpecular = widget.specularEdge ?? widget.borderRadius >= 28;
    // Liquid Glass is a whole-app material, so the frost is applied here for
    // every pane instead of only for the call sites that opt in themselves.
    // Cards that switch backdrop blur off (blur: 0, dense scroll lists that
    // hold 120fps) keep that opt-out: they still get the transparent frost
    // (clear white pane, hairline border, sheen) but no BackdropFilter pass,
    // so scrolling stays cheap while the glass look is unchanged.
    final effectiveBlur = (debugBlurOff || reduceTransparency)
        ? 0.0
        : liquidGlass
            ? (widget.blur > 0
                ? ((widget.blur + 8) * widget.glassBoost)
                    .clamp(14.0, 34.0)
                    .toDouble()
                : 0.0)
            : widget.blur;
    final effectiveBorderColor = liquidGlass
        ? Colors.white.withValues(
            alpha: (0.38 * widget.glassBoost).clamp(0.0, 0.78).toDouble(),
          )
        : (widget.borderColor ?? AppColors.glassBorder);
    final baseColor = widget.color ?? AppColors.glassWhite;
    final frost = widget.frostOpacity.clamp(0.0, 0.30).toDouble();
    final effectiveColor = reduceTransparency
        ? const Color(0xE6151B26)
        : liquidGlass
            ? Color.lerp(baseColor, Colors.white, 0.35)!
                .withValues(alpha: (0.06 + frost).clamp(0.0, 0.36).toDouble())
            // The frost also works outside Liquid Glass mode: the hero panes
            // stay light even over a black page.
            : (frost > 0
                ? baseColor.withValues(
                    alpha: (baseColor.a + frost).clamp(0.0, 0.40).toDouble(),
                  )
                : baseColor);
    final effectiveGradient = reduceTransparency
        ? null
        : liquidGlass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0.0, 0.52, 1.0],
                colors: [
                  Colors.white.withValues(
                    alpha: (0.26 * widget.glassBoost).clamp(0.0, 0.5).toDouble(),
                  ),
                  Colors.white.withValues(
                    alpha: (0.03 * widget.glassBoost).clamp(0.0, 0.5).toDouble(),
                  ),
                  Colors.white.withValues(
                    alpha: (0.12 * widget.glassBoost).clamp(0.0, 0.5).toDouble(),
                  ),
                ],
              )
            : (widget.gradient ?? AppColors.glassOverlayGradient);
    // No dark slab behind the pane: only a soft, short shadow so the glass
    // reads as a thin sheet of light on the page.
    const softSharedShadow = [
      BoxShadow(
        color: Color(0x1F000000),
        blurRadius: 16,
        offset: Offset(0, 6),
      ),
    ];
    final effectiveShadows = liquidGlass
        ? (widget.respectShadows
            ? (widget.shadows ?? softSharedShadow)
            : softSharedShadow)
        : (widget.shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.20),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ]);

    final container = Container(
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: effectiveColor,
        gradient: effectiveGradient,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: widget.border ??
            Border.all(
              color: effectiveBorderColor,
              width: 1.0,
            ),
        boxShadow: effectiveShadows,
      ),
      child: widget.child,
    );

    // Light on the top lip of the pane. Kept short at both ends so it does not
    // read as a second border.
    final Widget body = showSpecular
        ? Stack(
            children: [
              container,
              // Light pool in the top-left corner. This is what makes the pane
              // read as thick glass instead of a flat translucent rectangle.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      gradient: RadialGradient(
                        center: const Alignment(-0.7, -1.0),
                        radius: 1.15,
                        colors: [
                          Colors.white.withValues(alpha: 0.15),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: widget.borderRadius,
                right: widget.borderRadius,
                child: IgnorePointer(
                  child: Container(
                    height: 1.2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.55),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : container;

    // Skip the expensive BackdropFilter pass when blur == 0 (used in dense
    // scrolling lists for 120fps). The grouped filter shares one backdrop
    // capture with the other cards of the page, so a list costs one blur pass
    // instead of one per card. With no BackdropGroup above it, it behaves like
    // a normal BackdropFilter.
    final Widget cardBody = effectiveBlur > 0
        ? ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: BackdropFilter.grouped(
              filter: ImageFilter.blur(
                sigmaX: effectiveBlur,
                sigmaY: effectiveBlur,
              ),
              child: body,
            ),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: body,
          );

    if (widget.onTap != null) {
      return Padding(
        padding: widget.margin ?? EdgeInsets.zero,
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: _handleTapDown,
          onTapUp: _handleTapUp,
          onTapCancel: _handleTapCancel,
          behavior: HitTestBehavior.opaque,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: cardBody,
          ),
        ),
      );
    }

    if (widget.margin != null) {
      return Padding(
        padding: widget.margin!,
        child: cardBody,
      );
    }

    return cardBody;
  }
}

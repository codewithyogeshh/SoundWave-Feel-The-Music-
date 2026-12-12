import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/dev/glass_debug.dart';
import 'package:soundwave/core/widgets/premium_sheet.dart';

/// Frosted body for a bottom sheet.
///
/// The decoration alone lets the page show through, which makes the sheet text
/// hard to read. This widget adds a real backdrop blur over the same
/// decoration, inside its own backdrop group, so a sheet costs one blur pass
/// and never merges with the cards of the page behind it.
class GlassSheetSurface extends ConsumerWidget {
  const GlassSheetSurface({
    super.key,
    required this.theme,
    required this.child,
    this.radius = 30,
    this.padding,
    this.margin,
    this.constraints,
    this.clipRadius,
  });

  final AppThemeType theme;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BoxConstraints? constraints;

  /// Clip used for the blur. Defaults to rounded top corners only. Use a full
  /// [BorderRadius] for a sheet that floats away from the screen edges.
  final BorderRadius? clipRadius;

  /// Strong enough to hide the page, soft enough to keep the sheet glassy.
  static const double _blur = 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debugBlurOff = ref.watch(glassDebugBlurOffProvider);
    final reduceTransparency = MediaQuery.of(context).highContrast;
    // The frost is the same material in every theme, so the sheet is blurred
    // in all of them. Only the dev baseline and the accessibility switch turn
    // the blur off.
    final blurOn = !debugBlurOff && !reduceTransparency;

    final body = Container(
      margin: margin,
      constraints: constraints,
      padding: padding,
      decoration: premiumSheetDecoration(theme, radius: radius),
      child: child,
    );

    if (!blurOn) return body;

    return BackdropGroup(
      child: ClipRRect(
        borderRadius:
            clipRadius ?? BorderRadius.vertical(top: Radius.circular(radius)),
        child: BackdropFilter.grouped(
          filter: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
          child: body,
        ),
      ),
    );
  }
}

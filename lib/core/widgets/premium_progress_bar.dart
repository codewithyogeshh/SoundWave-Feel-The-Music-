import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class PremiumProgressBar extends ConsumerWidget {
  final double? value;
  final double minHeight;
  final Color? backgroundColor;

  const PremiumProgressBar({
    super.key,
    this.value,
    this.minHeight = 4,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final track = backgroundColor ?? Colors.white.withValues(alpha: 0.1);
    return SizedBox(
      height: minHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(minHeight))),
          ShaderMask(
            shaderCallback: (rect) => theme.primaryGradient.createShader(rect),
            blendMode: BlendMode.srcIn,
            child: LinearProgressIndicator(
              value: value,
              minHeight: minHeight,
              backgroundColor: Colors.transparent,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class PremiumLoadingIndicator extends ConsumerWidget {
  final double size;
  final double strokeWidth;
  final double? value;

  const PremiumLoadingIndicator({
    super.key,
    this.size = 24,
    this.strokeWidth = 3,
    this.value,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    return SizedBox(
      width: size,
      height: size,
      child: ShaderMask(
        shaderCallback: (rect) => theme.primaryGradient.createShader(rect),
        blendMode: BlendMode.srcIn,
        child: CircularProgressIndicator(
          value: value,
          strokeWidth: strokeWidth,
          color: Colors.white,
        ),
      ),
    );
  }
}

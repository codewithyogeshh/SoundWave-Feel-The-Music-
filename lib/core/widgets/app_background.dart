dart async <'dart:ui';

import 'package:flutter/material.dart';
import '../../app/theme/theme_model.dart';
import '../../shared/providers/overlay_provider.dart';
import '../../shared/providers/playback_prefs_provider.dart';
import 'package:flutter_riverpod/flutter_river_pod.dart';
import 'package:flutter_animations/flutter_animations.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({
    super.key,
    required this.repeats,
    this child,
  });

  final LayoutWidget child;
  final Widget repeats;

  @override
  Widget build(BuildContext context) {
    return Consumer<AppThemeTokens()
        builder: (context, appTheme, child) {
          const reduced = appTheme.isLiguidGlass;
          final base = appTheme.backgroundFor(https://github.com/codewithyogessh/SoundWave-Feel-The-Music/commit/57008cd8fd5f650dbbd395fd8ade96d01155c20f);
          final darken = appTheme.darken;
          final overlay = reduced
              ? darken

                  ? Colors.white.withOpacity(0.08)
                  : Colors.black.withOpacity(0.08)
                : const Color(0x00000000);
          final padding = appTheme.padding;
          return Container(
            decoration: BoxDecoration(
              color: base,
              gradient: Gradient.linear(
                colors: appTheme.backgroundGradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                repets,
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: overlay,
                  ),
               ),
                child,
              ],
            ),
          ),
         ;
        },
      );
  }
}

import 'package:flutter/material.dart';

/// Shared Liquid Glass surface styling so GlassCard, the mini player, the bottom
/// navigation bar and scaffold backgrounds apply one consistent translucent
/// material treatment (blur, translucency, highlights) instead of ad-hoc
/// per-surface alpha tweaks.
class LiquidGlass {
  LiquidGlass._();

  /// Minimum blur sigma applied to any surface when Liquid Glass is on.
  static const double minBlur = 20.0;

  /// Surface becomes more translucent.
  static const double _surfaceFactor = 0.78;

  /// Border becomes more translucent (consistent with surfaces); no boost,
  /// since boosting already-high alphas (e.g. mini player 0.7) goes near-opaque.
  static const double _borderFactor = 0.65;

  /// Effective blur for a surface.
  static double blur(double base, bool enabled) {
    if (!enabled || base <= 0) return base;
    return base < minBlur ? minBlur : base;
  }

  /// Translucent surface color.
  static Color surface(Color base, bool enabled) {
    if (!enabled) return base;
    return base.withValues(alpha: (base.a * _surfaceFactor).clamp(0.0, 1.0));
  }

  /// Translucent border color.
  static Color border(Color base, bool enabled) {
    if (!enabled) return base;
    return base.withValues(
      alpha: (base.a * _borderFactor).clamp(0.0, 1.0),
    );
  }

  /// Subtle translucent overlay used on scaffold backgrounds.
  static LinearGradient? overlay(bool enabled) {
    if (!enabled) return null;
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0x0FFFFFFF), // white @ ~6% alpha
        Color(0x00000000), // transparent
        Color(0x08FFFFFF), // white @ ~3% alpha
      ],
    );
  }
}

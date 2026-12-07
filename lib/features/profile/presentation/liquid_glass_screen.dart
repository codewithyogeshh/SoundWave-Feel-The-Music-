import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/widgets/app_background.dart';
import 'package:soundwave/core/widgets/glass_card.dart';
import 'package:soundwave/core/widgets/premium_snackbar.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// A dedicated Liquid Glass screen: a live preview of the translucent material
/// surfaces plus the single switch that turns the effect on or off across the
/// whole app (persisted by [liquidGlassProvider]).
class LiquidGlassScreen extends ConsumerWidget {
  const LiquidGlassScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final enabled = ref.watch(liquidGlassProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, theme),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPreview(context, theme, enabled),
                      const SizedBox(height: 22),
                      _buildToggleCard(context, ref, theme, enabled),
                      const SizedBox(height: 24),
                      Text(
                        'What changes',
                        style: AppTextStyles.sectionTitle.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildFeature(
                        theme,
                        Icons.blur_on_rounded,
                        'Deeper blur',
                        'Glass surfaces frost whatever sits behind them for a soft, layered depth.',
                      ),
                      _buildFeature(
                        theme,
                        Icons.opacity_rounded,
                        'Translucent fills',
                        'Surface fills and borders lighten so the background glows through.',
                      ),
                      _buildFeature(
                        theme,
                        Icons.auto_awesome_rounded,
                        'Light highlights',
                        'A subtle diagonal sheen sweeps across every screen.',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppThemeType theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 16),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                Navigator.of(context).maybePop();
              }
            },
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            tooltip: 'Back',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShaderMask(
                  shaderCallback: (rect) =>
                      theme.primaryGradient.createShader(rect),
                  blendMode: BlendMode.srcIn,
                  child: Text(
                    'Liquid Glass',
                    style: AppTextStyles.screenTitle.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'iOS-style translucent surfaces',
                  style: AppTextStyles.subtitle.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.highlightColor.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(
    BuildContext context,
    AppThemeType theme,
    bool enabled,
  ) {
    // A colourful backdrop so the blur and translucency are actually visible.
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        height: 210,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.primaryAccent,
              theme.secondaryAccent,
              theme.highlightColor,
            ],
          ),
        ),
        child: Stack(
          children: [
            // Decorative blobs behind the glass card.
            Positioned(
              top: -24,
              left: -20,
              child: _blob(theme.highlightColor, 120),
            ),
            Positioned(
              bottom: -40,
              right: -10,
              child: _blob(Colors.white, 140),
            ),
            Center(
              child: GlassCard(
                borderRadius: 22,
                blur: 18,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      enabled
                          ? Icons.blur_on_rounded
                          : Icons.blur_off_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      enabled ? 'Liquid Glass on' : 'Standard surfaces',
                      style: AppTextStyles.songTitle.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Live preview',
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.35),
      ),
    );
  }

  Widget _buildToggleCard(
    BuildContext context,
    WidgetRef ref,
    AppThemeType theme,
    bool enabled,
  ) {
    return GlassCard(
      borderRadius: 22,
      blur: 12,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: theme.primaryGradient,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.blur_on_rounded,
              color: theme.onPrimaryGradient,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enable Liquid Glass',
                  style: AppTextStyles.songTitle.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  enabled
                      ? 'Translucent material surfaces are active'
                      : 'Using standard surfaces',
                  style: AppTextStyles.subtitle.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          Switch(
            value: enabled,
            activeThumbColor: theme.highlightColor,
            activeTrackColor: theme.primaryAccent.withValues(alpha: 0.6),
            onChanged: (val) {
              ref.read(liquidGlassProvider.notifier).setEnabled(val);
              ScaffoldMessenger.of(context).showSnackBar(
                PremiumSnackBar(
                  content: Text(
                    val
                        ? 'Liquid Glass on — translucent surfaces enabled'
                        : 'Liquid Glass off — standard surfaces restored',
                  ),
                  duration: const Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFeature(
    AppThemeType theme,
    IconData icon,
    String title,
    String body,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: theme.primaryAccent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.highlightColor.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(icon, size: 19, color: theme.highlightColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.songTitle.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: AppTextStyles.subtitle.copyWith(
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/widgets/glass_card.dart';
import 'package:soundwave/core/widgets/premium_snackbar.dart';
import 'package:soundwave/features/library/services/library_storage_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageServiceProvider);
    final currentTheme = ref.watch(themeProvider);
    final liquidGlass = ref.watch(liquidGlassProvider);
    final profile = storage.getUserProfile();
    final username = profile['username'] as String? ?? 'My Music';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Profile & Settings',
                style: AppTextStyles.screenTitle.copyWith(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                username,
                style: AppTextStyles.cardTitle.copyWith(fontSize: 18),
              ),
              const SizedBox(height: 24),
              Text(
                'App Theme & Appearance',
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              GlassCard(
                borderRadius: 20,
                blur: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                color: AppColors.glassWhiteMedium,
                child: Row(
                  children: [
                    const Icon(Icons.blur_on_rounded, color: Colors.white),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Liquid Glass',
                            style: AppTextStyles.songTitle.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            liquidGlass
                                ? 'iOS-style translucent material surfaces enabled'
                                : 'Standard surfaces',
                            style: AppTextStyles.subtitle.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: liquidGlass,
                      activeThumbColor: currentTheme.highlightColor,
                      activeTrackColor:
                          currentTheme.primaryAccent.withValues(alpha: 0.6),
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

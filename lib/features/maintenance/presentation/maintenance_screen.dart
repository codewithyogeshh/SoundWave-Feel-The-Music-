import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/core/widgets/gradient_button.dart';
import 'package:soundwave/core/widgets/premium_snackbar.dart';
import 'package:soundwave/shared/providers/maintenance_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// Full-screen notice shown while the remote maintenance switch is on.
///
/// The app itself stays untouched behind this layer: saved queues, downloads,
/// playlists and player state are never cleared.
class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key, required this.state});

  final MaintenanceState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final config = state.config;
    final endsAt = config.endsAt;
    final endsLabel = endsAt != null && state.active
        ? DateFormat('d MMM, h:mm a').format(endsAt)
        : null;

    return Material(
      color: theme.primaryBackground,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: theme.backgroundGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        gradient: theme.primaryGradient,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: theme.primaryAccent.withValues(alpha: 0.45),
                            blurRadius: 36,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        size: 46,
                        color: theme.onPrimaryGradient,
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(
                      'M A I N T E N A N C E',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3.2,
                        color: theme.highlightColor.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      config.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.screenTitle.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      config.message,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 13.5,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (endsLabel != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.primaryAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: theme.primaryAccent.withValues(alpha: 0.32),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 15,
                              color: theme.highlightColor,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'Back around $endsLabel',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (config.allowOfflinePlayback) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.offline_pin_rounded,
                              size: 20,
                              color: theme.primaryAccent,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Downloaded and local songs still play. '
                                'Online search and streaming are paused.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    if (state.checking)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.highlightColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Checking again…',
                            style: AppTextStyles.subtitle.copyWith(
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      )
                    else
                      GradientButton.pill(
                        width: double.infinity,
                        height: 48,
                        gradient: theme.primaryGradient,
                        icon: Icons.refresh_rounded,
                        text: 'Try again',
                        onPressed: () => ref
                            .read(maintenanceProvider.notifier)
                            .refresh(showProgress: true),
                      ),
                    if (config.allowOfflinePlayback) ...[
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              PremiumSnackBar(
                                content: const Text(
                                  'Offline mode on — online features are paused',
                                ),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          ref
                              .read(maintenanceProvider.notifier)
                              .acknowledgeOffline();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: theme.highlightColor,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                        ),
                        child: const Text(
                          'Continue with offline music',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    Text(
                      'Your playlists, downloads and settings are safe.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

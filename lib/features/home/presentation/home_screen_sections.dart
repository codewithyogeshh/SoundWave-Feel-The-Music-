part of 'home_screen.dart';

extension _HomeScreenSections on _HomeScreenState {
  Widget _buildOfflineRetryCard(AppThemeType activeTheme) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: GlassCard(
        borderRadius: 20,
        blur: 0,
        color: activeTheme.secondaryBackground.withValues(alpha: 0.6),
        borderColor: activeTheme.primaryAccent.withValues(alpha: 0.25),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: activeTheme.primaryAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.wifi_off_rounded,
                color: activeTheme.primaryAccent,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Online catalog unavailable',
                    style: AppTextStyles.songTitle.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Connect to internet and retry, or play your downloaded & local music offline.',
                    style: AppTextStyles.subtitle.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            GradientButton.pill(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              gradient: activeTheme.primaryGradient,
              glowColor: activeTheme.primaryAccent,
              onPressed: _refreshFeeds,
              text: 'Retry',
              icon: Icons.refresh_rounded,
            ),
          ],
        ),
      ),
    );
  }

  /// Time-aware eyebrow line above the wordmark — a small premium touch that
  /// makes the home screen feel alive without adding another menu item.
  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'LATE NIGHT SESSIONS';
    if (hour < 12) return 'GOOD MORNING';
    if (hour < 17) return 'GOOD AFTERNOON';
    if (hour < 21) return 'GOOD EVENING';
    return 'NIGHT OWL MODE';
  }

  Widget _buildTopHeader(
    BuildContext context,
    AppThemeType activeTheme, {
    required int downloadedCount,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Left: Brand Logo & Tagline
        Expanded(
          child: Row(
          children: [
            // Brand mark: rounded gradient tile with a soft outer glow.
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: activeTheme.primaryGradient,
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: activeTheme.primaryAccent.withValues(alpha: 0.42),
                    blurRadius: 18,
                    spreadRadius: 1,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.graphic_eq_rounded,
                color: activeTheme.onPrimaryGradient,
                size: 24,
              ),
            ),
            const SizedBox(width: 13),
            Flexible(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting(),
                  style: AppTextStyles.badgeText.copyWith(
                    color: activeTheme.highlightColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 2),
                ShaderMask(
                  shaderCallback: (rect) =>
                      activeTheme.primaryGradient.createShader(rect),
                  blendMode: BlendMode.srcIn,
                  child: Text(
                    'SoundWave',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: Colors.white,
                    ),
                  ),
                ),
                Text(
                  'Feel the music, live the moment.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.timeLabel.copyWith(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              ),
            ),
          ],
          ),
        ),

        // Right: Live Search Shortcut, Offline Library Badge, and Profile Avatar
        Row(
          children: [
            Semantics(
              button: true,
              label: 'Search music',
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  (widget.onNavigateToSearch ?? widget.onNavigateToExplore)?.call();
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.glassWhiteMedium,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: AppColors.glassBorderSubtle),
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Offline downloads',
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onNavigateToLibrary?.call();
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.glassWhiteMedium,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppColors.glassBorderSubtle),
                      ),
                      child: Icon(
                        Icons.offline_pin_rounded,
                        color: downloadedCount > 0
                            ? activeTheme.primaryAccent
                            : Colors.white,
                        size: 20,
                      ),
                    ),
                    if (downloadedCount > 0)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: activeTheme.highlightColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$downloadedCount',
                            style: const TextStyle(
                              color: Color(0xFF090D16),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Profile and settings',
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onNavigateToProfile?.call();
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: activeTheme.primaryGradient,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: activeTheme.highlightColor.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

}

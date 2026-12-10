part of 'home_screen.dart';

extension _HomeScreenHero on _HomeScreenState {
  /// Compact glass dock of shortcuts under the brand header: library, offline
  /// downloads, explore and profile, each with a live count where it matters.
  Widget _buildQuickDock(AppThemeType activeTheme, LibraryState libState) {
    final actions = [
      QuickAction(
        label: 'Library',
        detail: '${libState.allSongs.length} songs',
        icon: Icons.library_books_rounded,
        onTap: widget.onNavigateToLibrary,
      ),
      QuickAction(
        label: 'Offline',
        detail: '${libState.downloadedSongs.length} saved',
        icon: Icons.download_for_offline_rounded,
        onTap: widget.onNavigateToLibrary,
      ),
      QuickAction(
        label: 'Explore',
        detail: 'Fresh picks',
        icon: Icons.travel_explore_rounded,
        onTap: widget.onNavigateToExplore,
      ),
      QuickAction(
        label: 'Profile',
        detail: 'Settings',
        icon: Icons.person_outline_rounded,
        onTap: widget.onNavigateToProfile,
      ),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 2, 20, 10),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            activeTheme.primaryAccent.withValues(alpha: 0.22),
            AppColors.glassWhite.withValues(alpha: 0.045),
          ],
        ),
        border: Border.all(
          color: activeTheme.highlightColor.withValues(alpha: 0.26),
        ),
        boxShadow: [
          BoxShadow(
            color: activeTheme.primaryAccent.withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 42,
                color: AppColors.glassBorderSubtle,
              ),
            Expanded(child: _buildQuickActionTile(activeTheme, actions[i])),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickActionTile(AppThemeType activeTheme, QuickAction action) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: action.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              action.onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    activeTheme.primaryAccent.withValues(alpha: 0.9),
                    activeTheme.secondaryAccent.withValues(alpha: 0.62),
                  ],
                ),
                borderRadius: BorderRadius.circular(11),
                boxShadow: [
                  BoxShadow(
                    color: activeTheme.primaryAccent.withValues(alpha: 0.38),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(action.icon, size: 17, color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              action.detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroBanner(
    BuildContext context,
    SongModel heroSong,
    List<SongModel> playlist,
    AppThemeType activeTheme, {
    required String badgeText,
    required bool isOfflineFallback,
  }) {
    final libState = ref.watch(libraryProvider);
    final downloadedMatch =
        libState.downloadedSongs.where((s) => s.id == heroSong.id).firstOrNull;
    final effectiveArtwork = (downloadedMatch?.artworkPath?.isNotEmpty ?? false)
        ? downloadedMatch!.artworkPath
        : heroSong.artworkPath;

    return Reveal(
      index: 1,
      child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      height: 252,
      child: GlassCard(
        borderRadius: 32,
        blur: 0,
        padding: EdgeInsets.zero,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            activeTheme.primaryAccent.withValues(alpha: 0.5),
            activeTheme.secondaryBackground.withValues(alpha: 0.98),
            activeTheme.primaryBackground.withValues(alpha: 0.94),
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
        borderColor: activeTheme.highlightColor.withValues(alpha: 0.68),
        shadows: [
          BoxShadow(
            color: activeTheme.primaryAccent.withValues(alpha: 0.55),
            blurRadius: 34,
            spreadRadius: 3,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        child: Stack(
          children: [
            // Ambient theme glow bleeding out from behind the artwork.
            Positioned(
              right: -30,
              top: -40,
              width: 230,
              height: 230,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        activeTheme.primaryAccent.withValues(alpha: 0.72),
                        activeTheme.highlightColor.withValues(alpha: 0.28),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            // Right-aligned Artwork with Gradient Mask
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 208,
              child: ShaderMask(
                shaderCallback: (rect) {
                  return const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.transparent,
                      Colors.black87,
                      Colors.black,
                    ],
                    stops: [0.0, 0.42, 1.0],
                  ).createShader(rect);
                },
                blendMode: BlendMode.dstIn,
                child: AlbumArtwork(
                  size: 216,
                  borderRadius: 0,
                  artworkUrl: effectiveArtwork,
                  albumId: downloadedMatch?.albumId ?? heroSong.albumId,
                  songId: downloadedMatch?.rawId ?? heroSong.rawId,
                  songTitle: heroSong.title,
                  songArtist: heroSong.artist,
                ),
              ),
            ),

            // Left Content Overlay
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: MediaQuery.of(context).size.width * 0.56,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: activeTheme.accentGradient,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: activeTheme.highlightColor.withValues(alpha: 0.6),
                                blurRadius: 18,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isOfflineFallback
                                    ? Icons.offline_pin_rounded
                                    : Icons.bolt_rounded,
                                color: activeTheme.onAccentGradient,
                                size: 15,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                badgeText,
                                style: TextStyle(
                                  color: activeTheme.onAccentGradient,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          heroSong.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardTitle.copyWith(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.9,
                            height: 1.08,
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.45),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          '${heroSong.artist} • ${heroSong.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.subtitle.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Action Buttons: Play Now & Download
                  Row(
                    children: [
                      GradientButton.pill(
                        onPressed: () {
                          ref.read(playerProvider.notifier).playTrack(heroSong, queue: playlist);
                          ref.read(libraryProvider.notifier).recordPlayed(heroSong);
                        },
                        text: isOfflineFallback ? 'Play Offline' : 'Play Now',
                        icon: Icons.play_arrow_rounded,
                      ),
                      if (!isOfflineFallback) ...[
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            showDownloadOptionsSheet(context, heroSong);
                          },
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: AppColors.glassWhiteMedium,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: activeTheme.primaryAccent.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Icon(
                              downloadedMatch != null
                                  ? Icons.check_circle_rounded
                                  : Icons.arrow_circle_down_rounded,
                                                              color: downloadedMatch != null
                                    ? Colors.greenAccent
                                    : activeTheme.primaryAccent,
                                size: 25,
                            ),
                          ),
                        ),
                      ],
                    ],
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

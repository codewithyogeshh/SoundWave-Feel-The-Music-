import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/core/widgets/album_artwork.dart';
import 'package:soundwave/core/widgets/animated_equalizer.dart';
import 'package:soundwave/core/widgets/glass_card.dart';
import 'package:soundwave/core/widgets/gradient_button.dart';
import 'package:soundwave/features/player/presentation/now_playing_screen.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerState = ref.watch(playerProvider);
    final activeTheme = ref.watch(themeProvider);
    final song = playerState.currentSong;

    if (song == null) {
      return const SizedBox.shrink();
    }

    final durationMs = playerState.duration.inMilliseconds;
    final positionMs = playerState.position.inMilliseconds;
    final progress = (durationMs > 0)
        ? (positionMs / durationMs).clamp(0.0, 1.0)
        : 0.0;

    final isFav = ref.watch(libraryProvider).isFavorite(song.id);

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -220) {
          HapticFeedback.mediumImpact();
          ref.read(playerProvider.notifier).skipToNext();
        } else if (velocity > 220) {
          HapticFeedback.mediumImpact();
          ref.read(playerProvider.notifier).skipToPrevious();
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: GlassCard(
          borderRadius: 32,
          // Premium liquid glass in every theme: a clear frost with a white
          // rim and only a faint accent hint. No dark fill, so nothing reads
          // as a black block behind the song.
          blur: 26,
          glassBoost: 1.45,
          // A little white body under the sheen, so the pane stays light even
          // when the page behind it is black.
          frostOpacity: 0.15,
          // Keep the accent glow only. No black shadow behind the glass.
          respectShadows: true,
          color: Colors.white.withValues(alpha: 0.10),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.34),
              Colors.white.withValues(alpha: 0.10),
              Colors.white.withValues(alpha: 0.20),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
          borderColor: Colors.white.withValues(alpha: 0.60),
          // No black backdrop behind the pane. Only the accent light spills
          // out, so the card is just glass on top of the page.
          shadows: [
            BoxShadow(
              color: activeTheme.primaryAccent.withValues(alpha: 0.10),
              blurRadius: 30,
              spreadRadius: -10,
            ),
          ],
          padding: const EdgeInsets.only(left: 14, right: 12, top: 13, bottom: 12),
          onTap: () {
            Navigator.of(context).push(
              PageRouteBuilder(
                pageBuilder: (context, animation, secondaryAnimation) =>
                    const NowPlayingScreen(),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) {
                  if (MediaQuery.disableAnimationsOf(context)) {
                    return FadeTransition(opacity: animation, child: child);
                  }
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  );
                  return SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).animate(curved),
                    child: FadeTransition(
                      opacity: curved,
                      child: child,
                    ),
                  );
                },
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  // Round cover in a thin white glass rim, like the launcher
                  // widget, so the artwork sits inside a clear edge instead of a
                  // coloured ring.
                  Hero(
                    tag: 'album_art_${song.id}',
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 1.0),
                            Colors.white.withValues(alpha: 0.45),
                            activeTheme.highlightColor.withValues(alpha: 0.70),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: activeTheme.primaryAccent.withValues(alpha: 0.42),
                            blurRadius: 22,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                        child: AlbumArtwork(
                          size: 64,
                          borderRadius: 32,
                          artworkUrl: song.artworkPath,
                          albumId: song.albumId,
                          songId: song.rawId,
                          songTitle: song.title,
                          songArtist: song.artist,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 15),
                  // Song Title & Artist
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.songTitle.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.35,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.artistName.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                            ),
                            if (playerState.isPlaying) ...[
                              const SizedBox(width: 8),
                              AnimatedEqualizer(
                                isPlaying: true,
                                size: 12,
                                color: activeTheme.primaryAccent,
                                barCount: 3,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Favorite Heart button with reactive state & tactile feedback
                  IconButton(
                    tooltip: isFav ? 'Remove from favorites' : 'Add to favorites',
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween<double>(begin: 0.78, end: 1.0).animate(
                          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                        ),
                        child: child,
                      ),
                      child: Icon(
                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        key: ValueKey<bool>(isFav),
                        color: isFav
                            ? activeTheme.highlightColor
                            : Colors.white.withValues(alpha: 0.72),
                        size: 24,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      ref.read(libraryProvider.notifier).toggleFavorite(song);
                    },
                  ),
                  // Play / Pause Circle with morph animation
                  GradientButton.circle(
                    size: 54,
                    gradient: activeTheme.accentGradient,
                    glowColor: activeTheme.primaryAccent,
                    // White rim on the filled circle, so the play button reads as
                    // a glass lens with an accent light inside it.
                    borderColor: Colors.white.withValues(alpha: 0.45),
                    onPressed: () {
                      ref.read(playerProvider.notifier).togglePlayPause();
                    },
                    // Play ⇄ pause: the new glyph turns in with a small
                    // overshoot, the old one turns out — so a tap reads as one
                    // movement instead of two icons swapping.
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        final curved = CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        );
                        return FadeTransition(
                          opacity: animation,
                          child: RotationTransition(
                            turns: Tween<double>(begin: -0.14, end: 0.0)
                                .animate(curved),
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.6, end: 1.0)
                                  .animate(curved),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: Icon(
                        playerState.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey<bool>(playerState.isPlaying),
                        color: activeTheme.onAccentGradient,
                        size: 30,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Glass track with a rounded fill, matching the widget's
              // coloured progress.
              SizedBox(
                height: 5,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.95),
                                  activeTheme.highlightColor,
                                  activeTheme.primaryAccent,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: activeTheme.highlightColor.withValues(alpha: 0.6),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                        ),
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
}

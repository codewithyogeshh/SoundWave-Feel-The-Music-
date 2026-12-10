import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/widgets/album_artwork.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';

/// One shortcut tile inside the home quick-access dock.
class QuickAction {
  final String label;
  final String detail;
  final IconData icon;
  final VoidCallback? onTap;

  const QuickAction({
    required this.label,
    required this.detail,
    required this.icon,
    this.onTap,
  });
}

/// Horizontal shelf of artwork-first song cards used for the offline and
/// recently played rails on the home screen.
class HomeSongShelf extends ConsumerWidget {
  final List<SongModel> songs;
  final AppThemeType activeTheme;

  const HomeSongShelf({
    super.key,
    required this.songs,
    required this.activeTheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerState = ref.watch(playerProvider);
    final libState = ref.watch(libraryProvider);
    final shelfSongs = songs.take(12).toList();

    return SizedBox(
      height: 178,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: shelfSongs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final song = shelfSongs[index];
          final downloaded =
              libState.downloadedSongs.where((s) => s.id == song.id).firstOrNull;
          final artwork = (downloaded?.artworkPath?.isNotEmpty ?? false)
              ? downloaded!.artworkPath
              : song.artworkPath;
          final isCurrent = playerState.currentSong?.id == song.id;

          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              if (isCurrent) {
                ref.read(playerProvider.notifier).togglePlayPause();
              } else {
                ref
                    .read(playerProvider.notifier)
                    .playTrack(song, queue: shelfSongs);
                ref.read(libraryProvider.notifier).recordPlayed(song);
              }
            },
            child: SizedBox(
              width: 124,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      AlbumArtwork(
                        size: 124,
                        borderRadius: 20,
                        artworkUrl: artwork,
                        albumId: downloaded?.albumId ?? song.albumId,
                        songId: downloaded?.rawId ?? song.rawId,
                        songTitle: song.title,
                        songArtist: song.artist,
                        hasGlow: isCurrent,
                        glowColor: activeTheme.primaryAccent,
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            gradient: activeTheme.accentGradient,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Icon(
                            isCurrent && playerState.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 18,
                            color: activeTheme.onAccentGradient,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.songTitle.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.artistName.copyWith(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

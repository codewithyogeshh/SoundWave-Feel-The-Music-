import 'dart:ui' show FontFeature;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:soundwave/core/widgets/premium_loading_indicator.dart';
import 'package:soundwave/core/widgets/premium_pill_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/utils/duration_formatter.dart';
import 'package:soundwave/core/widgets/album_artwork.dart';
import 'package:soundwave/core/widgets/animated_equalizer.dart';
import 'package:soundwave/core/widgets/artwork_backdrop.dart';
import 'package:soundwave/core/widgets/app_background.dart';
import 'package:soundwave/core/widgets/glass_card.dart';
import 'package:soundwave/core/widgets/premium_dialog.dart';
import 'package:soundwave/core/widgets/premium_sheet.dart';
import 'package:soundwave/core/widgets/premium_snackbar.dart';
import 'package:soundwave/core/widgets/reveal.dart';
import 'package:soundwave/features/online/widgets/download_options_sheet.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/presentation/widgets/lyrics_viewer.dart';
import 'package:soundwave/features/player/presentation/widgets/voice_control_sheet.dart';
import 'package:soundwave/features/player/services/equalizer_service.dart';
import 'package:soundwave/features/player/services/queue_variety.dart';
import 'package:soundwave/features/player/services/sleep_timer_service.dart';
import 'package:soundwave/shared/providers/download_provider.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/online_music_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  double? _dragValue;
  bool _isUpNextExpanded = false;
  bool _showLyrics = false;

  @override
  void initState() {
    super.initState();
    // Queues restored from an older build, or built from a list that was full
    // of copies of one song, are cleaned up as soon as the player opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(playerProvider.notifier).refreshQueueVariety();
    });
  }

  /// Staggered entrance helper: each section eases in slightly after the one
  /// above it, which is what gives the screen its premium, layered feel.
  Widget _stagger(int index, Widget child) => Reveal(index: index, child: child);

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final activeTheme = ref.watch(themeProvider);
    final libState = ref.watch(libraryProvider);
    final sleepTimer = ref.watch(sleepTimerProvider);
    final batterySaver = ref.watch(batterySaverProvider);
    final song = playerState.currentSong;

    if (song == null) {
      return Scaffold(
        body: AppBackground(
          child: Center(
            child: Text(
              'No music playing',
              style: AppTextStyles.screenTitle,
            ),
          ),
        ),
      );
    }

    final isFav = libState.isFavorite(song.id);
    final duration = playerState.duration;
    final position = playerState.position;
    final maxMs = duration.inMilliseconds.toDouble();
    final posMs = (_dragValue != null)
        ? _dragValue!
        : position.inMilliseconds.toDouble().clamp(0.0, maxMs > 0 ? maxMs : 1.0);

    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    // A hero-sized cover: almost as wide as the phone, still capped by height
    // so the transport deck stays reachable on short screens.
    final artMaxByHeight = (screenHeight * 0.40).clamp(210.0, 340.0);
    final artSize = (screenWidth * 0.78).clamp(210.0, artMaxByHeight);

    return Scaffold(
      body: AppBackground(
        // Cover-art light: the player picks up the colours of the song.
        behind: ArtworkBackdrop(
          artworkPath: song.artworkPath,
          songId: song.rawId,
          albumId: song.albumId,
          enabled: !batterySaver,
        ),
        child: SafeArea(
          bottom: true,
          top: true,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                const SizedBox(height: 6),
                // Top Bar with live Sleep Timer pill & quick actions
                _stagger(0, _buildTopBar(context, song, activeTheme, sleepTimer, playerState.playbackSpeed)),
                const SizedBox(height: 8),
                _stagger(
                  1,
                  _buildMetaStrip(
                    activeTheme,
                    song,
                    playerState,
                    isDownloaded: libState.isDownloaded(song.id),
                  ),
                ),
                const SizedBox(height: 10),

                // Center Album Art or Interactive Karaoke Lyrics
                SizedBox(
                  width: screenWidth,
                  height: artSize + 12,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _showLyrics
                          ? LyricsViewer(
                              key: const ValueKey('lyrics_mode'),
                              height: artSize + 12,
                              onClose: () => setState(() => _showLyrics = false),
                            )
                          : GestureDetector(
                              key: const ValueKey('artwork_mode'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _showLyrics = true);
                              },
                              child: Hero(
                                tag: 'album_art_${song.id}',
                                // Gradient ring + lifted glow, the same language
                                // as the round cover on the mini player.
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(36),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        activeTheme.highlightColor.withValues(alpha: 0.95),
                                        activeTheme.primaryAccent.withValues(alpha: 0.9),
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: activeTheme.primaryAccent.withValues(alpha: 0.5),
                                        blurRadius: 36,
                                        spreadRadius: 2,
                                        offset: const Offset(0, 14),
                                      ),
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.35),
                                        blurRadius: 18,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: AlbumArtwork(
                                    size: artSize,
                                    borderRadius: 33,
                                    artworkUrl: song.artworkPath,
                                    albumId: song.albumId,
                                    songId: song.rawId,
                                    songTitle: song.title,
                                    songArtist: song.artist,
                                    overlay: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        // Glass sheen so the cover catches the light.
                                        IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [
                                                  Colors.white.withValues(alpha: 0.18),
                                                  Colors.transparent,
                                                  Colors.black.withValues(alpha: 0.24),
                                                ],
                                                stops: const [0.0, 0.42, 1.0],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: 12,
                                          right: 12,
                                          child: _buildHeartOverlayButton(isFav, song, activeTheme),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Artwork / Lyrics Switcher Pill
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _showLyrics = !_showLyrics);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _showLyrics
                          ? activeTheme.primaryAccent.withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _showLyrics
                            ? activeTheme.primaryAccent.withValues(alpha: 0.7)
                            : Colors.white.withValues(alpha: 0.15),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _showLyrics ? Icons.music_note_rounded : Icons.mic_external_on_rounded,
                          size: 15,
                          color: _showLyrics ? activeTheme.primaryAccent : Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _showLyrics ? '🎵 Show Album Artwork' : '🎤 Synced Karaoke Lyrics',
                          style: TextStyle(
                            color: _showLyrics ? activeTheme.primaryAccent : Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Song info + seek + transport deck sit on one lifted, tinted
                // card so the screen carries the mini player's colour wash.
                _stagger(
                  2,
                  GlassCard(
                    borderRadius: 28,
                    blur: 20,
                    color: activeTheme.secondaryBackground.withValues(alpha: 0.62),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        activeTheme.primaryAccent.withValues(alpha: 0.44),
                        activeTheme.highlightColor.withValues(alpha: 0.22),
                        activeTheme.primaryAccent.withValues(alpha: 0.2),
                      ],
                      stops: const [0.0, 0.6, 1.0],
                    ),
                    borderColor: activeTheme.highlightColor.withValues(alpha: 0.55),
                    shadows: [
                      BoxShadow(
                        color: activeTheme.primaryAccent.withValues(alpha: 0.36),
                        blurRadius: 32,
                        spreadRadius: 1,
                        offset: const Offset(0, 14),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.24),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                    child: Column(
                      children: [
                        // Song Title, Artist & HD/Offline Badge
                        _buildSongInfo(
                          song,
                          activeTheme,
                          isDownloaded: libState.isDownloaded(song.id),
                        ),

                        const SizedBox(height: 10),

                        // Seek Slider & Duration Labels
                        _buildProgressBar(posMs, maxMs, position, duration, activeTheme),

                        const SizedBox(height: 6),

                        // Main Player Controls (Shuffle, Prev, Play/Pause, Next, Repeat)
                        _buildPlayerControls(playerState, activeTheme),

                        const SizedBox(height: 10),

                        // Quick jump back 10s / forward 30s
                        _buildSeekRow(playerState, activeTheme),

                        const SizedBox(height: 4),

                        // Volume slider with a mute toggle on the left
                        _buildVolumeRow(playerState, activeTheme),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Action Bar (Share, Favorite, Download, Playlist, Queue)
                _buildActionsRow(context, song, isFav, activeTheme),

                const SizedBox(height: 16),

                // Similar & Recommended Tracks
                _stagger(7, _buildRecommendedSection(context, song, activeTheme)),

                const SizedBox(height: 16),

                // "Up Next" Section
                _stagger(8, _buildUpNextSection(context, playerState, activeTheme)),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Slim three-up strip under the header: where the audio comes from, the
  /// stream quality in use and how many tracks are waiting in the queue.
  Widget _buildMetaStrip(
    AppThemeType activeTheme,
    SongModel song,
    PlayerState playerState, {
    required bool isDownloaded,
  }) {
    final highQuality = ref.watch(highQualityStreamProvider);
    final offline = song.isLocal || isDownloaded;

    final items = [
      _PlayerMeta(
        icon: offline ? Icons.offline_pin_rounded : Icons.cloud_done_rounded,
        label: 'Source',
        value: offline ? 'Offline' : 'Streaming',
      ),
      _PlayerMeta(
        icon: Icons.graphic_eq_rounded,
        label: 'Quality',
        value: highQuality ? '320 kbps' : '160 kbps',
      ),
      _PlayerMeta(
        icon: Icons.queue_music_rounded,
        label: 'Up Next',
        value: '${playerState.queue.length} tracks',
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            activeTheme.primaryAccent.withValues(alpha: 0.20),
            AppColors.glassWhite.withValues(alpha: 0.04),
          ],
        ),
        border: Border.all(
          color: activeTheme.highlightColor.withValues(alpha: 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: activeTheme.primaryAccent.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 26,
                color: AppColors.glassBorderSubtle,
              ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    items[i].icon,
                    size: 14,
                    color: activeTheme.highlightColor,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          items[i].value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    SongModel song,
    AppThemeType activeTheme,
    SleepTimerState sleepTimer,
    double playbackSpeed,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Tooltip(
          message: 'Minimize player',
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkResponse(
              radius: 24,
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.07),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShaderMask(
              shaderCallback: (rect) => activeTheme.primaryGradient
                  .createShader(rect),
              blendMode: BlendMode.srcIn,
              child: Text(
                'Now Playing',
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sleepTimer.isActive) ...[
                  GestureDetector(
                    onTap: () => _showSleepTimerSheet(context, activeTheme),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: activeTheme.primaryAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: activeTheme.primaryAccent.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.timer_rounded, size: 11, color: activeTheme.primaryAccent),
                          const SizedBox(width: 4),
                          Text(
                            sleepTimer.mode == SleepTimerMode.endOfTrack
                                ? 'End of song'
                                : DurationFormatter.format(sleepTimer.remaining),
                            style: TextStyle(
                              color: activeTheme.primaryAccent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                // Speed indicator chip
                GestureDetector(
                  onTap: () => _showPlaybackSpeedSheet(context, activeTheme),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${playbackSpeed.toStringAsFixed(playbackSpeed % 1 == 0 ? 0 : 2)}x',
                      style: TextStyle(
                        color: (playbackSpeed - 1.0).abs() > 0.01
                            ? activeTheme.secondaryAccent
                            : AppColors.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _buildCrossfadeChip(context, activeTheme),
              ],
              ),
            ),
          ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'Voice control',
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkResponse(
                  radius: 22,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    VoiceControlSheet.show(context);
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.07),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: const Icon(
                      Icons.keyboard_voice_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: _showLyrics ? 'Show Artwork' : 'Karaoke Lyrics',
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkResponse(
                  radius: 22,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _showLyrics = !_showLyrics);
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _showLyrics
                          ? activeTheme.primaryAccent.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.07),
                      border: Border.all(
                        color: _showLyrics
                            ? activeTheme.primaryAccent.withValues(alpha: 0.55)
                            : Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Icon(
                      _showLyrics
                          ? Icons.music_note_rounded
                          : Icons.mic_external_on_rounded,
                      color: _showLyrics ? activeTheme.primaryAccent : Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: 'More options',
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkResponse(
                  radius: 22,
                  onTap: () =>
                      _showMoreOptionsSheet(context, song, activeTheme),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.07),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      ),
    );
  }

  /// Quick crossfade pill in the player header. Tap turns it on or off;
  /// long press opens the length picker.
  Widget _buildCrossfadeChip(BuildContext context, AppThemeType activeTheme) {
    final enabled = ref.watch(crossfadeProvider);
    final length = ref.watch(crossfadeLengthProvider);
    return Tooltip(
      message: 'Crossfade: tap to turn on or off, long press for length',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(crossfadeProvider.notifier).setEnabled(!enabled);
        },
        onLongPress: () {
          HapticFeedback.selectionClick();
          _showCrossfadeSheet(context, activeTheme);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: enabled
                ? activeTheme.primaryAccent.withValues(alpha: 0.2)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: enabled
                ? Border.all(
                    color: activeTheme.primaryAccent.withValues(alpha: 0.45),
                    width: 0.8,
                  )
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.compare_arrows_rounded,
                size: 11,
                color: enabled
                    ? activeTheme.primaryAccent
                    : AppColors.textMuted,
              ),
              const SizedBox(width: 3),
              Text(
                enabled ? '${length.inSeconds}s' : 'Off',
                style: TextStyle(
                  color: enabled
                      ? activeTheme.primaryAccent
                      : AppColors.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeartOverlayButton(
    bool isFav,
    SongModel song,
    AppThemeType activeTheme,
  ) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        ref.read(libraryProvider.notifier).toggleFavorite(song);
      },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
            width: 1,
          ),
        ),
        child: AnimatedSwitcher(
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
            color: isFav ? activeTheme.highlightColor : Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildSongInfo(
    SongModel song,
    AppThemeType activeTheme, {
    required bool isDownloaded,
  }) {
    final badgeColor = isDownloaded ? Colors.greenAccent : activeTheme.primaryAccent;
    final badgeLabel = isDownloaded ? 'OFFLINE' : 'HD';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.songTitleLarge.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  height: 1.12,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.artistNameLarge.copyWith(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ],
          ),
        ),
        if (song.isHd || isDownloaded) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: badgeColor.withValues(alpha: 0.8),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: badgeColor.withValues(alpha: 0.2),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Text(
              badgeLabel,
              style: AppTextStyles.badgeText.copyWith(
                color: badgeColor,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProgressBar(
    double posMs,
    double maxMs,
    Duration position,
    Duration duration,
    AppThemeType activeTheme,
  ) {
    final safeMax = maxMs > 0 ? maxMs : 1.0;
    final value = posMs.clamp(0.0, safeMax);

    return Column(
      children: [
        // Gradient-filled seek bar, tinted from primary to highlight so the
        // progress reads as brightly as the mini player's.
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            colors: [
              activeTheme.primaryAccent,
              activeTheme.highlightColor,
            ],
          ).createShader(rect),
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.26),
              thumbColor: Colors.white,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
              overlayColor: activeTheme.primaryAccent.withValues(alpha: 0.16),
            ),
            child: Slider(
              min: 0.0,
              max: safeMax,
              value: value,
              onChanged: (val) {
                setState(() {
                  _dragValue = val;
                });
              },
              onChangeEnd: (val) {
                HapticFeedback.selectionClick();
                ref
                    .read(playerProvider.notifier)
                    .seek(Duration(milliseconds: val.toInt()));
                setState(() {
                  _dragValue = null;
                });
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _timeChip(DurationFormatter.format(position), dim: true),
              _timeChip(DurationFormatter.format(duration)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _timeChip(String label, {bool dim = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: AppTextStyles.timeLabel.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: dim ? AppColors.textMuted : Colors.white.withValues(alpha: 0.96),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _buildPlayerControls(PlayerState playerState, AppThemeType activeTheme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Shuffle
        IconButton(
          tooltip: 'Toggle shuffle',
          icon: Icon(
            Icons.shuffle_rounded,
            size: 27,
            color: playerState.isShuffle
                ? activeTheme.highlightColor
                : Colors.white.withValues(alpha: 0.72),
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            ref.read(playerProvider.notifier).toggleShuffle();
          },
        ),
        // Previous
        _roundControl(
          tooltip: 'Previous track',
          icon: Icons.skip_previous_rounded,
          onPressed: () {
            HapticFeedback.lightImpact();
            ref.read(playerProvider.notifier).skipToPrevious();
          },
        ),
        // Main Glow Play / Pause with a breathing halo while music plays.
        Container(
          width: 108,
          height: 108,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: playerState.isPlaying
                  ? activeTheme.highlightColor.withValues(alpha: 0.65)
                  : activeTheme.highlightColor.withValues(alpha: 0.28),
              width: 2,
            ),
          ),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 460),
              curve: Curves.easeOutCubic,
              width: playerState.isPlaying ? 96 : 90,
              height: playerState.isPlaying ? 96 : 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: activeTheme.accentGradient,
                boxShadow: [
                  BoxShadow(
                    color: activeTheme.highlightColor.withValues(
                      alpha: playerState.isPlaying ? 0.68 : 0.4,
                    ),
                    blurRadius: playerState.isPlaying ? 42 : 28,
                    spreadRadius: playerState.isPlaying ? 6 : 2,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () =>
                      ref.read(playerProvider.notifier).togglePlayPause(),
                  child: Center(
                    // Same turn-in / turn-out morph as the mini player, one
                    // step bigger so the main control feels weightier.
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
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
                            turns: Tween<double>(begin: -0.16, end: 0.0)
                                .animate(curved),
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.55, end: 1.0)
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
                        size: 44,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Next
        _roundControl(
          tooltip: 'Next track',
          icon: Icons.skip_next_rounded,
          onPressed: () {
            HapticFeedback.lightImpact();
            ref.read(playerProvider.notifier).skipToNext();
          },
        ),
        // Repeat
        IconButton(
          tooltip: 'Cycle repeat mode',
          icon: Icon(
            playerState.repeatMode == AudioServiceRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 27,
            color: playerState.repeatMode != AudioServiceRepeatMode.none
                ? activeTheme.highlightColor
                : Colors.white.withValues(alpha: 0.72),
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            ref.read(playerProvider.notifier).cycleRepeatMode();
          },
        ),
      ],
    );
  }

  /// Frosted circular transport button used for previous / next.
  Widget _roundControl({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    double size = 54,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkResponse(
          radius: size * 0.62,
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.1),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.24),
              ),
            ),
            child: Icon(icon, size: 34, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildVolumeRow(PlayerState playerState, AppThemeType activeTheme) {
    final notifier = ref.read(playerProvider.notifier);
    final volume = playerState.volume.clamp(0.0, 1.0);
    final isMuted = volume <= 0.01;

    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 2),
      child: Row(
        children: [
          Tooltip(
            message: isMuted ? 'Unmute' : 'Mute',
            child: InkResponse(
              radius: 20,
              onTap: () {
                HapticFeedback.selectionClick();
                notifier.toggleMute();
              },
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  isMuted
                      ? Icons.volume_off_rounded
                      : volume < 0.5
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded,
                  size: 22,
                  color: isMuted ? AppColors.textMuted : Colors.white,
                ),
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: activeTheme.highlightColor,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
                thumbColor: Colors.white,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                overlayColor: activeTheme.primaryAccent.withValues(alpha: 0.16),
              ),
              child: Slider(
                min: 0.0,
                max: 1.0,
                value: volume,
                onChanged: (value) => notifier.setVolume(value, persist: false),
                onChangeEnd: (value) {
                  HapticFeedback.selectionClick();
                  notifier.setVolume(value);
                },
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '${(volume * 100).round()}%',
              textAlign: TextAlign.right,
              style: AppTextStyles.timeLabel.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeekRow(PlayerState playerState, AppThemeType activeTheme) {
    final position = playerState.position;
    final duration = playerState.duration;
    final canSeek = duration > Duration.zero;

    Widget jumpButton({
      required String label,
      required Duration delta,
      required String tooltip,
    }) {
      final maxMs = duration.inMilliseconds;
      final target = Duration(
        milliseconds: (position + delta).inMilliseconds.clamp(0, maxMs),
      );
      final enabled =
          canSeek &&
          (delta.isNegative ? position > Duration.zero : position < duration);

      return Tooltip(
        message: tooltip,
        child: PremiumPillButton(
          label: label,
          accent: activeTheme.primaryAccent,
          fontSize: 13.5,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          onPressed: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  ref.read(playerProvider.notifier).seek(target);
                }
              : null,
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        jumpButton(
          label: '−10s',
          delta: const Duration(seconds: -10),
          tooltip: 'Back 10 seconds',
        ),
        const SizedBox(width: 14),
        jumpButton(
          label: '+30s',
          delta: const Duration(seconds: 30),
          tooltip: 'Forward 30 seconds',
        ),
      ],
    );
  }

  Widget _buildActionsRow(
    BuildContext context,
    SongModel song,
    bool isFav,
    AppThemeType activeTheme,
  ) {
    final isDownloaded = ref.watch(libraryProvider).isDownloaded(song.id);
    final downloadState = ref.watch(downloadProvider);
    final isDownloading = downloadState.isDownloading(song.id);
    final downloadProgress = downloadState.getProgress(song.id);

    final actions = <Widget>[
      _actionButton(
        label: 'Share',
        color: activeTheme.secondaryAccent,
        icon: Icons.ios_share_rounded,
        onTap: () {
          HapticFeedback.lightImpact();
          ScaffoldMessenger.of(context).showSnackBar(
            PremiumSnackBar(
              content: Text('Sharing "${song.title}" by ${song.artist}'),
            ),
          );
        },
      ),
      _actionButton(
        label: isFav ? 'Liked' : 'Like',
        color: activeTheme.highlightColor,
        highlighted: isFav,
        icon: isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        onTap: () {
          HapticFeedback.lightImpact();
          ref.read(libraryProvider.notifier).toggleFavorite(song);
        },
      ),
      _actionButton(
        label: isDownloaded ? 'Saved' : 'Download',
        color: isDownloaded ? Colors.greenAccent : activeTheme.primaryAccent,
        highlighted: isDownloaded,
        icon: isDownloaded
            ? Icons.check_circle_rounded
            : Icons.arrow_circle_down_rounded,
        spinner: isDownloading
            ? PremiumLoadingIndicator(
                size: 20,
                strokeWidth: 2,
                value: downloadProgress > 0 ? downloadProgress : null,
              )
            : null,
        onTap: () {
          HapticFeedback.lightImpact();
          showDownloadOptionsSheet(context, song);
        },
      ),
      // Android-only: the platform audio effects don't exist on web/iOS.
      if (equalizerSupported)
        _actionButton(
          label: 'Equalizer',
          color: activeTheme.primaryAccent,
          icon: Icons.equalizer_rounded,
          onTap: () {
            HapticFeedback.lightImpact();
            context.push('/equalizer');
          },
        ),
      _actionButton(
        label: 'Playlist',
        color: activeTheme.secondaryAccent,
        icon: Icons.playlist_add_rounded,
        onTap: () => _showAddToPlaylistDialog(context, song, activeTheme),
      ),
      _actionButton(
        label: 'Queue',
        color: activeTheme.highlightColor,
        icon: Icons.queue_music_rounded,
        onTap: () => _showQueueSheet(context, activeTheme),
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            activeTheme.primaryAccent.withValues(alpha: 0.16),
            AppColors.glassWhite.withValues(alpha: 0.04),
          ],
        ),
        border: Border.all(
          color: activeTheme.highlightColor.withValues(alpha: 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: activeTheme.primaryAccent.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 34,
                color: AppColors.glassBorderSubtle,
              ),
            Expanded(child: actions[i]),
          ],
        ],
      ),
    );
  }

  /// One quick action inside the player's glass action deck.
  Widget _actionButton({
    required String label,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
    bool highlighted = false,
    Widget? spinner,
  }) {
    final onColor = AppThemeType.readableOn([color]);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    color.withValues(alpha: highlighted ? 1.0 : 0.92),
                    color.withValues(alpha: highlighted ? 0.72 : 0.55),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: highlighted ? 0.5 : 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: spinner ??
                    Icon(icon, size: 19, color: onColor),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: highlighted
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.66),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendedSection(
    BuildContext context,
    SongModel currentSong,
    AppThemeType activeTheme,
  ) {
    final recommendedAsync = ref.watch(recommendedSongsProvider(currentSong));
    final libState = ref.watch(libraryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: activeTheme.primaryAccent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Similar & Recommended',
                    style: AppTextStyles.cardTitle.copyWith(fontSize: 14),
                  ),
                ],
              ),
              Text(
                'Based on Artist',
                style: AppTextStyles.timeLabel.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 140,
          child: recommendedAsync.when(
            loading: () => const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: PremiumLoadingIndicator(size: 20, strokeWidth: 2),
              ),
            ),
            error: (_, _) => _buildLocalFallbackList(currentSong, libState, activeTheme),
            data: (songs) {
              final displaySongs = songs.isNotEmpty
                  ? songs
                  : libState.allSongs.where((s) => s.id != currentSong.id).take(6).toList();

              if (displaySongs.isEmpty) {
                return const SizedBox.shrink();
              }

              return ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: displaySongs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final recSong = displaySongs[index];
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(playerProvider.notifier).playTrack(
                        recSong,
                        queue: [recSong, ...ref.read(playerProvider).queue],
                      );
                    },
                    child: Container(
                      width: 110,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: AlbumArtwork(
                                  size: 94,
                                  artworkUrl: recSong.artworkPath,
                                  albumId: recSong.albumId,
                                  songId: recSong.rawId,
                                  songTitle: recSong.title,
                                  songArtist: recSong.artist,
                                ),
                              ),
                              Positioned(
                                bottom: 4,
                                right: 4,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    gradient: activeTheme.primaryGradient,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.5),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            recSong.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.songTitle.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            recSong.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.subtitle.copyWith(
                              fontSize: 9.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLocalFallbackList(
    SongModel currentSong,
    LibraryState libState,
    AppThemeType activeTheme,
  ) {
    final localSongs = libState.allSongs.where((s) => s.id != currentSong.id).take(6).toList();
    if (localSongs.isEmpty) return const SizedBox.shrink();

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      itemCount: localSongs.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final recSong = localSongs[index];
        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(playerProvider.notifier).playTrack(
              recSong,
              queue: [recSong, ...ref.read(playerProvider).queue],
            );
          },
          child: Container(
            width: 110,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AlbumArtwork(
                    size: 94,
                    artworkUrl: recSong.artworkPath,
                    albumId: recSong.albumId,
                    songId: recSong.rawId,
                    songTitle: recSong.title,
                    songArtist: recSong.artist,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  recSong.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.songTitle.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  recSong.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.subtitle.copyWith(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildUpNextSection(
    BuildContext context,
    PlayerState playerState,
    AppThemeType activeTheme,
  ) {
    final queue = playerState.queue;
    final currentIndex = playerState.currentIndex;
    var upcomingSongs = <SongModel>[];

    if (queue.isNotEmpty) {
      for (int i = currentIndex + 1; i < queue.length; i++) {
        upcomingSongs.add(queue[i]);
      }
      if (playerState.repeatMode == AudioServiceRepeatMode.all) {
        for (int i = 0; i <= currentIndex && i < queue.length; i++) {
          if (!upcomingSongs.contains(queue[i])) {
            upcomingSongs.add(queue[i]);
          }
        }
      }
    }

    // Never list ten versions of the same song as "up next".
    upcomingSongs = QueueVariety.trimRepeats(
      upcomingSongs,
      currentId: playerState.currentSong?.id,
    );
    final upcomingTime = upcomingSongs.fold<Duration>(
      Duration.zero,
      (total, song) => total + song.duration,
    );

    if (upcomingSongs.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 8, bottom: 20),
        child: GlassCard(
          borderRadius: 16,
          blur: 0,
          color: AppColors.glassWhiteMedium,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: activeTheme.primaryAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.playlist_play_rounded,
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
                      'End of Queue',
                      style: AppTextStyles.songTitle.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Search or explore songs to add more to Up Next',
                      style: AppTextStyles.artistName.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final visibleCount =
        _isUpNextExpanded ? upcomingSongs.length : upcomingSongs.length.clamp(0, 6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header with count badge and Full Queue sheet trigger
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  Icons.queue_music_rounded,
                  color: activeTheme.primaryAccent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Up Next',
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: activeTheme.primaryAccent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: activeTheme.primaryAccent.withValues(alpha: 0.4),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${upcomingSongs.length} upcoming',
                    style: TextStyle(
                      color: activeTheme.primaryAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            GestureDetector(
              onTap: () => _showQueueSheet(context, activeTheme),
              child: Row(
                children: [
                  Text(
                    'Full Queue',
                    style: AppTextStyles.actionLink.copyWith(
                      color: activeTheme.secondaryAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 11,
                    color: activeTheme.secondaryAccent,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Horizontal Quick Scroll Cards
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: upcomingSongs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final s = upcomingSongs[index];
              final isOnline = s.id.startsWith('online_') || !s.isLocal;
              return Container(
                width: 236,
                margin: const EdgeInsets.symmetric(vertical: 2),
                child: GlassCard(
                  borderRadius: 16,
                  blur: 0,
                  color: AppColors.glassWhiteMedium,
                  padding: const EdgeInsets.all(10),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(playerProvider.notifier).playTrack(s, queue: queue);
                  },
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          AlbumArtwork(
                            size: 52,
                            borderRadius: 12,
                            artworkUrl: s.artworkPath,
                            albumId: s.albumId,
                            songId: s.rawId,
                            songTitle: s.title,
                            songArtist: s.artist,
                          ),
                          Positioned(
                            top: 3,
                            left: 3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '#${index + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.songTitle.copyWith(fontSize: 13),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.artistName.copyWith(fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Text(
                                  DurationFormatter.format(s.duration),
                                  style: AppTextStyles.timeLabel.copyWith(fontSize: 10),
                                ),
                                if (isOnline) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: activeTheme.primaryAccent.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '320K',
                                      style: TextStyle(
                                        color: activeTheme.primaryAccent,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: activeTheme.primaryAccent.withValues(alpha: 0.16),
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: activeTheme.primaryAccent,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 14),

        // Vertical List Header with View All / Show Less
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              upcomingSongs.isEmpty
                  ? 'Upcoming List'
                  : 'Upcoming List • ${DurationFormatter.formatLong(upcomingTime)} left',
              style: AppTextStyles.artistName.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            if (upcomingSongs.length > 6)
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isUpNextExpanded = !_isUpNextExpanded;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Text(
                    _isUpNextExpanded ? 'Show Less' : 'Show All (${upcomingSongs.length})',
                    style: TextStyle(
                      color: activeTheme.primaryAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 8),

        // Vertical Queue Items
        ...List.generate(visibleCount, (index) {
          final s = upcomingSongs[index];
          final isOnline = s.id.startsWith('online_') || !s.isLocal;
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            child: GlassCard(
              borderRadius: 14,
              blur: 0,
              color: AppColors.glassWhiteMedium,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(playerProvider.notifier).playTrack(s, queue: queue);
              },
              child: Row(
                children: [
                  Container(
                    width: 24,
                    alignment: Alignment.center,
                    child: Text(
                      '${index + 1}',
                      style: AppTextStyles.artistName.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AlbumArtwork(
                    size: 38,
                    borderRadius: 9,
                    artworkUrl: s.artworkPath,
                    albumId: s.albumId,
                    songId: s.rawId,
                    songTitle: s.title,
                    songArtist: s.artist,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.songTitle.copyWith(fontSize: 13),
                              ),
                            ),
                            if (isOnline) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: activeTheme.primaryAccent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '320K',
                                  style: TextStyle(
                                    color: activeTheme.primaryAccent,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.artistName.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DurationFormatter.format(s.duration),
                    style: AppTextStyles.timeLabel.copyWith(fontSize: 11),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.play_circle_outline_rounded,
                    color: activeTheme.primaryAccent,
                    size: 20,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  void _showQueueSheet(BuildContext context, AppThemeType activeTheme) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final queue = ref.watch(playerProvider).queue;
            final currentSong = ref.watch(playerProvider).currentSong;

            Duration totalDuration = Duration.zero;
            for (final s in queue) {
              totalDuration += s.duration;
            }

            return Container(
              decoration: premiumSheetDecoration(activeTheme),
              clipBehavior: Clip.antiAlias,
              child: DraggableScrollableSheet(
                initialChildSize: 0.65,
                minChildSize: 0.45,
                maxChildSize: 0.92,
                expand: false,
                builder: (_, controller) {
                  return Column(
                    children: [
                      PremiumSheetHandle(theme: activeTheme),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
                        child: PremiumSheetHeader(
                          theme: activeTheme,
                          icon: Icons.queue_music_rounded,
                          title: 'Playback Queue',
                          subtitle:
                              '${queue.length} Tracks • ${DurationFormatter.formatLong(totalDuration)}',
                          trailing: queue.length > 1
                              ? PremiumSheetPill(
                                  label: 'Clear',
                                  icon: Icons.clear_all_rounded,
                                  color: AppColors.textMuted,
                                  onTap: () {
                                    HapticFeedback.mediumImpact();
                                    ref
                                        .read(playerProvider.notifier)
                                        .clearUpcomingQueue();
                                  },
                                )
                              : null,
                        ),
                      ),
                      Expanded(
                        child: queue.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.queue_music_rounded,
                                      size: 40,
                                      color: activeTheme.primaryAccent
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Queue is empty',
                                      style: AppTextStyles.subtitle.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Theme(
                                data: Theme.of(context).copyWith(
                                  canvasColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                ),
                                child: ReorderableListView.builder(
                                  scrollController: controller,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.only(
                                    left: 14,
                                    right: 14,
                                    bottom: 16,
                                  ),
                                  itemCount: queue.length,
                                  onReorderItem: (oldIndex, newIndex) {
                                    HapticFeedback.selectionClick();
                                    ref
                                        .read(playerProvider.notifier)
                                        .reorderQueue(
                                          oldIndex,
                                          newIndex,
                                          isAdjusted: true,
                                        );
                                  },
                                  itemBuilder: (context, index) {
                                    final item = queue[index];
                                    final isCurrent = currentSong?.id == item.id;

                                    return Dismissible(
                                      key: ValueKey(
                                        'queue_item_${item.id}_$index',
                                      ),
                                      direction: queue.length > 1
                                          ? DismissDirection.endToStart
                                          : DismissDirection.none,
                                      background: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                          alignment: Alignment.centerRight,
                                          padding: const EdgeInsets.only(
                                            right: 20,
                                          ),
                                          color: Colors.redAccent.withValues(
                                            alpha: 0.8,
                                          ),
                                          child: const Icon(
                                            Icons.delete_sweep_rounded,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      onDismissed: (_) {
                                        HapticFeedback.mediumImpact();
                                        ref
                                            .read(playerProvider.notifier)
                                            .removeFromQueue(index);
                                      },
                                      child: Container(
                                        key: ValueKey(
                                          'list_tile_${item.id}_$index',
                                        ),
                                        margin:
                                            const EdgeInsets.only(bottom: 8),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: isCurrent
                                                ? [
                                                    activeTheme.primaryAccent
                                                        .withValues(
                                                          alpha: 0.26,
                                                        ),
                                                    AppColors.glassWhite
                                                        .withValues(
                                                          alpha: 0.05,
                                                        ),
                                                  ]
                                                : [
                                                    AppColors.glassWhite
                                                        .withValues(
                                                          alpha: 0.06,
                                                        ),
                                                    AppColors.glassWhite
                                                        .withValues(
                                                          alpha: 0.02,
                                                        ),
                                                  ],
                                          ),
                                          border: Border.all(
                                            color: isCurrent
                                                ? activeTheme.highlightColor
                                                    .withValues(alpha: 0.40)
                                                : AppColors.glassBorderSubtle,
                                          ),
                                          boxShadow: isCurrent
                                              ? [
                                                  BoxShadow(
                                                    color: activeTheme
                                                        .primaryAccent
                                                        .withValues(
                                                          alpha: 0.22,
                                                        ),
                                                    blurRadius: 16,
                                                    offset: const Offset(0, 6),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: ListTile(
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                          leading: AlbumArtwork(
                                            size: 44,
                                            borderRadius: 10,
                                            artworkUrl: item.artworkPath,
                                            albumId: item.albumId,
                                            songId: item.rawId,
                                            songTitle: item.title,
                                            songArtist: item.artist,
                                          ),
                                          title: Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.songTitle
                                                .copyWith(
                                              color: isCurrent
                                                  ? activeTheme.primaryAccent
                                                  : Colors.white,
                                              fontWeight: isCurrent
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                          subtitle: Text(
                                            item.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.artistName,
                                          ),
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (isCurrent) ...[
                                                AnimatedEqualizer(
                                                  isPlaying: true,
                                                  size: 16,
                                                  color: activeTheme
                                                      .primaryAccent,
                                                ),
                                                const SizedBox(width: 10),
                                              ],
                                              ReorderableDragStartListener(
                                                index: index,
                                                child: const Icon(
                                                  Icons.drag_handle_rounded,
                                                  color: AppColors.textMuted,
                                                  size: 22,
                                                ),
                                              ),
                                            ],
                                          ),
                                          onTap: () {
                                            ref
                                                .read(playerProvider.notifier)
                                                .playTrack(item, queue: queue);
                                            Navigator.pop(ctx);
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  void _showAddToPlaylistDialog(
    BuildContext context,
    SongModel song,
    AppThemeType activeTheme,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        final playlists = ref.watch(libraryProvider).playlists;
        return Container(
          decoration: premiumSheetDecoration(activeTheme),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PremiumSheetHandle(theme: activeTheme),
                  PremiumSheetHeader(
                    theme: activeTheme,
                    icon: Icons.playlist_add_rounded,
                    title: 'Add to Playlist',
                    subtitle: '${song.title} • ${song.artist}',
                  ),
                  const SizedBox(height: 16),
                  if (playlists.isEmpty)
                    GlassCard(
                      borderRadius: 18,
                      blur: 14,
                      color: AppColors.glassWhiteMedium,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.queue_music_rounded,
                            size: 34,
                            color: activeTheme.primaryAccent.withValues(
                              alpha: 0.8,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No playlists created yet',
                            style: AppTextStyles.songTitle.copyWith(
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Create a playlist in your Library, then add songs like this one to it.',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.subtitle.copyWith(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const BouncingScrollPhysics(),
                        itemCount: playlists.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final pl = playlists[index];
                          return Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  activeTheme.primaryAccent.withValues(
                                    alpha: 0.16,
                                  ),
                                  AppColors.glassWhite.withValues(alpha: 0.04),
                                ],
                              ),
                              border: Border.all(
                                color: AppColors.glassBorderSubtle,
                              ),
                            ),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              leading: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  gradient: activeTheme.primaryGradient,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: activeTheme.primaryAccent
                                          .withValues(alpha: 0.3),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.playlist_play_rounded,
                                  color: activeTheme.onPrimaryGradient,
                                  size: 21,
                                ),
                              ),
                              title: Text(
                                pl.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.songTitle.copyWith(
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${pl.songCount} songs',
                                style: AppTextStyles.artistName.copyWith(
                                  fontSize: 11.5,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.textMuted,
                                size: 20,
                              ),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(libraryProvider.notifier)
                                    .addSongToPlaylist(pl.id, song);
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  PremiumSnackBar(
                                    content: Text('Added to ${pl.name}'),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showMoreOptionsSheet(
    BuildContext context,
    SongModel song,
    AppThemeType activeTheme,
  ) {
    final storage = ref.read(storageServiceProvider);
    final profile = storage.getUserProfile();
    final eqPreset = (profile['equalizerPreset'] as String?) ??
        (profile['eqPreset'] as String?) ??
        'Vibrant Bass Boost';
    final sleepTimer = ref.read(sleepTimerProvider);
    final currentSpeed = ref.read(playerProvider).playbackSpeed;
    final speedLabel =
        '${currentSpeed.toStringAsFixed(currentSpeed % 1 == 0 ? 0 : 2)}x speed';
    final crossfadeEnabled = ref.read(crossfadeProvider);
    final crossfadeLength = ref.read(crossfadeLengthProvider);
    final crossfadeLabel = crossfadeEnabled
        ? 'On — ${crossfadeLength.inSeconds} s blend'
        : 'Off — selected ${crossfadeLength.inSeconds} s';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          decoration: premiumSheetDecoration(activeTheme, radius: 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PremiumSheetHandle(theme: activeTheme),
              PremiumSheetHeader(
                theme: activeTheme,
                icon: Icons.tune_rounded,
                title: 'Track Options',
                subtitle: song.title,
              ),
              premiumSheetDivider(activeTheme),
              // Android-only: the platform audio effects don't exist on web/iOS.
              if (equalizerSupported)
                PremiumSheetRow(
                  theme: activeTheme,
                  icon: Icons.graphic_eq_rounded,
                  title: 'Audio Equalizer Studio',
                  subtitle: 'Profile: $eqPreset • 5-band EQ, curve & boost',
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/equalizer');
                  },
                ),
              PremiumSheetRow(
                theme: activeTheme,
                icon: Icons.speed_rounded,
                accent: activeTheme.secondaryAccent,
                title: 'Playback Speed',
                subtitle: speedLabel,
                onTap: () {
                  Navigator.pop(ctx);
                  _showPlaybackSpeedSheet(context, activeTheme);
                },
              ),
              PremiumSheetRow(
                theme: activeTheme,
                icon: Icons.compare_arrows_rounded,
                accent: activeTheme.highlightColor,
                title: 'Crossfade',
                subtitle: crossfadeLabel,
                onTap: () {
                  Navigator.pop(ctx);
                  _showCrossfadeSheet(context, activeTheme);
                },
              ),
              PremiumSheetRow(
                theme: activeTheme,
                icon: Icons.timer_outlined,
                title: 'Sleep Timer & Fade-Out',
                subtitle: sleepTimer.isActive
                    ? (sleepTimer.mode == SleepTimerMode.endOfTrack
                        ? 'Pausing after the current song'
                        : 'Pausing in ${DurationFormatter.format(sleepTimer.remaining)}')
                    : 'Gradually duck volume before pausing',
                onTap: () {
                  Navigator.pop(ctx);
                  _showSleepTimerSheet(context, activeTheme);
                },
              ),
              PremiumSheetRow(
                theme: activeTheme,
                icon: Icons.info_outline_rounded,
                accent: activeTheme.highlightColor,
                title: 'Track Details & Audio Specs',
                subtitle:
                    song.isLocal ? 'Offline file' : '320 kbps online stream',
                onTap: () {
                  Navigator.pop(ctx);
                  _showTrackDetailsDialog(context, song, activeTheme);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCrossfadeSheet(
    BuildContext context,
    AppThemeType activeTheme,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final enabled = ref.watch(crossfadeProvider);
          final selected = ref.watch(crossfadeLengthProvider);
          return SafeArea(
            child: SingleChildScrollView(
              child: Container(
                margin: const EdgeInsets.all(10),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                decoration: premiumSheetDecoration(activeTheme, radius: 26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PremiumSheetHandle(theme: activeTheme),
                    PremiumSheetHeader(
                      theme: activeTheme,
                      icon: Icons.compare_arrows_rounded,
                      title: 'Crossfade',
                      subtitle: 'Blend the end of one song into the next',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                enabled ? 'On' : 'Off',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                enabled
                                    ? 'Next song blends in over '
                                          '${selected.inSeconds} s'
                                    : 'Songs change instantly — selected '
                                          '${selected.inSeconds} s',
                                style: AppTextStyles.subtitle.copyWith(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.68),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: enabled,
                          activeThumbColor: activeTheme.highlightColor,
                          activeTrackColor: activeTheme.primaryAccent,
                          inactiveThumbColor: Colors.white.withValues(
                            alpha: 0.7,
                          ),
                          inactiveTrackColor: Colors.white.withValues(
                            alpha: 0.18,
                          ),
                          onChanged: (value) {
                            HapticFeedback.selectionClick();
                            ref
                                .read(crossfadeProvider.notifier)
                                .setEnabled(value);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Blend length',
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CrossfadeLengthNotifier.options.map((option) {
                        return premiumChoiceChip(
                          theme: activeTheme,
                          label: '${option.inSeconds} s',
                          selected: option == selected,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(crossfadeLengthProvider.notifier)
                                .setDuration(option);
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showPlaybackSpeedSheet(BuildContext context, AppThemeType activeTheme) {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final currentSpeed = ref.read(playerProvider).playbackSpeed;
    final currentLabel =
        '${currentSpeed.toStringAsFixed(currentSpeed % 1 == 0 ? 0 : 2)}x';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          decoration: premiumSheetDecoration(activeTheme, radius: 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PremiumSheetHandle(theme: activeTheme),
              PremiumSheetHeader(
                theme: activeTheme,
                icon: Icons.speed_rounded,
                title: 'Playback Speed',
                subtitle: 'Same pitch, different pace',
                trailing: PremiumSheetPill(
                  label: currentLabel,
                  color: activeTheme.primaryAccent,
                ),
              ),
              premiumSheetDivider(activeTheme),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: speeds.map((speed) {
                  final isSelected = (speed - currentSpeed).abs() < 0.05;
                  return premiumChoiceChip(
                    theme: activeTheme,
                    label: '${speed}x',
                    selected: isSelected,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(playerProvider.notifier).setPlaybackSpeed(speed);
                      Navigator.pop(ctx);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                'Slow numbers suit bhajans and ballads, faster ones suit podcasts.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSleepTimerSheet(BuildContext context, AppThemeType activeTheme) {
    final presets = <int>[5, 10, 15, 30, 45, 60, 90];
    // Offer the length picked last time first, so a nightly routine is one tap.
    var lastMinutes = 30;
    try {
      lastMinutes = ref.read(storageServiceProvider).getSleepTimerMinutes();
    } catch (_) {}
    if (presets.remove(lastMinutes)) {
      presets.insert(0, lastMinutes);
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final timerState = ref.watch(sleepTimerProvider);
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: premiumSheetDecoration(activeTheme, radius: 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PremiumSheetHandle(theme: activeTheme),
                PremiumSheetHeader(
                  theme: activeTheme,
                  icon: Icons.bedtime_rounded,
                  title: 'Smart Sleep Timer',
                  subtitle: 'Fades the volume out, then pauses cleanly',
                  trailing: timerState.isActive
                      ? PremiumSheetPill(
                          label: timerState.mode == SleepTimerMode.endOfTrack
                              ? 'End of song'
                              : DurationFormatter.format(timerState.remaining),
                          icon: Icons.timer_outlined,
                          color: activeTheme.primaryAccent,
                        )
                      : null,
                ),
                premiumSheetDivider(activeTheme),
                Text(
                  'Music gently ducks in the final 25s before stopping. '
                  'Last used: $lastMinutes min (shown first).',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    premiumChoiceChip(
                      theme: activeTheme,
                      label: 'End of song',
                      icon: Icons.music_note_rounded,
                      selected: timerState.isActive &&
                          timerState.mode == SleepTimerMode.endOfTrack,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(sleepTimerProvider.notifier).startEndOfTrack();
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          PremiumSnackBar(
                            content: Text(
                              'Sleep timer: pausing after the current song',
                            ),
                          ),
                        );
                      },
                    ),
                    ...presets.map((mins) {
                      final isSelected =
                          timerState.isActive && timerState.totalMinutes == mins;
                      final isLastUsed = mins == lastMinutes;
                      return premiumChoiceChip(
                        theme: activeTheme,
                        label: isLastUsed ? '$mins min ★' : '$mins min',
                        selected: isSelected,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(sleepTimerProvider.notifier).startTimer(mins);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            PremiumSnackBar(
                              content: Text(
                                'Sleep timer set for $mins minutes with volume fade-out',
                              ),
                            ),
                          );
                        },
                      );
                    }),
                  ],
                ),
                if (timerState.isActive) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: PremiumPillButton(
                          label: '+5 Min',
                          icon: Icons.add_rounded,
                          accent: activeTheme.primaryAccent,
                          expand: true,
                          radius: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(sleepTimerProvider.notifier)
                                .addMinutes(5);
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              PremiumSnackBar(
                                content:
                                    Text('Added 5 minutes to sleep timer'),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PremiumPillButton(
                          label: 'Cancel Timer',
                          icon: Icons.timer_off_rounded,
                          accent: Colors.redAccent,
                          expand: true,
                          radius: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(sleepTimerProvider.notifier)
                                .cancelTimer();
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              PremiumSnackBar(
                                content: Text('Sleep timer cancelled'),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showTrackDetailsDialog(
    BuildContext context,
    SongModel song,
    AppThemeType activeTheme,
  ) {
    final localBanner = AlbumArtwork.extractLocalFilePath(song.artworkPath);
    final bannerLabel = localBanner != null
        ? 'Saved Offline (Local Banner)'
        : (song.artworkPath != null && song.artworkPath!.startsWith('http'))
            ? 'Remote Artwork'
            : 'Device / Generated';

    showDialog(
      context: context,
      builder: (ctx) => PremiumDialog(
        theme: activeTheme,
        icon: Icons.info_outline_rounded,
        title: song.title,
        subtitle: song.artist,
        leading: AlbumArtwork(
          size: 42,
          borderRadius: 12,
          artworkUrl: song.artworkPath,
          albumId: song.albumId,
          songId: song.rawId,
          songTitle: song.title,
          songArtist: song.artist,
        ),
        actions: [
          premiumDialogGhostButton(
            label: 'Close',
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailRow('Artist', song.artist),
            _buildDetailRow('Album', song.album),
            _buildDetailRow('Duration', DurationFormatter.format(song.duration)),
            _buildDetailRow(
                'Source', song.isLocal ? 'Offline Storage' : '320 kbps Stream'),
            _buildDetailRow('Banner', bannerLabel),
            if (song.fileSizeFormatted.isNotEmpty)
              _buildDetailRow('File Size', song.fileSizeFormatted),
            if (song.audioPath.contains('.'))
              _buildDetailRow(
                'Format',
                song.audioPath.split('.').last.split('?').first.toUpperCase(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One value inside the now-playing meta strip.
class _PlayerMeta {
  final IconData icon;
  final String label;
  final String value;

  const _PlayerMeta({
    required this.icon,
    required this.label,
    required this.value,
  });
}

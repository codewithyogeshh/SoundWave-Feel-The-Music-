import 'dart:async';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/core/widgets/album_artwork.dart';
import 'package:soundwave/core/widgets/glass_card.dart';
import 'package:soundwave/core/widgets/gradient_button.dart';
import 'package:soundwave/core/widgets/loading_widget.dart';
import 'package:soundwave/core/widgets/premium_refresh_indicator.dart';
import 'package:soundwave/core/widgets/reveal.dart';
import 'package:soundwave/core/widgets/section_header.dart';
import 'package:soundwave/features/online/widgets/download_options_sheet.dart';
import 'package:soundwave/features/online/widgets/online_song_tile.dart';
import 'package:soundwave/features/online/widgets/trending_song_card.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/online_music_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

import 'home_song_shelf.dart';

part 'home_screen_sections.dart';
part 'home_screen_hero.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onNavigateToExplore;
  final VoidCallback? onNavigateToLibrary;
  final VoidCallback? onNavigateToSearch;
  final VoidCallback? onNavigateToProfile;

  const HomeScreen({
    super.key,
    this.onNavigateToExplore,
    this.onNavigateToLibrary,
    this.onNavigateToSearch,
    this.onNavigateToProfile,
  });

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _selectedGenre = 'All';

  // Moves the TOP TRENDING banner through the feed so it never stays on one song.
  // It starts at a random song, so a new app session opens on a new banner.
  Timer? _heroRotator;
  int _heroTick = Random().nextInt(1 << 20);

  @override
  void initState() {
    super.initState();
    _startHeroRotation();
  }

  @override
  void dispose() {
    _heroRotator?.cancel();
    super.dispose();
  }

  void _startHeroRotation() {
    _heroRotator?.cancel();
    _heroRotator = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted) return;
      setState(() => _heroTick++);
    });
  }

  final List<String> _genrePills = [
    'All',
    'Trending',
    'Top Hindi',
    'Marathi',
    'Romantic',
    'Party Dance',
    'Lo-Fi',
    'Punjabi',
    'Devotional',
    'Study Music',
    'Arijit Singh',
  ];

  Future<void> _refreshFeeds() async {
    HapticFeedback.lightImpact();
    ref.invalidate(onlineTrendingProvider);
    if (_selectedGenre != 'All') {
      ref.invalidate(onlineGenreSongsProvider(_selectedGenre));
    }
    try {
      await ref.read(onlineTrendingProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final libState = ref.watch(libraryProvider);
    final activeTheme = ref.watch(themeProvider);
    final downloadedSongs = libState.downloadedSongs;
    final localSongs = libState.localSongs;

    // Fetch trending and genre songs online
    final trendingAsync = ref.watch(onlineTrendingProvider);
    final genreSongsAsync = _selectedGenre == 'All'
        ? trendingAsync
        : ref.watch(onlineGenreSongsProvider(_selectedGenre));

    final activeFeedAsync = _selectedGenre == 'All' ? trendingAsync : genreSongsAsync;
    final offlineMode = ref.watch(offlineModeProvider);
    final activeSongs = activeFeedAsync.asData?.value ?? const <SongModel>[];
    final showTrendingSection =
        !offlineMode && (activeFeedAsync.isLoading || activeSongs.isNotEmpty);
    final offlineFallbackHero = downloadedSongs.firstOrNull ?? localSongs.firstOrNull;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: PremiumRefreshIndicator(
        onRefresh: _refreshFeeds,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            // 1. Top Brand Header with live, functional shortcuts
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(left: 20, right: 20, top: 14, bottom: 8),
                child: Reveal(
                  index: 0,
                  child: _buildTopHeader(
                    context,
                    activeTheme,
                    downloadedCount: downloadedSongs.length,
                  ),
                ),
              ),
            ),

            // 1b. Premium quick-access dock with live library counts
            SliverToBoxAdapter(
              child: Reveal(
                index: 1,
                child: _buildQuickDock(activeTheme, libState),
              ),
            ),

            // 2. Hero Featured Banner (Dynamic for Selected Category or Offline Fallback)
            activeFeedAsync.when(
              data: (songs) {
                if (!offlineMode && songs.isNotEmpty) {
                  final heroSong = songs[_heroTick % songs.length];
                  return SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 550),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.05, 0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey('hero-${heroSong.id}'),
                        child: _buildHeroBanner(
                          context,
                          heroSong,
                          songs,
                          activeTheme,
                          badgeText: _selectedGenre == 'All'
                              ? 'TOP TRENDING • 320 KBPS'
                              : '${_selectedGenre.toUpperCase()} • 320 KBPS',
                          isOfflineFallback: false,
                        ),
                      ),
                    ),
                  );
                }
                if (offlineFallbackHero != null) {
                  final offlineQueue =
                      downloadedSongs.isNotEmpty ? downloadedSongs : localSongs;
                  return SliverToBoxAdapter(
                    child: _buildHeroBanner(
                      context,
                      offlineFallbackHero,
                      offlineQueue,
                      activeTheme,
                      badgeText: 'READY OFFLINE',
                      isOfflineFallback: true,
                    ),
                  );
                }
                return const SliverToBoxAdapter(child: SizedBox.shrink());
              },
              loading: () => offlineMode
                  ? const SliverToBoxAdapter(child: SizedBox.shrink())
                  : const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        child: ShimmerPlaceholder(height: 198, borderRadius: 26),
                      ),
                    ),
              error: (_, _) {
                if (offlineFallbackHero != null) {
                  final offlineQueue =
                      downloadedSongs.isNotEmpty ? downloadedSongs : localSongs;
                  return SliverToBoxAdapter(
                    child: _buildHeroBanner(
                      context,
                      offlineFallbackHero,
                      offlineQueue,
                      activeTheme,
                      badgeText: 'READY OFFLINE',
                      isOfflineFallback: true,
                    ),
                  );
                }
                return const SliverToBoxAdapter(child: SizedBox.shrink());
              },
            ),

            // 3. Curated Mood & Genre Filter Pills
            SliverToBoxAdapter(
              child: SizedBox(
                height: 64,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _genrePills.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final genre = _genrePills[index];
                    final isSelected = genre == _selectedGenre;
                    final selectedTextColor = activeTheme.onAccentGradient;
                    return Reveal(
                      index: index,
                      duration: const Duration(milliseconds: 420),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedGenre = genre;
                            _heroTick = 0;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(horizontal: 21),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: isSelected ? activeTheme.accentGradient : null,
                            color: isSelected
                                ? null
                                : activeTheme.primaryAccent.withValues(alpha: 0.17),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.62)
                                  : activeTheme.primaryAccent.withValues(alpha: 0.42),
                              width: isSelected ? 1.6 : 1.2,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: activeTheme.highlightColor.withValues(alpha: 0.68),
                                      blurRadius: 26,
                                      spreadRadius: 2,
                                      offset: const Offset(0, 8),
                                    ),
                                  ]
                                : [
                                    BoxShadow(
                                      color: activeTheme.primaryAccent.withValues(alpha: 0.2),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isSelected) ...[
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 15,
                                  color: selectedTextColor,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Text(
                                genre,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  color: isSelected
                                      ? selectedTextColor
                                      : Colors.white.withValues(alpha: 0.95),
                                  letterSpacing: isSelected ? -0.2 : 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            // 4. Horizontal Selected Genre / Trending Online Hits Carousel
            if (showTrendingSection) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          // Accent marker that ties the rail to the active theme.
                          Container(
                            width: 3,
                            height: 18,
                            decoration: BoxDecoration(
                              gradient: activeTheme.primaryGradient,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Icon(
                            _selectedGenre == 'All'
                                ? Icons.whatshot_rounded
                                : Icons.auto_awesome_rounded,
                            color: activeTheme.highlightColor,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _selectedGenre == 'All'
                                ? 'Trending Online Hits'
                                : '$_selectedGenre Hits',
                            style: AppTextStyles.sectionTitle.copyWith(
                              fontSize: 17,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              activeTheme.primaryAccent.withValues(alpha: 0.26),
                              activeTheme.secondaryAccent.withValues(alpha: 0.18),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: activeTheme.primaryAccent.withValues(alpha: 0.45),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.hd_rounded,
                              size: 11,
                              color: activeTheme.primaryAccent,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '320 KBPS',
                              style: TextStyle(
                                color: activeTheme.primaryAccent,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              activeFeedAsync.when(
                data: (songs) {
                  if (songs.isEmpty) {
                    return const SliverToBoxAdapter(child: SizedBox.shrink());
                  }
                  return SliverToBoxAdapter(
                    child: SizedBox(
                      height: 224,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: songs.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          final song = songs[index];
                          return TrendingSongCard(song: song, playlist: songs);
                        },
                      ),
                    ),
                  );
                },
                loading: () => SliverToBoxAdapter(
                  child: SizedBox(
                    height: 212,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 3,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (_, _) => const ShimmerPlaceholder(
                        width: 156,
                        height: 210,
                        borderRadius: 20,
                      ),
                    ),
                  ),
                ),
                error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 18)),
            ],

            // 5. In-App Downloaded Songs (Offline Access Section)
            if (downloadedSongs.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Downloaded for Offline (${downloadedSongs.length})',
                  actionText: 'View all',
                  onActionTap: widget.onNavigateToLibrary,
                ),
              ),
              SliverToBoxAdapter(
                child: HomeSongShelf(
                  songs: downloadedSongs,
                  activeTheme: activeTheme,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],

            // 5b. Listening history: everything played, online songs included,
            // so a song can be replayed without searching again.
            if (libState.recentlyPlayedSongs.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Recently played',
                  actionText: 'View all',
                  onActionTap: widget.onNavigateToLibrary,
                ),
              ),
              SliverToBoxAdapter(
                child: HomeSongShelf(
                  songs: libState.recentlyPlayedSongs,
                  activeTheme: activeTheme,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],

            // 6. Selected Genre / All Online Songs Feed
            SliverToBoxAdapter(
              child: SectionHeader(
                title: _selectedGenre == 'All' ? 'Hot Online Tracks' : '$_selectedGenre Hits',
                actionText: 'Search more',
                onActionTap: widget.onNavigateToSearch ?? widget.onNavigateToExplore,
              ),
            ),

            genreSongsAsync.when(
              data: (songs) {
                if (songs.isEmpty) {
                  return SliverToBoxAdapter(
                    child: _buildOfflineRetryCard(activeTheme),
                  );
                }

                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final song = songs[index];
                      return OnlineSongTile(
                        song: song,
                        playlist: songs,
                      );
                    },
                    childCount: songs.length,
                  ),
                );
              },
              loading: () => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: Column(
                    children: List.generate(
                      4,
                      (_) => const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: ShimmerPlaceholder(height: 70, borderRadius: 18),
                      ),
                    ),
                  ),
                ),
              ),
              error: (_, _) => SliverToBoxAdapter(
                child: _buildOfflineRetryCard(activeTheme),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 20)),

            // 7. Device Audio Storage Tile
            if (localSongs.isNotEmpty)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: GlassCard(
                    borderRadius: 18,
                    blur: 0,
                    color: activeTheme.secondaryBackground.withValues(alpha: 0.65),
                    borderColor: activeTheme.primaryAccent.withValues(alpha: 0.25),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    onTap: widget.onNavigateToLibrary,
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: activeTheme.primaryAccent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.phone_android_rounded,
                            color: activeTheme.primaryAccent,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Device Storage Audio',
                                style: AppTextStyles.songTitle.copyWith(fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${localSongs.length} local audio files on your phone',
                                style: AppTextStyles.artistName.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Open Library',
                          style: AppTextStyles.actionLink.copyWith(
                            fontSize: 12,
                            color: activeTheme.primaryAccent,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 12,
                          color: activeTheme.primaryAccent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            const SliverToBoxAdapter(
              child: SizedBox(height: 175),
            ),
          ],
        ),
      ),
    );
  }

}


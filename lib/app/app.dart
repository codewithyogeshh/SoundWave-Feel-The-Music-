import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/router.dart';
import 'package:soundwave/app/theme/app_theme.dart';
import 'package:soundwave/core/dev/glass_debug.dart';
import 'package:soundwave/features/maintenance/presentation/maintenance_screen.dart';
import 'package:soundwave/features/splash/presentation/splash_screen.dart';
import 'package:soundwave/features/update/presentation/update_available_dialog.dart';
import 'package:soundwave/features/update/services/update_service.dart';
import 'package:soundwave/features/widget/services/home_widget_service.dart';
import 'package:soundwave/shared/providers/download_provider.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/maintenance_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

class SoundWaveApp extends ConsumerStatefulWidget {
  const SoundWaveApp({super.key});

  @override
  ConsumerState<SoundWaveApp> createState() => _SoundWaveAppState();
}

class _SoundWaveAppState extends ConsumerState<SoundWaveApp>
    with WidgetsBindingObserver {
  Timer? _updateTimer;
  Timer? _widgetProgressTimer;
  Timer? _downloadResumeTimer;

  /// The animated launch screen stays above the router until it has played
  /// once, then cross-fades away and is never rebuilt.
  bool _showSplash = true;

  /// Widget tests drive the app with a fake clock and start tapping right
  /// after the first frame, so the launch choreography is skipped there. The
  /// binding type is the only signal available without importing the test
  /// framework into the app, and it never matches in a real build.
  static bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('TestWidgets');

  @override
  void initState() {
    super.initState();
    _showSplash = !_isWidgetTest;
    WidgetsBinding.instance.addObserver(this);
    // Keep the app in step with the remote maintenance switch. The first check
    // runs during the splash, so the app never waits on the network.
    Future.microtask(() => ref.read(maintenanceProvider.notifier).refresh());
    // Home screen widget: receive play/pause, next and previous taps.
    HomeWidgetService.listen(_handleWidgetAction);
    // Paint the widget with whatever is already loaded (e.g. the resumed song).
    Future.microtask(_syncHomeWidget);
    // A button tapped while the app was closed is replayed once we are up.
    Future.microtask(_runPendingWidgetAction);
    // Tapping the widget itself opens the player screen, not just the app.
    Future.microtask(_openPendingWidgetRoute);
    // Continue a queue that was interrupted by the app being killed.
    _downloadResumeTimer = Timer(const Duration(seconds: 2), _resumeDownloads);
    // Keep the widget progress bar moving while music plays.
    _widgetProgressTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      if (ref.read(playerProvider).isPlaying) _syncHomeWidget();
    });
    // Delay the check so it never collides with the first-launch permission
    // sheet and never slows down startup.
    _updateTimer = Timer(const Duration(seconds: 3), _checkForUpdate);
  }

  void _handleWidgetAction(String action) {
    final player = ref.read(playerProvider.notifier);
    switch (action) {
      case 'playPause':
        player.togglePlayPause();
        break;
      case 'openPlayer':
        _openNowPlaying();
        break;
      case 'next':
      case 'prev':
        if (_hasActivePlayback()) {
          if (action == 'next') {
            player.skipToNext();
          } else {
            player.skipToPrevious();
          }
        } else {
          // Nothing is loaded yet, so a skip starts the first song instead of
          // doing nothing at all.
          final playerState = ref.read(playerProvider);
          final song = playerState.currentSong;
          if (song != null) {
            player.playTrack(song, queue: playerState.queue);
          }
        }
        break;
    }
  }

  Future<void> _runPendingWidgetAction() async {
    final action = await HomeWidgetService.consumePendingAction();
    if (action == null || !mounted) return;
    // Let the restored session settle so the tap acts on the right song.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    final queueWasEmpty = ref.read(playerProvider).queue.isEmpty;
    _handleWidgetAction(action);
    // A cold start can restore the saved queue after the tap has already been
    // replayed, so the skip had nothing to move. Retry once the queue is back
    // instead of losing the tap.
    if ((action == 'next' || action == 'prev') && queueWasEmpty) {
      for (var attempt = 0; attempt < 12; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!mounted) return;
        if (ref.read(playerProvider).queue.isNotEmpty) {
          _handleWidgetAction(action);
          return;
        }
      }
    }
  }

  /// Continue any downloads that were queued or in flight when the process
  /// last stopped. The provider enforces the Wi-Fi-only setting, so mobile
  /// data leaves the queue paused.
  Future<void> _resumeDownloads() async {
    if (!mounted) return;
    await ref.read(downloadProvider.notifier).resumePending();
  }

  /// The widget was tapped: open the player screen straight away so the user
  /// lands on the song instead of hunting for it.
  Future<void> _openPendingWidgetRoute() async {
    final route = await HomeWidgetService.consumePendingRoute();
    if (route == null || !mounted) return;
    // Give the resumed session a moment so a restored song is already loaded.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    if (route == '/now-playing') {
      _openNowPlaying();
    } else {
      appRouter.push(route);
    }
  }

  void _openNowPlaying() {
    if (ref.read(playerProvider).currentSong == null) return;
    if (appRouter.routeInformationProvider.value.uri.path == '/now-playing') {
      return;
    }
    appRouter.push('/now-playing');
  }

  /// True when a real song is loaded or the user already started playback.
  bool _hasActivePlayback() {
    final playerState = ref.read(playerProvider);
    if (playerState.isPlaying || playerState.position > Duration.zero) {
      return true;
    }
    final session = ref.read(storageServiceProvider).getPlaybackSession();
    return session != null && session.queue.isNotEmpty;
  }

  /// Title and artist for the widget. Falls back to the last saved session so
  /// the demo track the app preloads for browsing never shows up as "current".
  ({String title, String artist, String? artwork}) _widgetLabels() {
    final playerState = ref.read(playerProvider);
    var song = playerState.currentSong;
    if (!playerState.isPlaying && playerState.position <= Duration.zero) {
      final session = ref.read(storageServiceProvider).getPlaybackSession();
      if (session != null && session.queue.isNotEmpty) {
        song = session.queue[session.index.clamp(0, session.queue.length - 1)];
      } else {
        song = null;
      }
    }
    return (
      title: song?.title ?? 'SoundWave',
      artist: song?.artist ?? 'Tap to open',
      artwork: song?.artworkPath,
    );
  }

  /// Title of the song the queue plays next, so the widget can show it. The
  /// shuffle order lives inside the audio engine, which answers with the song a
  /// skip would really start, so the line stays useful while shuffling.
  String? _nextSongTitle() {
    final playerState = ref.read(playerProvider);
    if (playerState.currentSong == null) return null;
    return ref.read(playerProvider.notifier).upcomingSongTitle;
  }

  void _syncHomeWidget() {
    if (!mounted) return;
    final labels = _widgetLabels();
    final playerState = ref.read(playerProvider);
    HomeWidgetService.update(
      title: labels.title,
      artist: labels.artist,
      artwork: labels.artwork,
      nextTitle: _nextSongTitle(),
      isPlaying: playerState.isPlaying,
      position: playerState.position,
      duration: playerState.duration,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(maintenanceProvider.notifier).refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updateTimer?.cancel();
    _widgetProgressTimer?.cancel();
    _downloadResumeTimer?.cancel();
    super.dispose();
  }

  /// Asks GitHub for a newer release a few seconds after launch so a fresh APK
  /// is never hunted for manually. Stays silent when offline.
  Future<void> _checkForUpdate() async {
    if (!mounted) return;
    // A maintenance window hides the app, so an update prompt would be noise.
    if (ref.read(maintenanceProvider).active) return;

    final update = await UpdateService.check();
    if (update == null || !mounted) return;

    final dialogContext = rootNavigatorKey.currentContext;
    if (dialogContext == null) return;

    await UpdateAvailableDialog.show(dialogContext, update);
  }

  @override
  Widget build(BuildContext context) {
    final activeTheme = ref.watch(themeProvider);
    final maintenance = ref.watch(maintenanceProvider);

    // Keep the home screen widget in step with the player.
    ref.listen<PlayerState>(playerProvider, (previous, next) {
      if (previous?.currentSong?.id == next.currentSong?.id &&
          previous?.isPlaying == next.isPlaying) {
        return;
      }
      final labels = _widgetLabels();
      HomeWidgetService.update(
        title: labels.title,
        artist: labels.artist,
        artwork: labels.artwork,
        nextTitle: _nextSongTitle(),
        isPlaying: next.isPlaying,
        position: next.position,
        duration: next.duration,
      );
    });

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    return MaterialApp.router(
      title: 'SoundWave',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromType(activeTheme),
      routerConfig: appRouter,
      builder: (context, child) {
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            // Sits under the splash, so the launch animation still plays and
            // then reveals the maintenance notice instead of the app.
            if (maintenance.blocksApp)
              Positioned.fill(child: MaintenanceScreen(state: maintenance)),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 620),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeInOutCubic,
                // Expand both the launch screen and the app to the full
                // viewport; the default loose Stack would shrink the splash
                // to its intrinsic width.
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.center,
                  children: [...previousChildren, ?currentChild],
                ),
                child: _showSplash
                    ? SplashScreen(
                        key: const ValueKey('soundwave-splash'),
                        theme: activeTheme,
                        duration: const Duration(milliseconds: 1800),
                        onFinished: () {
                          if (mounted) setState(() => _showSplash = false);
                        },
                      )
                    : const SizedBox.shrink(key: ValueKey('soundwave-ready')),
              ),
            ),
            // Sits above the router so glass can be flipped from any screen,
            // including mid-scroll, when comparing frame times on a device.
            const Positioned.fill(child: GlassDebugBadge()),
          ],
        );
      },
    );
  }
}

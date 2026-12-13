import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/app/app.dart';
import 'package:soundwave/app/theme/theme_model.dart';
import 'package:soundwave/features/library/services/library_storage_service.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';
import 'package:soundwave/features/player/services/audio_handler.dart';
import 'package:soundwave/features/player/services/battery_guard_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Cap the in-memory image cache so scrolling lists with album art do not
  // grow unbounded on low-end devices. 100 MB / 200 images is a safe ceiling.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 100 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 200;

  // Portrait orientation is locked declaratively in AndroidManifest.xml
  // Avoiding runtime setPreferredOrientations prevents MIUI from altering system auto-rotate settings

  // Dispose any lingering native ExoPlayer instances left behind by a prior engine session
  await SoundWaveAudioHandler.disposeOrphanedNativePlayers();

  // Initialize background Audio Service
  SoundWaveAudioHandler? audioHandler;
  try {
    audioHandler = await initAudioService();
  } catch (e) {
    debugPrint('AudioService init fallback: $e');
    audioHandler = SoundWaveAudioHandler();
  }

  // Initialize Local Storage Service (SharedPreferences)
  final storageService = await LibraryStorageService.create();

  // Apply saved playback/battery preferences before the first track loads.
  audioHandler.pauseOnHeadphoneUnplug = storageService
      .getPauseOnHeadphoneUnplug();
  audioHandler.setBatterySaver(storageService.getBatterySaver());
  audioHandler.stopWhenTaskRemoved = storageService.getStopWhenSwipedAway();
  audioHandler.setFadeDuration(
    Duration(milliseconds: storageService.getAudioFadeMs()),
  );
  audioHandler.setCrossfade(
    enabled: storageService.getCrossfadeEnabled(),
    duration: Duration(milliseconds: storageService.getCrossfadeMs()),
  );
  OnlineMusicService.highQualityStreams = storageService
      .getHighQualityStreams();
  OnlineMusicService.offlineMode = storageService.getOfflineMode();

  // The Liquid Glass material follows the saved theme: a restored Liquid Glass
  // theme enables the translucent surfaces, and every other theme turns them
  // off. Doing it before the first frame keeps the flag from drifting away from
  // the theme, since both providers read their initial state from storage.
  final savedTheme = storageService.prefs.getString(ThemeNotifier.themePrefKey);
  await storageService.setLiquidGlass(
    savedTheme == AppThemeType.liquidGlass.name,
  );

  // Pause playback before the battery dies when it drops to 15%.
  BatteryGuard(audioHandler, storageService).start();

  runApp(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(audioHandler),
        storageServiceProvider.overrideWithValue(storageService),
      ],
      // One shared backdrop layer for the app, so the many glass cards of a
      // scrolling page are blurred in a single pass instead of one pass per
      // card. Cards opt in with BackdropFilter.grouped.
      child: BackdropGroup(child: const SoundWaveApp()),
    ),
  );
}

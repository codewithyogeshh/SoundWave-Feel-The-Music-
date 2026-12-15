import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/utils/crossfade_policy.dart';

Future<SoundWaveAudioHandler> initAudioService() async {
  return await AudioService.init(
    builder: () => SoundWaveAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.soundwave.app.channel.audio',
      androidNotificationChannelName: 'SoundWave Playback',
      androidNotificationChannelDescription: 'Music playback controls',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      androidShowNotificationBadge: true,
    ),
  );
}

class SoundWaveAudioHandler extends BaseAudioHandler with SeekHandler {
  static const Map<String, String> _httpHeaders = {
    'User-Agent': 'Mozilla/5.0 (Linux; Android 14)',
  };

  static SoundWaveAudioHandler? _activeInstance;

  /// Disposes any orphaned native just_audio ExoPlayer instances left behind
  /// by an interrupted startup or engine restart before creating a new handler.
  static Future<void> disposeOrphanedNativePlayers() async {
    try {
      await const MethodChannel('com.ryanheise.just_audio.methods')
          .invokeMethod<void>('disposeAllPlayers');
    } catch (_) {
      // Ignored in tests or platforms without a registered native channel.
    }
  }

  /// Resolves either a remote HTTPS URL or an offline cached local banner file
  /// URI so Android notifications & lockscreen controls render artwork offline.
  static Uri? resolveArtUri(String? artworkPath) {
    if (artworkPath == null) return null;
    final trimmed = artworkPath.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('content://')) {
      return Uri.tryParse(trimmed);
    }

    if (trimmed.startsWith('assets/') || trimmed.startsWith('asset://')) {
      return null;
    }

    if (!kIsWeb) {
      final filePath = trimmed.startsWith('file://')
          ? (Uri.tryParse(trimmed)?.toFilePath() ?? trimmed.substring(7))
          : trimmed;
      final file = File(filePath);
      if (file.existsSync()) {
        return Uri.file(file.path);
      }
    }
    return null;
  }

  /// The Android equalizer / loudness enhancer only exist on Android. When
  /// just_audio activates the player it asks the platform for the equalizer
  /// parameters, and on a platform without that method (web, iOS) it throws
  /// UnimplementedError from setAudioSource — which left every track silently
  /// unloaded and unplayable. So the effects are only attached on Android.
  static bool get _androidEffectsSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // Disable just_audio's built-in interruption listeners so only SoundWaveAudioHandler
  // handles audio focus & becoming-noisy events without duplicate/blind resumes.
  // Platform equalizer effects are attached through the AudioPipeline at construction
  // (this just_audio version has no setAndroidAudioEffects). They default to disabled
  // and are enabled/configured by _restoreEqualizer().
  /// Two players share the work: one plays, the other holds the next track.
  /// The next song is loaded ahead of time, so a track change has no silence,
  /// and at the end of a song the two volumes cross over for a smooth blend.
  late final _PlayerSlot _slotA;
  late final _PlayerSlot _slotB;
  bool _slotAIsActive = true;

  /// Notifies the UI when the audible player changes after a crossfade, so it
  /// can move its position/duration listeners to the new player.
  late final ValueNotifier<AudioPlayer> activePlayerNotifier;

  _PlayerSlot get _activeSlot => _slotAIsActive ? _slotA : _slotB;
  _PlayerSlot get _idleSlot => _slotAIsActive ? _slotB : _slotA;
  AudioPlayer get _player => _activeSlot.player;

  List<SongModel> _currentQueue = [];
  int _currentIndex = 0;
  bool _isShuffle = false;
  List<int> _shuffledIndices = [];
  int _shufflePointer = 0;
  AudioServiceRepeatMode _repeatMode = AudioServiceRepeatMode.none;

  /// Fresh shuffle order for a brand new queue: the current song first, the
  /// rest shuffled.
  void _resetShuffleIndices() {
    if (_currentQueue.isEmpty) {
      _shuffledIndices = [];
      _shufflePointer = 0;
      return;
    }
    final indices = List<int>.generate(_currentQueue.length, (i) => i);
    indices.remove(_currentIndex);
    indices.shuffle();
    _shuffledIndices = [_currentIndex, ...indices];
    _shufflePointer = 0;
  }

  /// Keeps the songs that were already shuffled and only shuffles the ones
  /// that were added since (queue topped up with similar songs). Without this,
  /// every queue update reshuffled everything and replay songs the listener
  /// had already heard.
  void _extendShuffleIndices() {
    if (_currentQueue.isEmpty || _shuffledIndices.isEmpty) {
      _resetShuffleIndices();
      return;
    }
    final kept = _shuffledIndices
        .where((i) => i >= 0 && i < _currentQueue.length)
        .toList();
    final keptSet = kept.toSet();
    final currentPosition = kept.indexOf(_currentIndex);
    if (currentPosition < 0) {
      _resetShuffleIndices();
      return;
    }
    final fresh = <int>[
      for (var i = 0; i < _currentQueue.length; i++)
        if (!keptSet.contains(i)) i,
    ]..shuffle();
    if (_shufflePointer >= kept.length) _shufflePointer = currentPosition;
    _shuffledIndices = [...kept, ...fresh];
  }

  int _loadGeneration = 0;
  bool _isTransitioningTrack = false;

  // Persisted platform equalizer settings (applied to the audio engine).
  bool _lastEqEnabled = true;
  List<double> _lastEqGains = const [5.5, 4.0, -1.0, 2.0, 3.5];
  double _lastBassBoost = 0.65;
  double _lastVirtualizer = 0.30;
  bool _userPausedDuringLoad = false;
  bool _wasPlayingBeforeInterruption = false;
  double _volumeBeforeDuck = 1.0;
  bool _disposed = false;

  // Fade in/out so playback never starts or stops with a hard volume jump.
  // The ramp length is tunable from Profile & Settings; zero turns it off.
  static const Duration _fadeTick = Duration(milliseconds: 40);
  static const double _fadeFloor = 0.005;

  Duration _fadeInDuration = const Duration(milliseconds: 700);
  Duration _fadeOutDuration = const Duration(milliseconds: 420);

  Timer? _fadeTimer;

  // Crossfade: the next track is loaded into the idle player a few seconds
  // before the current one ends, then both volumes ramp past each other.
  // Crossfade is on by default at 4 s; zero turns it off and only the instant
  // handover stays. Repeat-one and tracks under 30 s never crossfade.
  bool _crossfadeEnabled = true;
  Duration _crossfadeDuration = const Duration(seconds: 4);

  SongModel? _preparedSong;
  int _preparedIndex = -1;
  bool _preparedReady = false;
  bool _preparing = false;
  int _prepareGeneration = 0;
  bool _crossfading = false;
  Timer? _crossfadeTimer;

  /// Bumped whenever a blend is settled or dropped, so an earlier blend that
  /// is still waiting on a player call can see that it is stale and stop.
  int _crossfadeToken = 0;
  Completer<void>? _crossfadeDone;

  /// Set by the sleep timer's "End of song" choice. While it is on, no next
  /// song is prepared or blended in, and the end of the song pauses playback.
  bool _pauseAtEndOfTrack = false;

  /// True when a second player can be used for the handover. The web player
  /// keeps one cached audio element, so wall-to-wall playback is not offered
  /// there; every other platform uses the two-player path.
  bool get _twoPlayerSupported => !kIsWeb;

  /// The volume the listener actually asked for. Fades move away from it and
  /// always come back to it, so a fade never changes the saved level.
  double _targetVolume = 1.0;

  /// Stops playback when headphones are unplugged or a headset disconnects.
  /// Toggled from Profile & Settings and remembered across launches.
  bool pauseOnHeadphoneUnplug = true;

  /// Notifies the UI when playback is paused automatically (headphones
  /// unplugged or an audio interruption). The UI shows a short message and
  /// clears the value again.
  final ValueNotifier<String?> autoPauseReason = ValueNotifier<String?>(null);

  /// When true, swiping SoundWave away from recent apps also stops playback.
  bool stopWhenTaskRemoved = false;

  bool _batterySaver = false;
  bool get batterySaver => _batterySaver;

  late final Future<void> _audioSessionReady;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  StreamSubscription<ProcessingState>? _processingStateSub;
  StreamSubscription<Duration>? _recoveryPositionSub;

  /// Last position the engine reported for the loaded track, kept so an
  /// expired stream can be reloaded and resumed where the listener was.
  Duration _lastKnownPosition = Duration.zero;

  // Expired-stream recovery bookkeeping. JioSaavn CDN links are signed and
  // stop working after a while, so a queue restored from an earlier launch can
  // hold dead URLs. Each track may be resolved again a couple of times before
  // the app gives up instead of looping on the network.
  static const int _maxStreamRefreshAttempts = 2;
  static const Duration _streamRefreshCooldown = Duration(seconds: 8);
  static const Duration _streamRefreshWindow = Duration(minutes: 5);
  final Map<String, int> _streamRefreshAttempts = <String, int>{};
  final Map<String, DateTime> _streamRefreshTimes = <String, DateTime>{};
  bool _isRefreshingStream = false;

  SoundWaveAudioHandler() {
    final previous = _activeInstance;
    if (previous != null && !identical(previous, this)) {
      previous._disposePreviousInstance();
    }
    _activeInstance = this;
    _slotA = _createSlot();
    _slotB = _createSlot();
    activePlayerNotifier = ValueNotifier<AudioPlayer>(_slotA.player);
    _audioSessionReady = _initAudioSession();
    _listenToPlayerStreams();
  }

  _PlayerSlot _createSlot() {
    final equalizer = AndroidEqualizer();
    final loudness = AndroidLoudnessEnhancer();
    final player = AudioPlayer(
      handleInterruptions: false,
      audioPipeline: _androidEffectsSupported
          ? AudioPipeline(androidAudioEffects: [equalizer, loudness])
          : null,
    );
    return _PlayerSlot(player: player, equalizer: equalizer, loudness: loudness);
  }

  /// Battery saver bypasses the equalizer/loudness DSP to reduce CPU use.
  void setBatterySaver(bool value) {
    if (_batterySaver == value) return;
    _batterySaver = value;
    unawaited(_restoreEqualizer());
  }

  AudioPlayer get player => _player;
  List<SongModel> get currentQueue => _currentQueue;
  int get currentIndex => _currentIndex;
  SongModel? get currentSong =>
      (_currentIndex >= 0 && _currentIndex < _currentQueue.length)
      ? _currentQueue[_currentIndex]
      : null;

  /// The song a skip would start next, without touching playback. It follows
  /// the same rules as [skipToNext] (shuffle order and repeat-all), so the home
  /// widget can preview it even when the order only lives in the engine.
  SongModel? get upcomingSong {
    if (_disposed || _currentQueue.isEmpty) return null;
    if (_isShuffle) {
      if (_shuffledIndices.length < 2) return null;
      var pointer = _shufflePointer + 1;
      if (pointer >= _shuffledIndices.length) {
        if (_repeatMode == AudioServiceRepeatMode.none) return null;
        pointer = 0;
      }
      final nextIndex = _shuffledIndices[pointer];
      if (nextIndex < 0 || nextIndex >= _currentQueue.length) return null;
      return _currentQueue[nextIndex];
    }
    if (hasNext) return _currentQueue[_currentIndex + 1];
    if (_repeatMode == AudioServiceRepeatMode.all) return _currentQueue.first;
    return null;
  }

  void _disposePreviousInstance() {
    if (_disposed) return;
    _disposed = true;
    ++_loadGeneration;
    _isTransitioningTrack = false;
    _wasPlayingBeforeInterruption = false;
    _cancelVolumeFade();
    _cancelCrossfade();
    _noisySub?.cancel();
    _interruptionSub?.cancel();
    _playbackEventSub?.cancel();
    _processingStateSub?.cancel();
    _recoveryPositionSub?.cancel();
    unawaited(_slotA.player.dispose().catchError((_) {}));
    unawaited(_slotB.player.dispose().catchError((_) {}));
    activePlayerNotifier.dispose();
  }

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      if (_disposed) return;
      await session.configure(const AudioSessionConfiguration.music());
      if (_disposed) return;

      _noisySub = session.becomingNoisyEventStream.listen((_) {
        if (_disposed || !pauseOnHeadphoneUnplug) return;
        _wasPlayingBeforeInterruption = false;
        autoPauseReason.value = 'headphones';
        pause();
      });

      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (_disposed) return;
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _cancelVolumeFade();
              _volumeBeforeDuck = _targetVolume;
              _player.setVolume((_volumeBeforeDuck * 0.4).clamp(0.1, 1.0));
              _wasPlayingBeforeInterruption = false;
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              if (_player.playing) {
                _wasPlayingBeforeInterruption = true;
                autoPauseReason.value = 'interruption';
                pause();
              } else {
                _wasPlayingBeforeInterruption = false;
              }
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(_volumeBeforeDuck);
              _wasPlayingBeforeInterruption = false;
              break;
            case AudioInterruptionType.pause:
              if (_wasPlayingBeforeInterruption) {
                _wasPlayingBeforeInterruption = false;
                play();
              }
              break;
            case AudioInterruptionType.unknown:
              _wasPlayingBeforeInterruption = false;
              break;
          }
        }
      });
    } catch (e) {
      debugPrint('AudioSession init error: $e');
    }
  }

  void _listenToPlayerStreams() {
    // Rebinding after a crossfade must not leave the old player's streams on.
    _playbackEventSub?.cancel();
    _processingStateSub?.cancel();
    _recoveryPositionSub?.cancel();
    activePlayerNotifier.value = _player;

    // Player state -> PlaybackState stream for system notification
    _playbackEventSub = _player.playbackEventStream.listen(
      (PlaybackEvent event) {
        if (_disposed) return;
        final isPlaying = _player.playing;
        playbackState.add(
          playbackState.value.copyWith(
            controls: [
              MediaControl.skipToPrevious,
              if (isPlaying) MediaControl.pause else MediaControl.play,
              MediaControl.skipToNext,
              MediaControl.stop,
            ],
            systemActions: const {
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
            androidCompactActionIndices: const [0, 1, 2],
            processingState: const {
              ProcessingState.idle: AudioProcessingState.idle,
              ProcessingState.loading: AudioProcessingState.loading,
              ProcessingState.buffering: AudioProcessingState.buffering,
              ProcessingState.ready: AudioProcessingState.ready,
              ProcessingState.completed: AudioProcessingState.completed,
            }[_player.processingState]!,
            playing: isPlaying,
            updatePosition: _player.position,
            bufferedPosition: _player.bufferedPosition,
            speed: _player.speed,
            queueIndex: _currentIndex,
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        // An expired CDN URL usually arrives here (not as a throw from
        // setAudioSource), so this is where the song gets resolved again.
        unawaited(_recoverExpiredStream(error));
      },
    );

    // Auto next on song completion & dynamic equalizer attachment
    _processingStateSub = _player.processingStateStream.distinct().listen(
      (state) {
        if (_disposed || _isTransitioningTrack) return;
        if (state == ProcessingState.ready) {
          _restoreEqualizer();
        }
        if (state == ProcessingState.completed) {
          if (_crossfading) return;
          // "Stop after this song" owns the end of the queue: no next song is
          // started, so nothing of the following song can leak out.
          if (_pauseAtEndOfTrack) {
            _pauseAtEndOfTrack = false;
            unawaited(_stopAfterTrack());
            return;
          }
          final nextIndex = _nextQueueIndex;
          if (_repeatMode == AudioServiceRepeatMode.one) {
            unawaited(seek(Duration.zero));
            unawaited(play());
          } else if (nextIndex != null &&
              _preparedReady &&
              _preparedIndex == nextIndex) {
            // The next song is already loaded and buffered, so start it now
            // instead of loading it after this one has finished.
            unawaited(_handOverPrepared());
          } else if (hasNext ||
              _isShuffle ||
              _repeatMode == AudioServiceRepeatMode.all) {
            unawaited(skipToNext());
          } else {
            unawaited(pause());
            unawaited(seek(Duration.zero));
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        unawaited(_recoverExpiredStream(error));
      },
    );

    // Remember how far the current track got, so a stream that dies mid-song
    // restarts from the same second instead of from the beginning.
    _recoveryPositionSub = _player.positionStream.listen((position) {
      if (_disposed) return;
      if (position > Duration.zero) {
        _lastKnownPosition = position;
      }
      _maybePrepareNext(position);
    });
  }

  /// True for tracks whose playable URL is a short-lived remote link that can
  /// be resolved again from the song id. Downloaded and local files are never
  /// refreshed this way.
  static bool _canRefreshStream(SongModel song) =>
      song.sourceType == AudioSourceType.network &&
      song.id.startsWith('online_');

  /// Called when playback fails. Only the current online track is retried; a
  /// paused player and an interrupted load (a fast skip) are left alone.
  Future<void> _recoverExpiredStream(Object error, {Duration? position}) async {
    if (_disposed || _isRefreshingStream) return;
    if (error is PlayerInterruptedException) return;
    if (_userPausedDuringLoad) return;

    final song = currentSong;
    if (song == null || !_canRefreshStream(song)) {
      debugPrint('Playback error: $error');
      return;
    }

    final resumeAt =
        position ??
        (_lastKnownPosition > Duration.zero
            ? _lastKnownPosition
            : _player.position);
    debugPrint('Stream error for ${song.id}: $error — refreshing at $resumeAt');
    await _refreshStream(song, resumeAt);
  }

  /// Resolves [song] again and restarts it at [position].
  ///
  /// Returns true when a fresh URL was loaded. Attempts per track are capped
  /// and spaced out so a broken connection cannot start an endless reload
  /// loop, and the cap is forgotten after [_streamRefreshWindow] so the same
  /// song played much later still gets a fresh try.
  Future<bool> _refreshStream(SongModel song, Duration position) async {
    if (_disposed || _isRefreshingStream) return false;

    final key = song.id;
    final lastAttempt = _streamRefreshTimes[key];
    if (lastAttempt == null ||
        DateTime.now().difference(lastAttempt) > _streamRefreshWindow) {
      _streamRefreshAttempts.remove(key);
    }
    final attempts = _streamRefreshAttempts[key] ?? 0;
    if (attempts >= _maxStreamRefreshAttempts) {
      debugPrint('Stream refresh gave up for $key after $attempts attempts');
      return false;
    }
    if (lastAttempt != null &&
        DateTime.now().difference(lastAttempt) < _streamRefreshCooldown) {
      return false;
    }

    _streamRefreshAttempts[key] = attempts + 1;
    _streamRefreshTimes[key] = DateTime.now();
    _isRefreshingStream = true;

    final int gen = ++_loadGeneration;
    _isTransitioningTrack = true;
    try {
      final resolved = await OnlineMusicService.resolveFullTrack(song);
      if (_disposed || gen != _loadGeneration) return false;
      if (resolved == null || resolved.audioPath.isEmpty) {
        debugPrint('Stream refresh returned no URL for $key');
        return false;
      }

      // Keep the queue entry's own metadata (favourite flag, artwork already
      // cached on disk) and take only the freshly signed stream URL.
      final refreshed = resolved.copyWith(
        id: song.id,
        title: song.title,
        artist: song.artist,
        album: song.album,
        artworkPath: song.artworkPath ?? resolved.artworkPath,
        isFavorite: song.isFavorite,
        isLocal: song.isLocal,
      );
      if (_currentIndex >= 0 && _currentIndex < _currentQueue.length) {
        _currentQueue[_currentIndex] = refreshed;
      }
      queue.add(_currentQueue.map(_toMediaItem).toList());

      await _loadTrackInternal(
        refreshed,
        generation: gen,
        autoPlay: true,
        startAt: position,
      );
      return true;
    } catch (e) {
      debugPrint('Stream refresh failed for $key: $e');
      return false;
    } finally {
      // A failed refresh must not leave the engine stuck "between tracks",
      // otherwise auto-advance stays blocked for the rest of the session.
      if (gen == _loadGeneration) _isTransitioningTrack = false;
      _isRefreshingStream = false;
    }
  }

  /// Turns the crossfade on or off and sets its length. A crossfade of zero
  /// keeps the instant handover but adds no volume ramp.
  void setCrossfade({bool? enabled, Duration? duration}) {
    if (enabled != null) _crossfadeEnabled = enabled;
    if (duration != null) {
      final ms = duration.inMilliseconds.clamp(0, 12000);
      _crossfadeDuration = Duration(milliseconds: ms);
    }
    // Turning crossfade off during a running blend stops it at once. The song
    // fading in stays audible at the listener's volume.
    if (!_crossfadeEnabled && _crossfading) {
      unawaited(_settleCrossfade());
    }
  }

  bool get crossfadeEnabled => _crossfadeEnabled;
  Duration get crossfadeDuration => _crossfadeDuration;

  /// Arms or clears the sleep timer's "End of song" stop. While armed, the
  /// next song is not prepared or blended in, and playback pauses where the
  /// current song ends.
  Future<void> setPauseAtEndOfTrack(bool value) async {
    if (_pauseAtEndOfTrack == value) return;
    _pauseAtEndOfTrack = value;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;
    _resetIdleSlot();
  }

  /// Pauses where the song ended and puts the player back at the start, so a
  /// later play starts the song again instead of staying stuck at the end.
  Future<void> _stopAfterTrack() async {
    await pause();
    if (_disposed) return;
    try {
      await _player.seek(Duration.zero);
    } catch (_) {}
  }

  /// The queue index a skip would move to, without changing anything. Used to
  /// load the next song into the idle player and to match a prepared song
  /// against the song that should really play next.
  int? get _nextQueueIndex {
    if (_currentQueue.isEmpty) return null;
    if (_repeatMode == AudioServiceRepeatMode.one) return null;
    if (_isShuffle) {
      if (_shuffledIndices.length < 2) return null;
      var pointer = _shufflePointer + 1;
      if (pointer >= _shuffledIndices.length) {
        if (_repeatMode != AudioServiceRepeatMode.all) return null;
        pointer = 0;
      }
      final index = _shuffledIndices[pointer];
      return (index >= 0 && index < _currentQueue.length) ? index : null;
    }
    if (_currentIndex + 1 < _currentQueue.length) return _currentIndex + 1;
    if (_repeatMode == AudioServiceRepeatMode.all) return 0;
    return null;
  }

  /// How long the blend lasts for a track of [trackLength]: never longer than
  /// a third of the song, and off below 300 ms.
  Duration _crossfadeLengthFor(Duration trackLength) {
    return CrossfadePolicy.effectiveLength(
      preferred: _crossfadeDuration,
      trackLength: trackLength,
      enabled: _crossfadeEnabled,
    );
  }

  /// Runs on every position tick: loads the next song early and starts the
  /// blend when the current song is close to its end.
  void _maybePrepareNext(Duration position) {
    if (_disposed ||
        _crossfading ||
        _isTransitioningTrack ||
        _isRefreshingStream) {
      return;
    }
    if (!_twoPlayerSupported) return;
    if (_repeatMode == AudioServiceRepeatMode.one) return;
    if (_pauseAtEndOfTrack) return;

    final song = currentSong;
    final nextIndex = _nextQueueIndex;
    if (song == null || nextIndex == null) return;

    final trackLength = _player.duration ?? song.duration;
    if (trackLength <= Duration.zero) return;

    final remaining = trackLength - position;
    if (remaining <= Duration.zero) return;

    final fadeLength = _crossfadeLengthFor(trackLength);

    if (_preparedReady && _preparedIndex == nextIndex) {
      if (fadeLength > Duration.zero && remaining <= fadeLength) {
        unawaited(_crossfadeToPrepared(fadeLength));
      }
      return;
    }

    if (_preparing || _preparedReady) return;

    // Start the load a few seconds before the blend so a network song is ready
    // in time; a local file loads in milliseconds.
    final lead = fadeLength + const Duration(seconds: 5);
    if (remaining <= lead) {
      unawaited(_prepareNext(nextIndex));
    }
  }

  /// Loads the queue entry at [index] into the idle player, at volume zero.
  Future<void> _prepareNext(int index) async {
    if (_disposed || _crossfading || _preparing) return;
    if (index < 0 || index >= _currentQueue.length) return;

    _preparing = true;
    final int gen = ++_prepareGeneration;
    final slot = _idleSlot;
    try {
      SongModel track = _currentQueue[index];
      if (track.sourceType == AudioSourceType.network &&
          track.id.startsWith('online_') &&
          (track.audioPath.isEmpty ||
              track.audioPath.contains('jiotunepreview.jio.com'))) {
        final resolved = await OnlineMusicService.resolveFullTrack(track);
        if (gen != _prepareGeneration || _disposed) return;
        if (resolved != null) {
          track = resolved;
          if (index < _currentQueue.length) _currentQueue[index] = track;
        }
      }

      final item = _toMediaItem(track);
      final source = _buildAudioSource(track, item);
      if (source == null) return;

      await slot.player.setVolume(0.0);
      await slot.player.setAudioSource(source);
      if (gen != _prepareGeneration || _disposed) return;

      _preparedSong = track;
      _preparedIndex = index;
      _preparedReady = true;
    } catch (e) {
      if (gen == _prepareGeneration) {
        debugPrint('Next track preload failed: $e');
        _preparedReady = false;
      }
    } finally {
      if (gen == _prepareGeneration) _preparing = false;
    }
  }

  /// Starts the prepared song instantly once the current one has finished.
  Future<void> _handOverPrepared() async {
    if (_disposed || _crossfading || !_preparedReady) return;
    final song = _preparedSong;
    final index = _preparedIndex;
    if (song == null || index < 0 || index >= _currentQueue.length) return;

    _crossfading = true;
    _isTransitioningTrack = true;
    final int token = ++_crossfadeToken;
    final outgoing = _player;
    final volume = _targetVolume.clamp(0.0, 1.0);

    // Move the queue and the active player over before the player calls below,
    // so a pause or skip that lands in the middle of them settles on the song
    // that is really taking over.
    _commitTrackSwitch(song, index);
    _slotAIsActive = !_slotAIsActive;
    final incoming = _player;
    try {
      await incoming.setVolume(volume);
      await incoming.seek(Duration.zero);
      if (token != _crossfadeToken || _disposed) return;
      await incoming.play();
    } catch (e) {
      debugPrint('Gapless handover failed: $e');
    }
    if (token != _crossfadeToken || _disposed) return;

    try {
      await outgoing.pause();
      await outgoing.seek(Duration.zero);
      await outgoing.setVolume(volume);
    } catch (e) {
      debugPrint('Gapless handover cleanup failed: $e');
    }

    _crossfading = false;
    await _finishTrackSwitch(volume);
    _isTransitioningTrack = false;
  }

  /// Blends the outgoing song into the prepared one with equal-power curves,
  /// so the total loudness stays steady across the join.
  Future<void> _crossfadeToPrepared(Duration length) async {
    if (_disposed || _crossfading || !_preparedReady) return;
    final song = _preparedSong;
    final index = _preparedIndex;
    if (song == null || index < 0 || index >= _currentQueue.length) return;

    _crossfading = true;
    _isTransitioningTrack = true;
    final int token = ++_crossfadeToken;
    final outgoing = _player;

    // The lock screen, the notification and the active slot move to the new
    // song as the blend starts. If the listener pauses or skips now, settling
    // keeps the song that is actually ramping up.
    _commitTrackSwitch(song, index);
    _slotAIsActive = !_slotAIsActive;
    final incoming = _player;

    try {
      await incoming.setVolume(0.0);
      await incoming.seek(Duration.zero);
      if (token != _crossfadeToken || _disposed) return;
      await incoming.play();
    } catch (e) {
      debugPrint('Crossfade start failed: $e');
    }
    if (token != _crossfadeToken || _disposed) return;

    final steps = (length.inMilliseconds / _fadeTick.inMilliseconds)
        .ceil()
        .clamp(1, 1000);
    final done = Completer<void>();
    _crossfadeDone = done;

    var step = 0;
    _crossfadeTimer = Timer.periodic(_fadeTick, (timer) {
      step++;
      final t = (step / steps).clamp(0.0, 1.0);
      // Read the level every tick so the sleep timer's own fade is followed
      // instead of being overwritten by a level captured at the start.
      final level = _targetVolume.clamp(0.0, 1.0);
      final outGain = math.cos(t * math.pi / 2) * level;
      final inGain = math.sin(t * math.pi / 2) * level;
      unawaited(outgoing.setVolume(outGain));
      unawaited(incoming.setVolume(inGain));
      if (t >= 1.0 || _disposed) {
        timer.cancel();
        _crossfadeTimer = null;
        if (!done.isCompleted) done.complete();
      }
    });

    await done.future;
    if (token != _crossfadeToken || _disposed) return;
    _crossfadeDone = null;

    try {
      await outgoing.pause();
      await outgoing.seek(Duration.zero);
      await outgoing.setVolume(_targetVolume.clamp(0.0, 1.0));
    } catch (e) {
      debugPrint('Crossfade finish failed: $e');
    }

    _crossfading = false;
    await _finishTrackSwitch(_targetVolume.clamp(0.0, 1.0));
    _isTransitioningTrack = false;
  }

  /// Ends a running blend at once. The song that was fading in stays audible
  /// at the listener's level and the old one is stopped. Pause, skip, seek and
  /// queue changes call this first, so both players always agree with the
  /// queue instead of leaving one song half-faded and the other stuck.
  Future<void> _settleCrossfade() async {
    if (!_crossfading) return;
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    final done = _crossfadeDone;
    _crossfadeDone = null;
    if (done != null && !done.isCompleted) done.complete();
    ++_crossfadeToken;
    _crossfading = false;

    final level = _targetVolume.clamp(0.0, 1.0);
    final outgoing = _idleSlot.player;
    try {
      await outgoing.pause();
      await outgoing.seek(Duration.zero);
      await outgoing.setVolume(level);
    } catch (_) {}
    try {
      await _player.setVolume(level);
    } catch (_) {}
    await _finishTrackSwitch(level, playing: _player.playing);
    _isTransitioningTrack = false;
  }

  /// Points the engine, the notification and the queue state at the song that
  /// is taking over.
  void _commitTrackSwitch(SongModel song, int index) {
    _currentIndex = index;
    if (_isShuffle) {
      final pointer = _shuffledIndices.indexOf(index);
      if (pointer >= 0) _shufflePointer = pointer;
    }
    mediaItem.add(_toMediaItem(song));
    playbackState.add(playbackState.value.copyWith(queueIndex: index));
  }

  /// Moves the listeners to the new active player and restores its volume.
  Future<void> _finishTrackSwitch(
    double volume, {
    bool playing = true,
  }) async {
    _listenToPlayerStreams();
    try {
      await _player.setVolume(volume);
    } catch (_) {}
    _lastKnownPosition = Duration.zero;
    playbackState.add(
      playbackState.value.copyWith(
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        queueIndex: _currentIndex,
        processingState: AudioProcessingState.ready,
        playing: playing,
      ),
    );
    _clearPrepared();
  }

  /// Stops a running blend without settling it. Only used when the players are
  /// about to be thrown away or when the queue owners settle it themselves.
  void _cancelCrossfade() {
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    _crossfading = false;
    ++_crossfadeToken;
    final done = _crossfadeDone;
    _crossfadeDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _clearPrepared() {
    _preparedSong = null;
    _preparedIndex = -1;
    _preparedReady = false;
    _preparing = false;
    ++_prepareGeneration;
  }

  /// Drops the prepared song and silences the idle player. Called whenever the
  /// user changes the queue or skips, so no half-started song can leak out.
  void _resetIdleSlot() {
    // A running blend owns both players until it is settled.
    if (_crossfading) return;
    _cancelCrossfade();
    _clearPrepared();
    final idle = _idleSlot.player;
    unawaited(idle.pause().catchError((_) {}));
    unawaited(idle.setVolume(_targetVolume.clamp(0.0, 1.0)).catchError((_) {}));
  }

  AudioSource? _buildAudioSource(SongModel track, MediaItem item) {
    if (track.sourceType == AudioSourceType.asset) {
      return AudioSource.asset(track.audioPath);
    }
    if (track.sourceType == AudioSourceType.file) {
      if (track.audioPath.startsWith('content://')) {
        // Songs saved to the phone's Music/SoundWave folder are owned by
        // Android's media database, so they are played through their URI.
        return AudioSource.uri(Uri.parse(track.audioPath), tag: item);
      }
      if (!kIsWeb && !File(track.audioPath).existsSync()) {
        debugPrint('Offline audio file missing: ${track.audioPath}');
        return null;
      }
      return AudioSource.file(track.audioPath);
    }
    if (track.audioPath.isEmpty) return null;
    return AudioSource.uri(
      Uri.parse(track.audioPath),
      headers: _httpHeaders,
      tag: item,
    );
  }

  bool get hasNext => _currentIndex < _currentQueue.length - 1;
  bool get hasPrevious => _currentIndex > 0;

  MediaItem _toMediaItem(SongModel s) {
    final artUri = resolveArtUri(s.artworkPath);
    return MediaItem(
      id: s.id,
      title: s.title,
      artist: s.artist,
      album: s.album,
      duration: s.duration,
      artUri: artUri,
      artHeaders:
          (artUri != null &&
              (artUri.scheme == 'http' || artUri.scheme == 'https'))
          ? _httpHeaders
          : null,
    );
  }

  Future<void> _safePausePlayer() async {
    _cancelVolumeFade();
    try {
      await _player.pause();
    } catch (_) {}
  }

  void _cancelVolumeFade() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
  }

  /// Sets how slowly the volume rises when playback starts and falls when it
  /// pauses. The fall is a little shorter than the rise so pausing still feels
  /// immediate; [duration] of zero switches the effect off entirely.
  void setFadeDuration(Duration duration) {
    final ms = duration.inMilliseconds.clamp(0, 5000);
    _fadeInDuration = Duration(milliseconds: ms);
    _fadeOutDuration = Duration(milliseconds: (ms * 0.6).round());
  }

  Duration get fadeInDuration => _fadeInDuration;

  /// Ramps the player up from silence to the listener's chosen volume.
  void _startVolumeFadeIn() {
    _cancelVolumeFade();
    final target = _targetVolume.clamp(0.0, 1.0);
    if (target <= _fadeFloor || _disposed || _fadeInDuration == Duration.zero) {
      unawaited(_player.setVolume(target));
      return;
    }
    final steps = (_fadeInDuration.inMilliseconds / _fadeTick.inMilliseconds)
        .ceil();
    var step = 0;
    unawaited(_player.setVolume(0.0));
    _fadeTimer = Timer.periodic(_fadeTick, (timer) {
      step++;
      final progress = step / steps;
      if (progress >= 1.0 || _disposed) {
        timer.cancel();
        _fadeTimer = null;
        unawaited(_player.setVolume(target));
        return;
      }
      // Ease-out curve: quick first lift, gentle arrival at full level.
      final eased = 1.0 - (1.0 - progress) * (1.0 - progress);
      unawaited(_player.setVolume(target * eased));
    });
  }

  /// Lowers the volume to silence, then leaves the player at the listener's
  /// level so the next fade-in starts from the right place.
  Future<void> _fadeOutForPause() async {
    _cancelVolumeFade();
    if (!_player.playing) return;
    final start = _player.volume.clamp(0.0, 1.0);
    if (start <= _fadeFloor || _fadeOutDuration == Duration.zero) return;
    final steps = (_fadeOutDuration.inMilliseconds / _fadeTick.inMilliseconds)
        .ceil();
    final done = Completer<void>();
    var step = 0;
    _fadeTimer = Timer.periodic(_fadeTick, (timer) {
      step++;
      final remaining = 1.0 - (step / steps);
      if (remaining <= 0.0 || _disposed) {
        timer.cancel();
        _fadeTimer = null;
        unawaited(_player.setVolume(0.0));
        if (!done.isCompleted) done.complete();
        return;
      }
      unawaited(_player.setVolume(start * remaining));
    });
    await done.future;
    unawaited(_player.setVolume(_targetVolume.clamp(0.0, 1.0)));
  }

  /// Starts playback from silence and fades up to the chosen volume.
  Future<void> _beginPlaybackWithFadeIn({int? generation}) async {
    try {
      _cancelVolumeFade();
      await _player.setVolume(0.0);
      if (_disposed) return;
      if (generation != null && generation != _loadGeneration) return;
      _startVolumeFadeIn();
      await _player.play();
    } catch (e) {
      if (!_disposed) {
        debugPrint('Error starting playback: $e');
      }
    }
  }

  Future<void> loadQueue(List<SongModel> songs, {int initialIndex = 0}) async {
    if (songs.isEmpty || _disposed) return;

    final int gen = ++_loadGeneration;
    _isTransitioningTrack = true;
    _userPausedDuringLoad = false;
    _wasPlayingBeforeInterruption = false;

    if (_crossfading) await _settleCrossfade();
    if (gen != _loadGeneration || _disposed) return;

    _currentQueue = List.from(songs);
    _currentIndex = initialIndex.clamp(0, _currentQueue.length - 1);
    if (_isShuffle) {
      _resetShuffleIndices();
    }

    // Silence any currently playing audio immediately before async resolution/loading
    await _safePausePlayer();
    if (gen != _loadGeneration || _disposed) return;

    // Update queue media items immediately so lockscreen/notification reflect the new track
    final mediaItems = _currentQueue.map(_toMediaItem).toList();
    queue.add(mediaItems);

    await _loadTrackInternal(
      _currentQueue[_currentIndex],
      generation: gen,
      autoPlay: true,
    );
  }

  Future<void> _loadTrackInternal(
    SongModel song, {
    required int generation,
    bool autoPlay = false,
    Duration? startAt,
  }) async {
    if (generation != _loadGeneration || _disposed) return;

    // Never start a new song on top of a running blend.
    if (_crossfading) await _settleCrossfade();
    if (generation != _loadGeneration || _disposed) return;

    // A new track in the active player makes any prepared song stale.
    _resetIdleSlot();

    SongModel track = song;
    final provisionalMediaItem = _toMediaItem(track);
    mediaItem.add(provisionalMediaItem);

    // Reset notification position/index right away when switching tracks
    playbackState.add(
      playbackState.value.copyWith(
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        queueIndex: _currentIndex,
        processingState: AudioProcessingState.loading,
      ),
    );

    try {
      // Ensure AudioSession attributes are configured BEFORE first ExoPlayer activation
      await _audioSessionReady;
      if (generation != _loadGeneration || _disposed) return;

      // Resolve full-length 320kbps network track only when needed and cancelable
      if (track.sourceType == AudioSourceType.network &&
          track.id.startsWith('online_') &&
          (track.audioPath.isEmpty ||
              track.audioPath.contains('jiotunepreview.jio.com'))) {
        final resolved = await OnlineMusicService.resolveFullTrack(track);
        if (generation != _loadGeneration || _disposed) return;
        if (resolved != null) {
          track = resolved;
          if (_currentIndex >= 0 && _currentIndex < _currentQueue.length) {
            _currentQueue[_currentIndex] = track;
          }
        }
      }

      if (generation != _loadGeneration || _disposed) return;

      final finalMediaItem = _toMediaItem(track);
      mediaItem.add(finalMediaItem);

      final source = _buildAudioSource(track, finalMediaItem);
      if (source == null) {
        // A saved queue can lose its stream URL entirely; resolve it again
        // instead of leaving the song silent.
        if (autoPlay && _canRefreshStream(track)) {
          unawaited(
            _recoverExpiredStream(
              'missing stream URL',
              position: startAt ?? Duration.zero,
            ),
          );
        }
        return;
      }

      // just_audio_web caches the loaded audio source tree by message id and
      // reuses the previous HTMLAudioElement URI. Every setAudioSource call
      // shares that same cached root, so on web a newly selected song was
      // silently ignored and the previous track kept playing. Stopping the
      // player disposes the web platform player (and its cache) so the next
      // source really loads.
      if (kIsWeb) {
        await _player.stop();
        if (generation != _loadGeneration || _disposed) return;
      }

      await _player.setAudioSource(source);
      if (generation != _loadGeneration || _disposed) return;

      // A refreshed or restored track resumes where it stopped instead of
      // starting over from the first second.
      _lastKnownPosition = Duration.zero;
      if (startAt != null && startAt > Duration.zero) {
        try {
          await _player.seek(startAt);
        } catch (_) {
          // A source that cannot seek simply starts from the beginning.
        }
        if (generation != _loadGeneration || _disposed) return;
      }

      // Re-apply the persisted platform equalizer to the freshly loaded source.
      await _restoreEqualizer();
      if (generation != _loadGeneration || _disposed) return;

      _isTransitioningTrack = false;

      if (autoPlay && !_userPausedDuringLoad) {
        unawaited(_beginPlaybackWithFadeIn(generation: generation));
      }
    } on PlayerInterruptedException {
      // Expected whenever user skips rapidly to a newer song.
    } catch (e) {
      if (generation == _loadGeneration && !_disposed) {
        debugPrint('Error loading audio track: $e');
        // A restored queue keeps the CDN URL it was saved with, so an expired
        // link fails right here. Resolve the song again and keep playing.
        if (autoPlay && _canRefreshStream(track)) {
          unawaited(
            _recoverExpiredStream(e, position: startAt ?? Duration.zero),
          );
        }
      }
    } finally {
      if (generation == _loadGeneration) {
        _isTransitioningTrack = false;
      }
    }
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    _userPausedDuringLoad = false;
    await _audioSessionReady;
    if (_disposed || _userPausedDuringLoad) return;
    // Already running: a second fade-in here would dip the volume.
    if (_player.playing) return;
    unawaited(_beginPlaybackWithFadeIn());
  }

  @override
  Future<void> pause() async {
    if (_disposed) return;
    _wasPlayingBeforeInterruption = false;
    _userPausedDuringLoad = true;
    // A pause in the middle of a blend keeps the song that is fading in and
    // drops the one that was fading out, so what you resume is what you saw.
    if (_crossfading) await _settleCrossfade();
    if (_disposed || !_userPausedDuringLoad) return;
    _resetIdleSlot();
    try {
      await _fadeOutForPause();
      await _player.pause();
    } catch (e) {
      debugPrint('Pause error: $e');
    }
  }

  @override
  Future<void> stop() async {
    ++_loadGeneration;
    _isTransitioningTrack = false;
    _wasPlayingBeforeInterruption = false;
    _userPausedDuringLoad = true;
    if (_crossfading) await _settleCrossfade();
    _cancelVolumeFade();
    _resetIdleSlot();
    try {
      await _player.stop();
    } catch (e) {
      debugPrint('Stop error: $e');
    }
    await super.stop();
  }

  @override
  Future<void> onNotificationDeleted() => stop();

  @override
  Future<void> onTaskRemoved() async {
    if (stopWhenTaskRemoved || !_player.playing) {
      await stop();
    }
    await super.onTaskRemoved();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed) return;
    if (_crossfading) await _settleCrossfade();
    return _player.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (_currentQueue.isEmpty || _disposed) return;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;
    if (_isShuffle) {
      _extendShuffleIndices();
      if (_shuffledIndices.length < 2) return;
      if (_shufflePointer + 1 >= _shuffledIndices.length) {
        // Every song has been played once: stop unless repeat is on.
        if (_repeatMode == AudioServiceRepeatMode.none) return;
        _shufflePointer = 0;
      } else {
        _shufflePointer++;
      }
      final nextIndex = _shuffledIndices[_shufflePointer];
      await skipToQueueItem(nextIndex);
    } else if (hasNext) {
      await skipToQueueItem(_currentIndex + 1);
    } else if (_repeatMode == AudioServiceRepeatMode.all) {
      await skipToQueueItem(0);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_currentQueue.isEmpty || _disposed) return;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;
    if (_player.position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (_isShuffle) {
      _extendShuffleIndices();
      _shufflePointer =
          (_shufflePointer - 1 + _shuffledIndices.length) %
          _shuffledIndices.length;
      final prevIndex = _shuffledIndices[_shufflePointer];
      await skipToQueueItem(prevIndex);
    } else if (hasPrevious) {
      await skipToQueueItem(_currentIndex - 1);
    } else if (_repeatMode == AudioServiceRepeatMode.all) {
      await skipToQueueItem(_currentQueue.length - 1);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _currentQueue.length || _disposed) return;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;
    final int gen = ++_loadGeneration;
    _isTransitioningTrack = true;
    _userPausedDuringLoad = false;
    _wasPlayingBeforeInterruption = false;
    _currentIndex = index;

    await _safePausePlayer();
    if (gen != _loadGeneration || _disposed) return;

    await _loadTrackInternal(
      _currentQueue[_currentIndex],
      generation: gen,
      autoPlay: true,
    );
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    if (_crossfading) await _settleCrossfade();
    _repeatMode = repeatMode;
    _resetIdleSlot();
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    if (_crossfading) await _settleCrossfade();
    _isShuffle = shuffleMode == AudioServiceShuffleMode.all;
    _resetIdleSlot();
    if (_isShuffle) {
      _resetShuffleIndices();
    }
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
  }

  Future<void> toggleShuffle() async {
    final next = !_isShuffle;
    await setShuffleMode(
      next ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
  }

  Future<void> cycleRepeatMode() async {
    AudioServiceRepeatMode nextMode;
    switch (_repeatMode) {
      case AudioServiceRepeatMode.none:
        nextMode = AudioServiceRepeatMode.all;
        break;
      case AudioServiceRepeatMode.all:
        nextMode = AudioServiceRepeatMode.one;
        break;
      case AudioServiceRepeatMode.one:
      default:
        nextMode = AudioServiceRepeatMode.none;
        break;
    }
    await setRepeatMode(nextMode);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (_disposed) return;
    final clamped = speed.clamp(0.5, 2.5);
    await _player.setSpeed(clamped);
    playbackState.add(playbackState.value.copyWith(speed: clamped));
  }

  Future<void> setPlaybackVolume(double volume) async {
    if (_disposed) return;
    _targetVolume = volume.clamp(0.0, 1.0);
    _cancelVolumeFade();
    await _player.setVolume(_targetVolume);
  }

  Future<void> updateSongQueue(
    List<SongModel> newQueue, {
    int? newIndex,
  }) async {
    if (_disposed) return;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;
    _currentQueue = List.from(newQueue);
    if (newIndex != null) {
      _currentIndex = newIndex.clamp(
        0,
        _currentQueue.isNotEmpty ? _currentQueue.length - 1 : 0,
      );
    }
    if (_isShuffle) {
      _extendShuffleIndices();
    }
    _resetIdleSlot();
    final mediaItems = _currentQueue.map(_toMediaItem).toList();
    queue.add(mediaItems);
    playbackState.add(playbackState.value.copyWith(queueIndex: _currentIndex));
  }

  Future<void> removeFromQueue(int index) async {
    if (_disposed || index < 0 || index >= _currentQueue.length) return;
    if (_currentQueue.length <= 1) return;
    if (_crossfading) await _settleCrossfade();
    if (_disposed) return;

    final wasPlayingThis = index == _currentIndex;
    _currentQueue.removeAt(index);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (_currentIndex >= _currentQueue.length) {
      _currentIndex = _currentQueue.length - 1;
    }

    final mediaItems = _currentQueue.map(_toMediaItem).toList();
    queue.add(mediaItems);
    playbackState.add(playbackState.value.copyWith(queueIndex: _currentIndex));

    if (wasPlayingThis && _currentQueue.isNotEmpty) {
      await skipToQueueItem(_currentIndex);
    }
  }

  Future<void> clearUpcomingQueue() async {
    if (_disposed || _currentQueue.isEmpty) return;
    final current = currentSong;
    if (current == null) return;
    if (_crossfading) await _settleCrossfade();
    _resetIdleSlot();
    _currentQueue = [current];
    _currentIndex = 0;
    final mediaItems = _currentQueue.map(_toMediaItem).toList();
    queue.add(mediaItems);
    playbackState.add(playbackState.value.copyWith(queueIndex: 0));
  }

  // ---------------------------------------------------------------------------
  // Platform Equalizer Engine
  // ---------------------------------------------------------------------------

  /// Updates the persisted equalizer settings and applies them to the audio
  /// engine immediately (Android: AndroidEqualizer + BassBoost + Virtualizer).
  Future<void> updateEqualizer({
    bool? enabled,
    List<double>? bandGains,
    double? bassBoost,
    double? virtualizer,
  }) async {
    if (enabled != null) _lastEqEnabled = enabled;
    if (bandGains != null && bandGains.length == 5) {
      _lastEqGains = List<double>.from(bandGains);
    }
    if (bassBoost != null) _lastBassBoost = bassBoost;
    if (virtualizer != null) _lastVirtualizer = virtualizer;
    await _restoreEqualizer();
  }

  bool get isEqualizerEnabled => _lastEqEnabled;

  /// Applies the current stored equalizer to the live player. On non-Android
  /// platforms (or when the platform effect is unsupported) it is a no-op.
  Future<void> _restoreEqualizer() async {
    if (_disposed || !_androidEffectsSupported) return;

    // Both players get the same curve: either of them can be the audible one
    // after a crossfade, so switching songs must not lose the sound shape.
    await _applyEqualizer(_slotA);
    await _applyEqualizer(_slotB);
  }

  Future<void> _applyEqualizer(_PlayerSlot slot) async {
    if (_disposed) return;
    try {
      // Effects are part of the player's AudioPipeline and default to disabled.
      // Enable both so they are heard; if the user turned the EQ off, bypass them.
      final enableEffects = _lastEqEnabled && !_batterySaver;
      await slot.equalizer.setEnabled(enableEffects);
      await slot.loudness.setEnabled(enableEffects);
      if (!enableEffects) return;

      // Effective band gains: preset curve + dynamic bass-boost emphasis on the low bands (60Hz & 230Hz)
      final gains = List<double>.from(_lastEqGains);
      gains[0] = (gains[0] + _lastBassBoost * 5.0).clamp(-12.0, 12.0);
      gains[1] = (gains[1] + _lastBassBoost * 3.0).clamp(-12.0, 12.0);

      // Timeout guarded in case parameters completer is waiting on native ExoPlayer audio session
      final params = await slot.equalizer.parameters.timeout(
        const Duration(milliseconds: 400),
      );
      final count = params.bands.length < gains.length
          ? params.bands.length
          : gains.length;
      for (int i = 0; i < count; i++) {
        await params.bands[i].setGain(gains[i]);
      }

      // Virtualizer -> dynamic presence and loudness boost
      await slot.loudness.setTargetGain(
        (_lastVirtualizer * 3.5).clamp(0.0, 5.0),
      );
    } catch (e) {
      debugPrint('Equalizer apply status: $e');
    }
  }
}

/// One just_audio player together with its own platform effects.
class _PlayerSlot {
  _PlayerSlot({
    required this.player,
    required this.equalizer,
    required this.loudness,
  });

  final AudioPlayer player;
  final AndroidEqualizer equalizer;
  final AndroidLoudnessEnhancer loudness;
}

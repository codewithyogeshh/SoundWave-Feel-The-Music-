/// Shared crossfade rules so the player engine and the settings UI agree on
/// how long a blend will really last for a given song.
class CrossfadePolicy {
  const CrossfadePolicy._();

  /// Songs shorter than this never blend; they use the instant handover.
  static const Duration minimumTrackLength = Duration(seconds: 30);

  /// A blend shorter than this is too abrupt, so it is skipped.
  static const Duration minimumBlendLength = Duration(milliseconds: 300);

  /// The blend length the player will use for a track of [trackLength].
  ///
  /// Returns [Duration.zero] when crossfade is off, the song is too short, or
  /// the preferred length is zero. Otherwise the blend is capped at a third of
  /// the song so a short track never gets cut early.
  static Duration effectiveLength({
    required Duration preferred,
    required Duration trackLength,
    bool enabled = true,
  }) {
    if (!enabled) return Duration.zero;
    if (preferred <= Duration.zero) return Duration.zero;
    if (trackLength < minimumTrackLength) return Duration.zero;

    var ms = preferred.inMilliseconds;
    final cap = trackLength.inMilliseconds ~/ 3;
    if (ms > cap) ms = cap;
    if (ms < minimumBlendLength.inMilliseconds) return Duration.zero;
    return Duration(milliseconds: ms);
  }

  /// True when the song is long enough to blend, but the chosen length is
  /// shortened so the blend fits inside the track.
  static bool isShortened({
    required Duration preferred,
    required Duration trackLength,
    bool enabled = true,
  }) {
    final effective = effectiveLength(
      preferred: preferred,
      trackLength: trackLength,
      enabled: enabled,
    );
    return effective > Duration.zero && effective < preferred;
  }
}

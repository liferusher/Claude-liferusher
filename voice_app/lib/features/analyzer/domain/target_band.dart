/// Temporary pitch-target presets until onboarding (milestone 3) lets the
/// user set their own range. Values are commonly cited guide ranges.
enum TargetBand {
  higher(165, 255, 5500),
  middle(145, 175, 5500),
  lower(85, 155, 5000),
  off(null, null, 5500);

  const TargetBand(this.lowHz, this.highHz, this.maxFormantHz);

  final double? lowHz;
  final double? highHz;

  /// Formant search ceiling (Praat convention): smaller-tract targets 5500,
  /// larger-tract targets 5000.
  final double maxFormantHz;

  bool get hasRange => lowHz != null && highHz != null;
}

enum BandPosition { below, inside, above }

BandPosition? positionIn(TargetBand band, double hz) {
  if (!band.hasRange || hz <= 0) return null;
  if (hz < band.lowHz!) return BandPosition.below;
  if (hz > band.highHz!) return BandPosition.above;
  return BandPosition.inside;
}

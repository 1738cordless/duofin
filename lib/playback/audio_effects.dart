import 'dart:math' as math;

/// Safe user-facing audio boost ceiling. The player's own gain may not exceed
/// 150% of the current output level (about +3.5 dB over full scale) so boosted
/// playback stays comfortable for ears, speakers and headphones.
const int maxVolumeBoostLevel = 5;
const int maxVolumeBoostPercent = 150;
const double maxVolumeBoostFactor = 1.5;

/// One step is ten percent of output gain: level 0 is 100%, level 5 is 150%.
double volumeBoostFactorForLevel(int level) =>
    1.0 + level.clamp(0, maxVolumeBoostLevel) * 0.1;

/// The actual output as a factor of the system volume, capped at 150%.
double boostedOutputFactor(double systemVolume, int level) {
  final base = systemVolume.clamp(0.0, 1.0).toDouble();
  return (base * volumeBoostFactorForLevel(level)).clamp(
    0.0,
    maxVolumeBoostFactor,
  );
}

int volumeBoostPercentForLevel(int level) =>
    100 + level.clamp(0, maxVolumeBoostLevel) * 10;

int volumeBoostLevelForPercent(num percent) =>
    ((percent - 100) / 10).round().clamp(0, maxVolumeBoostLevel);

/// Gain in Android LoudnessEnhancer's millibel unit (1 mB = 0.01 dB).
int volumeBoostMillibelsForLevel(int level) {
  final factor = volumeBoostFactorForLevel(level);
  return (2000.0 * math.log(factor) / math.ln10).round();
}

/// Named equalizer profiles shared by the Dart UI and the native audio
/// pipelines. IDs are stable storage keys.
enum AudioEqualizerPreset {
  off('off'),
  bass('bass'),
  vocal('vocal'),
  movie('movie'),
  night('night'),
  rock('rock'),
  jazz('jazz'),
  classical('classical'),
  podcast('podcast');

  const AudioEqualizerPreset(this.id);

  final String id;

  static AudioEqualizerPreset fromId(String? id) {
    final normalized = (id ?? '').trim().toLowerCase();
    for (final preset in values) {
      if (preset.id == normalized) return preset;
    }
    return AudioEqualizerPreset.off;
  }
}

/// Ten-band center frequencies (Hz) used for the preset curves.
const List<double> equalizerBandFrequencies = [
  31,
  62,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];

/// Gain in dB for each [equalizerBandFrequencies] band. Kept modest (never
/// more than +4.5 dB) to improve clarity without heavy clipping or harshness.
const Map<AudioEqualizerPreset, List<double>> equalizerCurvesDb = {
  AudioEqualizerPreset.off: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  AudioEqualizerPreset.bass: [4.5, 4, 3, 1.5, 0, 0, 0, 0, 0, 0],
  AudioEqualizerPreset.vocal: [-1, -1, 0, 1.5, 3.5, 3.5, 2.5, 1.5, 1, 0],
  AudioEqualizerPreset.movie: [2.5, 2.5, 1.5, 1, 0, 1, 1.5, 2.5, 3.5, 2.5],
  AudioEqualizerPreset.night: [-2.5, -2, -1, 0, 1.5, 2.5, 2.5, 1.5, 0, -1],
  AudioEqualizerPreset.rock: [4, 3.5, 2, 0, -1, 0, 1.5, 3, 4, 3],
  AudioEqualizerPreset.jazz: [2.5, 2, 1, 1.5, -1, -1, 1, 1.5, 2.5, 2.5],
  AudioEqualizerPreset.classical: [3.5, 2.5, 1.5, 1, 0, -1, -1, -1.5, -2.5, -2.5],
  AudioEqualizerPreset.podcast: [-2.5, -2.5, -1.5, 0, 2.5, 3.5, 3.5, 2.5, 1, 0],
};

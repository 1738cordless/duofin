import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/playback/audio_effects.dart';

void main() {
  group('volume boost safety', () {
    test('levels span 100% to 150% in ten percent steps', () {
      expect(maxVolumeBoostLevel, 5);
      expect(volumeBoostPercentForLevel(0), 100);
      expect(volumeBoostPercentForLevel(1), 110);
      expect(volumeBoostPercentForLevel(5), 150);
      expect(volumeBoostPercentForLevel(99), 150);
      expect(volumeBoostPercentForLevel(-4), 100);
    });

    test('gain factor never exceeds the safe 150% ceiling', () {
      expect(volumeBoostFactorForLevel(0), 1.0);
      expect(volumeBoostFactorForLevel(1), closeTo(1.1, 1e-9));
      expect(volumeBoostFactorForLevel(5), closeTo(1.5, 1e-9));
      expect(volumeBoostFactorForLevel(25), closeTo(1.5, 1e-9));
      expect(maxVolumeBoostFactor, 1.5);
    });

    test('output factor is capped at 150% even if inputs overflow', () {
      expect(boostedOutputFactor(1.0, 5), closeTo(1.5, 1e-9));
      expect(boostedOutputFactor(1.0, 50), closeTo(1.5, 1e-9));
      expect(boostedOutputFactor(0.8, 5), closeTo(1.2, 1e-9));
      expect(boostedOutputFactor(2.0, 5), closeTo(1.5, 1e-9));
      expect(boostedOutputFactor(-1.0, 5), 0.0);
    });

    test('millibel gain matches +3.52 dB at 150%', () {
      expect(volumeBoostMillibelsForLevel(0), 0);
      expect(volumeBoostMillibelsForLevel(5), 352);
      expect(
        volumeBoostMillibelsForLevel(5),
        lessThanOrEqualTo((2000 * 0.176091259).round() + 1),
      );
    });

    test('percent rounds back to the nearest valid level', () {
      expect(volumeBoostLevelForPercent(100), 0);
      expect(volumeBoostLevelForPercent(126), 3);
      expect(volumeBoostLevelForPercent(150), 5);
      expect(volumeBoostLevelForPercent(999), 5);
      expect(volumeBoostLevelForPercent(0), 0);
    });
  });

  group('equalizer presets', () {
    test('has flat plus a useful set of named profiles', () {
      expect(
        AudioEqualizerPreset.values.map((p) => p.id),
        containsAll(<String>[
          'off',
          'bass',
          'vocal',
          'movie',
          'night',
          'rock',
          'jazz',
          'classical',
          'podcast',
        ]),
      );
      expect(AudioEqualizerPreset.fromId('BASS'), AudioEqualizerPreset.bass);
      expect(AudioEqualizerPreset.fromId('nope'), AudioEqualizerPreset.off);
      expect(AudioEqualizerPreset.fromId(null), AudioEqualizerPreset.off);
    });

    test('every preset has a ten band curve with safe gains', () {
      expect(equalizerBandFrequencies.length, 10);
      for (final preset in AudioEqualizerPreset.values) {
        final curve = equalizerCurvesDb[preset];
        expect(curve, isNotNull, reason: 'missing curve for ${preset.id}');
        expect(curve!.length, equalizerBandFrequencies.length);
        for (final gain in curve) {
          expect(gain, lessThanOrEqualTo(4.5));
          expect(gain, greaterThanOrEqualTo(-4.5));
        }
      }
      expect(
        equalizerCurvesDb[AudioEqualizerPreset.off]!.every((g) => g == 0),
        isTrue,
      );
    });

    test('bass preset lifts lows and leaves air untouched', () {
      final bass = equalizerCurvesDb[AudioEqualizerPreset.bass]!;
      expect(bass.first, greaterThan(0));
      expect(bass.last, 0);
    });
  });
}

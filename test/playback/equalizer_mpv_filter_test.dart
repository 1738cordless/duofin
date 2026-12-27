import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/playback/audio_effects.dart';
import 'package:moonfin/playback/media_kit_player_backend.dart';

void main() {
  test('desktop mpv filter is built from the shared band curves', () {
    expect(MediaKitPlayerBackend.equalizerMpvFilter(AudioEqualizerPreset.off), isNull);

    final bass = MediaKitPlayerBackend.equalizerMpvFilter(AudioEqualizerPreset.bass);
    expect(bass, isNotNull);
    expect(bass, startsWith('lavfi=['));
    expect(bass, endsWith(']'));
    expect(bass, contains('equalizer=f=31:t=q:w=1.0:g=4.5'));
    expect(bass, contains('equalizer=f=250:t=q:w=1.0:g=1.5'));
    // Bass leaves the air bands flat, so they are omitted.
    expect(bass, isNot(contains('f=8000')));
    expect(bass, isNot(contains(' ')));

    final movie = MediaKitPlayerBackend.equalizerMpvFilter(
      AudioEqualizerPreset.movie,
    );
    expect(movie, contains('equalizer=f=16000:t=q:w=1.0:g=2.5'));
  });

  test('every non-flat preset produces a usable mpv chain', () {
    for (final preset in AudioEqualizerPreset.values) {
      final filter = MediaKitPlayerBackend.equalizerMpvFilter(preset);
      if (preset == AudioEqualizerPreset.off) {
        expect(filter, isNull, reason: preset.id);
        continue;
      }
      expect(filter, isNotNull, reason: preset.id);
      expect(filter, contains('equalizer=f='), reason: preset.id);
      final gains = RegExp(r'g=(-?[0-9.]+)')
          .allMatches(filter!)
          .map((m) => double.parse(m.group(1)!))
          .toList();
      expect(gains, isNotEmpty, reason: preset.id);
      for (final gain in gains) {
        expect(gain, lessThanOrEqualTo(4.5), reason: preset.id);
        expect(gain, greaterThanOrEqualTo(-4.5), reason: preset.id);
      }
    }
  });
}

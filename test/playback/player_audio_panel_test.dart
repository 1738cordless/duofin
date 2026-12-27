import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/playback/audio_effects.dart';
import 'package:moonfin/ui/widgets/playback/player_audio_panel.dart';

void main() {
  Future<List<int>> pumpPanel(
    WidgetTester tester, {
    int boost = 0,
    AudioEqualizerPreset preset = AudioEqualizerPreset.off,
    bool boostSupported = true,
    List<AudioEqualizerPreset>? presets,
  }) async {
    final boostChanges = <int>[];
    await tester.binding.setSurfaceSize(const Size(820, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          backgroundColor: Colors.black,
          body: PlayerAudioPanel(
            initialBoostLevel: boost,
            initialPreset: preset,
            boostSupported: boostSupported,
            desktopVolumeMode: false,
            onBoostLevelChanged: boostChanges.add,
            onEqualizerChanged: (p) => presets?.add(p),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return boostChanges;
  }

  testWidgets('controller navigates boost chips and applies the selection', (
    tester,
  ) async {
    final changes = await pumpPanel(tester);

    // The selected 100% chip starts focused.
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      isNot(contains('overlay')),
    );
    expect(find.text('Volume Boost'), findsOneWidget);
    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('150%'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pumpAndSettle();
    expect(changes, [1]);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));

    // Move once more to 120% and use Enter.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(changes, [1, 2]);
  });

  testWidgets('controller reaches and changes the equalizer preset', (
    tester,
  ) async {
    final presets = <AudioEqualizerPreset>[];
    await pumpPanel(tester, presets: presets);

    // Down from the boost chips moves into the equalizer section; right
    // steps off the already-selected Flat chip, then Select applies it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(presets, isNotEmpty);
    expect(presets.last, isNot(AudioEqualizerPreset.off));

    // Tapping a named preset works for touch and mouse too.
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    expect(presets.last, AudioEqualizerPreset.rock);
  });

  testWidgets('unsupported devices explain why boost is unavailable', (
    tester,
  ) async {
    await pumpPanel(tester, boostSupported: false);
    expect(find.textContaining('Volume boost is available'), findsOneWidget);
    expect(find.text('150%'), findsNothing);
  });
}

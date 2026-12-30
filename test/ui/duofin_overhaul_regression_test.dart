import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/detail/modern/modern_landscape_layout.dart';
import 'package:moonfin/ui/screens/detail/modern/widgets/details_tab_bar.dart';
import 'package:moonfin/ui/screens/detail/modern/widgets/season_card.dart';
import 'package:moonfin/ui/screens/detail/spotlight/spotlight_landscape_layout.dart';
import 'package:moonfin/ui/screens/playback/osd_buttons.dart';
import 'package:moonfin/ui/screens/settings/live_preview/settings_live_preview.dart';
import 'package:moonfin/ui/theme/app_theme.dart';
import 'package:moonfin/ui/widgets/focus/dpad_list_tile.dart';
import 'package:moonfin/ui/widgets/settings/settings_preview_scope.dart';
import 'package:moonfin/util/focus/dpad_keys.dart';
import 'package:moonfin/util/focus/gamepad/gamepad_key_synthesizer.dart';
import 'package:moonfin/util/focus/input_mode_tracker.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('SeasonCard isNextUp does not paint a static focusBorder outline', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SeasonCard(
                title: 'Season 1',
                subtitle: '10 Episodes',
                imageUrl: null,
                isFallbackImage: true,
                landscape: false,
                isNextUp: true,
                onTap: () {},
              ),
              SeasonCard(
                title: 'Season 2',
                subtitle: '10 Episodes',
                imageUrl: null,
                isFallbackImage: true,
                landscape: false,
                isNextUp: false,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final containers = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(SeasonCard).first,
        matching: find.byType(Container),
      ),
    );
    // No unfocused Container inside the isNextUp SeasonCard should draw the
    // thick accent focus border.
    for (final c in containers) {
      final dec = c.decoration;
      if (dec is BoxDecoration && dec.border is Border) {
        final border = dec.border! as Border;
        expect(border.top.width, lessThan(1.5));
      }
    }
  });

  testWidgets('GamepadKeySynthesizer maps extended playback buttons cleanly', (
    tester,
  ) async {
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.leftBumper),
      LogicalKeyboardKey.gameButtonLeft1,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.rightBumper),
      LogicalKeyboardKey.gameButtonRight1,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.leftTrigger),
      LogicalKeyboardKey.gameButtonLeft2,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.rightTrigger),
      LogicalKeyboardKey.gameButtonRight2,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.buttonY),
      LogicalKeyboardKey.gameButtonY,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.start),
      LogicalKeyboardKey.gameButtonStart,
    );
    expect(
      GamepadKeySynthesizer.logicalKeyFor(GamepadNavKey.view),
      LogicalKeyboardKey.gameButtonSelect,
    );
    expect(LogicalKeyboardKey.gameButtonA.isSelectKey, isTrue);
    expect(LogicalKeyboardKey.gameButtonB.isBackKey, isTrue);
    expect(LogicalKeyboardKey.gameButtonRight1.isRightBumper, isTrue);
    expect(LogicalKeyboardKey.gameButtonLeft1.isLeftBumper, isTrue);
  });

  testWidgets('compact 4:3 osdRowButtonSize and osdCenterTransport fit tightly', (
    tester,
  ) async {
    final compact = osdRowButtonSize(landscape: true, compact: true);
    final wide = osdRowButtonSize(landscape: true, compact: false);
    expect(compact.extent, lessThan(wide.extent));
    expect(compact.icon, lessThan(wide.icon));

    await tester.binding.setSurfaceSize(const Size(640, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: Center(
              child: osdCenterTransport(
                1.0,
                compact: true,
                (btn, iconSize, extent) => SizedBox(
                  width: extent,
                  height: extent,
                  child: Icon(Icons.play_arrow, size: iconSize),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('DpadListTile responds to gameButtonA in controller mode', (
    tester,
  ) async {
    var tapped = 0;
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: InputModeTracker(
          child: Scaffold(
            body: DpadListTile(
              focusNode: focusNode,
              title: const Text('Appearance Option'),
              onTap: () => tapped++,
            ),
          ),
        ),
      ),
    );

    focusNode.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets(
    '4:3 SettingsPreviewScenes and compact inspector fit cleanly with controller',
    (tester) async {
      final controller = SettingsPreviewController();
      addTearDown(controller.dispose);
      final scenesFocus = FocusNode();
      addTearDown(scenesFocus.dispose);

      controller.focus(
        const SettingsPreviewEntry(
          title: 'Theme',
          description: 'Preview live appearance styles on 4:3 displays.',
          prefKey: 'app_theme',
        ),
      );

      await tester.binding.setSurfaceSize(const Size(640, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: SettingsPreviewScope(
              controller: controller,
              child: SizedBox(
                width: 310,
                height: 400,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsPreviewScenes(
                      controller: controller,
                      focusNode: scenesFocus,
                    ),
                    const SizedBox(height: 10),
                    const SettingsPreviewInspector(compact: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(controller.scene, SettingsPreviewScene.home);

      scenesFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(controller.scene, SettingsPreviewScene.details);
    },
  );

  test('AppTheme keeps Material fallback focusColor transparent', () {
    final theme = AppTheme.buildTheme(ThemeRegistry.active);
    expect(theme.focusColor, Colors.transparent);
  });

  testWidgets(
    'ModernLandscapeLayout and SpotlightLandscapeLayout fit 640x480 4:3 without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = GetIt.instance<UserPreferences>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernLandscapeLayout(
              backdrop: const SizedBox.shrink(),
              hero: const SizedBox(height: 120, child: Text('Hero')),
              upNext: const SizedBox(height: 90, child: Text('Up Next')),
              tabBar: null,
              tabContent: const SizedBox(height: 100, child: Text('Content')),
              topInset: 24,
              isBoxSet: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpotlightLandscapeLayout(
              backdrop: const SizedBox.shrink(),
              hero: const SizedBox(height: 120, child: Text('Spotlight Hero')),
              cards: const SizedBox(height: 100, child: Text('Cards')),
              topInset: 24,
              prefs: prefs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('DetailsTabBar activates tabs with gameButtonA', (tester) async {
    int selected = 0;
    final nodes = [FocusNode(), FocusNode()];
    addTearDown(() {
      for (final n in nodes) {
        n.dispose();
      }
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DetailsTabBar(
            labels: const ['Seasons', 'Cast'],
            selectedIndex: 0,
            onSelect: (index) => selected = index,
            focusNodeFor: (index) => nodes[index],
          ),
        ),
      ),
    );

    nodes[0].requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pump();
    expect(selected, 1);
  });
}

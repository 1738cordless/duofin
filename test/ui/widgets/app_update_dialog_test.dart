import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/app_update_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/app_update_banner.dart';
import 'package:moonfin/ui/widgets/app_update_dialog.dart';

void main() {
  final sampleUpdate = DesktopUpdateInfo(
    version: 'v0.3.0',
    currentVersion: '0.2.0',
    downloadUri: Uri.parse('https://example.invalid/DuoFin.0.3.apk'),
    releaseNotesUrl: 'https://example.invalid/releases/v0.3.0',
    releaseNotes: '''
## DuoFin 0.3.0
- **Native Package Installer** for clean Android updates
- **Exclusive Fullscreen** hiding the Android status bar
- Clean controller-navigable update prompt
''',
  );

  test('extractUpdateHighlights strips markdown headings and bullets', () {
    final lines = extractUpdateHighlights(sampleUpdate.releaseNotes);
    expect(lines, [
      'Native Package Installer for clean Android updates',
      'Exclusive Fullscreen hiding the Android status bar',
      'Clean controller-navigable update prompt',
    ]);
  });

  testWidgets('clean update prompt fits 4:3 handheld viewport and activates with controller A', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    DesktopUpdateInfo? downloaded;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showAppUpdateDialog(
                  context,
                  sampleUpdate,
                  onDownload: (_, u) async {
                    downloaded = u;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('v0.2.0'), findsOneWidget);
    expect(find.textContaining('v0.3.0'), findsOneWidget);
    expect(
      find.textContaining('Native Package Installer'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // Primary Download action is autofocused and activates on Gamepad A.
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pumpAndSettle();
    expect(downloaded?.version, 'v0.3.0');
  });

  testWidgets('AppUpdateBanner autoPrompt opens the update prompt cleanly', (
    tester,
  ) async {
    DesktopUpdateInfo? prompted;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AppUpdateBanner(
            autoPrompt: true,
            checkForUpdate: () async => sampleUpdate,
            presentPrompt: (_, u) async {
              prompted = u;
            },
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pumpAndSettle();
    expect(prompted?.version, 'v0.3.0');
  });
}

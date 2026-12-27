import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/data/models/aggregated_library.dart';
import 'package:moonfin/data/repositories/user_views_repository.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/media_card.dart';
import 'package:moonfin/ui/widgets/nav_styles/mosaic_nav.dart';
import 'package:moonfin/ui/widgets/nav_styles/reel_nav.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/focus/input_mode_tracker.dart';
import 'package:moonfin/util/game_library.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUserRepository extends Fake implements UserRepository {
  @override
  User? get currentUser => null;

  @override
  Stream<User?> get currentUserStream => const Stream.empty();
}

class _FakeUserViewsRepository extends ChangeNotifier
    implements UserViewsRepository {
  @override
  Future<List<AggregatedLibrary>> getUserViews() async => const [
    AggregatedLibrary(
      id: 'movies',
      name: 'Movies',
      collectionType: 'movies',
      serverId: 's1',
    ),
    AggregatedLibrary(
      id: 'shows',
      name: 'TV Shows',
      collectionType: 'tvshows',
      serverId: 's1',
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePluginSyncService extends ChangeNotifier
    implements PluginSyncService {
  @override
  bool get seerrAvailable => false;

  @override
  bool get seerrEntryAvailable => false;

  @override
  bool get calendarAvailable => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSessionRepository extends Fake implements SessionRepository {
  @override
  String? get activeUserId => null;
}

class _FakeGameLibraryRegistry extends Fake implements GameLibraryRegistry {
  @override
  bool get loaded => false;

  @override
  Future<void> refresh() async {}
}

class _FakePlaybackManager extends Fake implements PlaybackManager {
  @override
  final PlayerState state = PlayerState();

  @override
  final QueueService queueService = QueueService();
}

class _FakeClientFactory extends Fake implements MediaServerClientFactory {}

void main() {
  late UserPreferences prefs;

  setUp(() async {
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final sessionRepo = _FakeSessionRepository();
    prefs = UserPreferences(store);
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);
    GetIt.instance.registerSingleton<SeerrPreferences>(
      SeerrPreferences(store, sessionRepo),
    );
    GetIt.instance.registerSingleton<UserRepository>(_FakeUserRepository());
    GetIt.instance.registerSingleton<UserViewsRepository>(
      _FakeUserViewsRepository(),
    );
    GetIt.instance.registerSingleton<PluginSyncService>(
      _FakePluginSyncService(),
    );
    GetIt.instance.registerSingleton<SessionRepository>(sessionRepo);
    GetIt.instance.registerSingleton<GameLibraryRegistry>(
      _FakeGameLibraryRegistry(),
    );
    GetIt.instance.registerSingleton<PlaybackManager>(_FakePlaybackManager());
    GetIt.instance.registerSingleton<MediaServerClientFactory>(
      _FakeClientFactory(),
    );
    NavigationLayout.focusNavbarNotifier.value = null;
    NavigationLayout.returnFromNavbarNotifier.value = null;
    NavigationLayout.focusContentFromNavbarNotifier.value = null;
    LeftSidebar.isFocusedNotifier.value = false;
  });

  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    NavigationLayout.chromeFocusRoots.clear();
    await GetIt.instance.reset();
  });

  Future<FocusNode> pumpMobileSidebar(
    WidgetTester tester, {
    required SidebarStyle style,
    Size size = const Size(640, 480),
  }) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.phone);
    await prefs.set(UserPreferences.navbarPosition, NavbarPosition.left);
    await prefs.set(UserPreferences.sidebarStyle, style);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final contentNode = FocusNode(debugLabel: 'ContentCard');
    addTearDown(contentNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: InputModeTracker(
          child: Scaffold(
            body: NavigationLayout(
              activeRoute: '/home',
              child: Center(
                child: Focus(
                  focusNode: contentNode,
                  autofocus: true,
                  child: const SizedBox(width: 100, height: 100),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    contentNode.requestFocus();
    await tester.pump();
    return contentNode;
  }

  group('LeftSidebar handheld controller navigation', () {
    testWidgets(
      'Select button toggles Reel open, D-pad & bumpers spin it, and Select/B closes back to content on 4:3 handheld',
      (tester) async {
        final contentNode = await pumpMobileSidebar(
          tester,
          style: SidebarStyle.reel,
          size: const Size(640, 480),
        );

        expect(contentNode.hasFocus, isTrue);
        expect(LeftSidebar.isFocusedNotifier.value, isFalse);
        expect(tester.widget<ReelNav>(find.byType(ReelNav)).open, isFalse);
        // No floating Home pill or unfold icon at the top of the screen at rest.
        expect(find.byIcon(Icons.unfold_more_rounded), findsNothing);
        expect(find.byIcon(Icons.home_rounded), findsNothing);

        // Toggle open (the exact hook fired by Select / Start on handhelds).
        expect(NavigationLayout.toggleNavbarFocus(), isTrue);
        await tester.pumpAndSettle();

        expect(LeftSidebar.isFocusedNotifier.value, isTrue);
        final openReel = tester.widget<ReelNav>(find.byType(ReelNav));
        expect(openReel.open, isTrue);
        final startCenter = openReel.center;

        // D-pad down spins forward by 1.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ReelNav>(find.byType(ReelNav)).center,
          startCenter + 1,
        );

        // Right bumper also spins forward by 1; Left bumper spins back by 1.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonRight1);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonRight1);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ReelNav>(find.byType(ReelNav)).center,
          startCenter + 2,
        );

        await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonLeft1);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonLeft1);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ReelNav>(find.byType(ReelNav)).center,
          startCenter + 1,
        );

        // Second Select press closes Reel and restores focus to content.
        expect(NavigationLayout.toggleNavbarFocus(), isTrue);
        await tester.pumpAndSettle();

        expect(tester.widget<ReelNav>(find.byType(ReelNav)).open, isFalse);
        expect(LeftSidebar.isFocusedNotifier.value, isFalse);
        expect(contentNode.hasFocus, isTrue);

        // Reopen and close with controller B button.
        expect(NavigationLayout.toggleNavbarFocus(), isTrue);
        await tester.pumpAndSettle();
        expect(tester.widget<ReelNav>(find.byType(ReelNav)).open, isTrue);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonB);
        await tester.pumpAndSettle();

        expect(tester.widget<ReelNav>(find.byType(ReelNav)).open, isFalse);
        expect(contentNode.hasFocus, isTrue);
      },
    );

    testWidgets('Select toggles Mosaic open and closed on handheld', (
      tester,
    ) async {
      final contentNode = await pumpMobileSidebar(
        tester,
        style: SidebarStyle.mosaic,
        size: const Size(640, 480),
      );

      expect(tester.widget<MosaicNav>(find.byType(MosaicNav)).open, isFalse);

      expect(NavigationLayout.toggleNavbarFocus(), isTrue);
      await tester.pumpAndSettle();

      expect(tester.widget<MosaicNav>(find.byType(MosaicNav)).open, isTrue);
      expect(LeftSidebar.isFocusedNotifier.value, isTrue);
      expect(contentNode.hasFocus, isFalse);

      expect(NavigationLayout.toggleNavbarFocus(), isTrue);
      await tester.pumpAndSettle();

      expect(tester.widget<MosaicNav>(find.byType(MosaicNav)).open, isFalse);
      expect(LeftSidebar.isFocusedNotifier.value, isFalse);
      expect(contentNode.hasFocus, isTrue);
    });

    testWidgets('Select toggles Classic drawer open and closed on handheld', (
      tester,
    ) async {
      final contentNode = await pumpMobileSidebar(
        tester,
        style: SidebarStyle.classic,
        size: const Size(640, 480),
      );

      expect(LeftSidebar.isFocusedNotifier.value, isFalse);

      expect(NavigationLayout.toggleNavbarFocus(), isTrue);
      await tester.pumpAndSettle();

      expect(LeftSidebar.isFocusedNotifier.value, isTrue);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'LeftSidebarHome');

      expect(NavigationLayout.toggleNavbarFocus(), isTrue);
      await tester.pumpAndSettle();

      expect(LeftSidebar.isFocusedNotifier.value, isFalse);
      expect(contentNode.hasFocus, isTrue);
    });
  });

  testWidgets('MediaCard focus outline animates smoothly via AnimatedOpacity', (
    tester,
  ) async {
    Widget buildCard(bool focused) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: MediaCard(
            title: 'Blade Runner',
            width: 150,
            aspectRatio: 2 / 3,
            itemType: 'Movie',
            externalIsFocused: focused,
            onTap: () {},
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildCard(false));
    await tester.pumpAndSettle();

    final opacityFinder = find.descendant(
      of: find.byType(MediaCard),
      matching: find.byType(AnimatedOpacity),
    );
    expect(opacityFinder, findsWidgets);
    for (final widget in tester.widgetList<AnimatedOpacity>(opacityFinder)) {
      expect(widget.opacity, 0.0);
    }

    await tester.pumpWidget(buildCard(true));
    await tester.pumpAndSettle();

    for (final widget in tester.widgetList<AnimatedOpacity>(opacityFinder)) {
      expect(widget.opacity, 1.0);
    }
  });
}

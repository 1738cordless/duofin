import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../util/platform_detection.dart';
import '../navigation/app_router.dart';
import '../navigation/destinations.dart';
import 'app_update_dialog.dart';
import 'status_banner_pill.dart';

/// Announces a newer GitHub release.
///
/// When [autoPrompt] is true (used at app root), waits until the user lands on
/// a signed-in browsing screen and presents the clean, controller-navigable
/// [showAppUpdateDialog] prompt directly. Otherwise shows a floating glass pill
/// that auto-dismisses on a countdown.
class AppUpdateBanner extends StatefulWidget {
  /// Overrides the update lookup in tests. Defaults to the registered
  /// [AppUpdateService]'s cooldown-respecting check.
  final Future<DesktopUpdateInfo?> Function()? checkForUpdate;

  /// When true, opens the full clean update prompt dialog once a signed-in
  /// screen is visible instead of only flashing a transient pill.
  final bool autoPrompt;

  /// Optional override for launching the prompt dialog in tests.
  final Future<void> Function(BuildContext context, DesktopUpdateInfo update)?
  presentPrompt;

  const AppUpdateBanner({
    super.key,
    this.checkForUpdate,
    this.autoPrompt = false,
    this.presentPrompt,
  });

  @override
  State<AppUpdateBanner> createState() => _AppUpdateBannerState();
}

class _AppUpdateBannerState extends State<AppUpdateBanner>
    with SingleTickerProviderStateMixin {
  static const _autoDismissDuration = Duration(seconds: 7);
  static const _maxRouteWaitAttempts = 20;

  // Built in initState, not as field initializers: a banner that never becomes
  // visible would otherwise run them from dispose, and creating a ticker on a
  // deactivated element throws.
  late final AnimationController _entrance;
  late final CurvedAnimation _entranceCurve;

  DesktopUpdateInfo? _update;
  bool _dismissed = false;
  bool _promptShown = false;
  Timer? _autoDismissTimer;
  Timer? _routeWaitTimer;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _entranceCurve = CurvedAnimation(
      parent: _entrance,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_check());
    });
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _routeWaitTimer?.cancel();
    _entranceCurve.dispose();
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final check =
          widget.checkForUpdate ??
          GetIt.instance<AppUpdateService>().checkForUpdateIfDue;
      final update = await check();
      if (!mounted || update == null) return;

      if (widget.autoPrompt) {
        _schedulePrompt(update, attempt: 0);
        return;
      }

      setState(() => _update = update);
      _entrance.forward();
      _autoDismissTimer = Timer(_autoDismissDuration, _dismiss);
    } catch (_) {}
  }

  void _schedulePrompt(DesktopUpdateInfo update, {required int attempt}) {
    if (!mounted || _promptShown) return;

    // When a custom presenter is supplied (e.g. widget tests), prompt right away.
    if (widget.presentPrompt != null) {
      _promptShown = true;
      unawaited(widget.presentPrompt!(context, update));
      return;
    }

    final navContext = appRouter.routerDelegate.navigatorKey.currentContext;
    final matches = appRouter.routerDelegate.currentConfiguration.matches;
    final path = matches.isEmpty ? '' : matches.last.matchedLocation;

    final ready =
        navContext != null &&
        navContext.mounted &&
        path.isNotEmpty &&
        !Destinations.isSignedOutRoute(path) &&
        !Destinations.isPlayerRoute(path) &&
        path != Destinations.setup;

    if (ready) {
      _promptShown = true;
      unawaited(showAppUpdateDialog(navContext, update));
      return;
    }

    if (attempt < _maxRouteWaitAttempts) {
      _routeWaitTimer?.cancel();
      _routeWaitTimer = Timer(
        const Duration(milliseconds: 600),
        () => _schedulePrompt(update, attempt: attempt + 1),
      );
      return;
    }

    // Fallback to the non-intrusive pill if the user stayed on setup/login.
    setState(() => _update = update);
    _entrance.forward();
    _autoDismissTimer = Timer(_autoDismissDuration, _dismiss);
  }

  Future<void> _dismiss() async {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    await _entrance.reverse();
    if (mounted) setState(() => _dismissed = true);
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    if (update == null || _dismissed) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final isTv = PlatformDetection.useLeanbackUi;
    final tint = AppColorScheme.statusAvailable;

    final pill = StatusBannerPill(
      icon: Icons.system_update_alt_rounded,
      tint: tint,
      title: l10n.updateAvailableVersion(update.version),
      trailing: [
        if (isTv)
          BannerCountdownBar(duration: _autoDismissDuration, color: tint)
        else ...[
          BannerActionCapsule(
            label: l10n.download,
            tint: tint,
            onTap: () {
              unawaited(showAppUpdateDialog(context, update));
              unawaited(_dismiss());
            },
          ),
          const SizedBox(width: 2),
          IconButton(
            onPressed: _dismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: AppColorScheme.onSurface.withValues(alpha: 0.45),
            ),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ],
    );

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, -0.4),
        end: Offset.zero,
      ).animate(_entranceCurve),
      child: FadeTransition(
        opacity: _entranceCurve,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: pill,
            ),
          ),
        ),
      ),
    );
  }
}

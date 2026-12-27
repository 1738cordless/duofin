import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../navigation/route_lifecycle_observer.dart';
import 'left_sidebar.dart';
import 'overlay_sheet.dart';
import 'settings/settings_panel.dart';

const _kScrolledAwayThreshold = 20.0;

/// Sends a scrolled screen back to its start.
///
/// Clicking in the right thumbstick (R3 / [LogicalKeyboardKey.gameButtonThumbRight])
/// smoothly scrolls back to the top on any platform with a controller. On TV,
/// Back also returns to the top through [InlineBackInterceptor]. No floating
/// arrow button is drawn over the content.
class QuickReturnWrapper extends StatefulWidget {
  const QuickReturnWrapper({
    super.key,
    required this.child,
    this.scrollController,
    this.scrollDirection = Axis.vertical,
    this.topFocusNode,
    this.isAtStart,
    this.onReturn,
    this.hideNavbar = false,
  }) : assert(
         scrollController != null || isAtStart != null,
         'Give it a controller to watch or a notifier telling it where it is.',
       );

  final Widget child;
  final ScrollController? scrollController;
  final Axis scrollDirection;
  final bool hideNavbar;

  /// Focused after the scroll finishes, so a remote carries on from the first
  /// card rather than from wherever the old focus scrolled away to.
  final FocusNode? topFocusNode;

  /// Overrides the reading taken from [scrollController] for screens that
  /// count more than the offset.
  final ValueListenable<bool>? isAtStart;

  /// Runs after the scroll, for whatever returning to the start means beyond
  /// moving the offset.
  final VoidCallback? onReturn;

  @override
  State<QuickReturnWrapper> createState() => _QuickReturnWrapperState();
}

class _QuickReturnWrapperState extends State<QuickReturnWrapper>
    with RouteAware, WidgetsBindingObserver {
  bool _isScrolledAway = false;
  bool _interceptorRegistered = false;
  bool _routeIsOnTop = true;
  ModalRoute<dynamic>? _observedRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    widget.scrollController?.addListener(_updateScrollState);
    widget.isAtStart?.addListener(_updateScrollState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollState());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == null || route == _observedRoute) return;
    if (_observedRoute != null) routeLifecycleObserver.unsubscribe(this);
    _observedRoute = route;
    routeLifecycleObserver.subscribe(this, route);
    final isCurrent = route.isCurrent;
    if (isCurrent != _routeIsOnTop) {
      _routeIsOnTop = isCurrent;
      _syncInterceptor();
    }
  }

  @override
  void didUpdateWidget(QuickReturnWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_updateScrollState);
      widget.scrollController?.addListener(_updateScrollState);
      _updateScrollState();
    }
    if (oldWidget.isAtStart != widget.isAtStart) {
      oldWidget.isAtStart?.removeListener(_updateScrollState);
      widget.isAtStart?.addListener(_updateScrollState);
      _updateScrollState();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    _unregisterInterceptor();
    if (_observedRoute != null) routeLifecycleObserver.unsubscribe(this);
    widget.scrollController?.removeListener(_updateScrollState);
    widget.isAtStart?.removeListener(_updateScrollState);
    super.dispose();
  }

  bool _onHardwareKey(KeyEvent event) {
    if (!mounted || !_routeIsOnTop || !_isScrolledAway) return false;
    if (event is! KeyDownEvent || !event.logicalKey.isRightThumbClick) {
      return false;
    }
    if (SettingsPanel.isOpenNotifier.value ||
        OverlaySheetController.hasOpenSheet ||
        LeftSidebar.isFocusedNotifier.value) {
      return false;
    }
    _returnToStart();
    return true;
  }

  // The handler sits on a stack the whole app reads, so a screen that is no
  // longer on top has to give it up. Otherwise Back on whatever was pushed
  // over this screen scrolls this one instead of going anywhere.
  @override
  void didPushNext() {
    _routeIsOnTop = false;
    _syncInterceptor();
  }

  @override
  void didPopNext() {
    _routeIsOnTop = true;
    _syncInterceptor();
  }

  void _syncInterceptor() {
    final wanted = PlatformDetection.isTV && _isScrolledAway && _routeIsOnTop;
    if (wanted && !_interceptorRegistered) {
      InlineBackInterceptor.push(
        _returnFromBack,
        wouldHandle: () => !(widget.topFocusNode?.hasFocus ?? false),
      );
      _interceptorRegistered = true;
    } else if (!wanted) {
      _unregisterInterceptor();
    }
  }

  void _unregisterInterceptor() {
    if (!_interceptorRegistered) return;
    InlineBackInterceptor.remove(_returnFromBack);
    _interceptorRegistered = false;
  }

  @override
  void handleStatusBarTap() {
    if (mounted && _routeIsOnTop && _isScrolledAway) _returnToStart();
  }

  /// Focus on [topFocusNode] already means the screen is back at its start, so
  /// Back leaves from there even if the offset hasn't settled under the
  /// threshold.
  bool _returnFromBack() {
    if (widget.topFocusNode?.hasFocus ?? false) return false;
    _returnToStart();
    return true;
  }

  void _updateScrollState() {
    if (!mounted) return;
    final notifier = widget.isAtStart;
    final isAway = notifier != null
        ? !notifier.value
        : _offset > _kScrolledAwayThreshold;
    if (isAway != _isScrolledAway) {
      setState(() => _isScrolledAway = isAway);
    }
    _syncInterceptor();
  }

  /// Zero unless exactly one scroll view is attached. Two share the controller
  /// for a frame while a grid is swapped out, and reading the offset then
  /// throws rather than returning either one.
  double get _offset {
    final controller = widget.scrollController;
    if (controller == null || controller.positions.length != 1) return 0;
    final position = controller.position;
    return position.hasPixels ? position.pixels : 0;
  }

  void _returnToStart() {
    final controller = widget.scrollController;
    if (controller != null && controller.hasClients) {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
    widget.topFocusNode?.requestFocus();
    widget.onReturn?.call();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

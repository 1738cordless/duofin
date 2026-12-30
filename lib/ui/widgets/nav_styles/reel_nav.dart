import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import 'nav_entry.dart';

class _SlotSpec {
  const _SlotSpec(this.dy, this.x, this.scale, this.opacity);

  final double dy;
  final double x;
  final double scale;
  final double opacity;
}

// Per distance from the focus window, in points of a 720 point tall screen.
const _tvSlots = [
  _SlotSpec(0, 40, 1, 1),
  _SlotSpec(74, 30, 0.74, 0.62),
  _SlotSpec(132, 22, 0.58, 0.34),
  _SlotSpec(180, 16, 0.48, 0.14),
];

const _phoneSlots = [
  _SlotSpec(0, 32, 1, 1),
  _SlotSpec(64, 24, 0.76, 0.62),
  _SlotSpec(114, 18, 0.62, 0.34),
  _SlotSpec(154, 14, 0.50, 0.16),
  _SlotSpec(188, 10, 0.42, 0.06),
];

class ReelSlot {
  const ReelSlot({
    required this.absolute,
    required this.entry,
    required this.distance,
    required this.dy,
    required this.x,
    required this.scale,
    required this.opacity,
  });

  /// The position on the endless wheel, which keys the entry's widget so it
  /// glides between slots as the wheel turns.
  final int absolute;

  /// The index into the entries, wrapped around.
  final int entry;
  final int distance;
  final double dy;
  final double x;
  final double scale;
  final double opacity;
}

/// Which entries show around the window and where. A short list shows fewer
/// slots so no entry appears twice.
List<ReelSlot> reelSlots(int center, int count, {bool phone = false}) {
  if (count <= 0) return const [];
  final table = phone ? _phoneSlots : _tvSlots;
  final reach = math.min(table.length - 1, (count - 1) ~/ 2);
  return [
    for (var d = -reach; d <= reach; d++)
      ReelSlot(
        absolute: center + d,
        entry: (center + d) % count,
        distance: d,
        dy: d.sign * table[d.abs()].dy,
        x: table[d.abs()].x,
        scale: table[d.abs()].scale,
        opacity: table[d.abs()].opacity,
      ),
  ];
}

/// The Reel sidebar. On handhelds it stays completely out of the way at rest
/// and slides out smoothly as a solid, focused wheel when opened via Select or
/// the left edge.
class ReelNav extends StatefulWidget {
  const ReelNav({
    super.key,
    required this.entries,
    required this.center,
    required this.open,
    required this.phone,
    required this.onOpen,
    required this.onClose,
    required this.onTurn,
    required this.onSelect,
    required this.openLabel,
    this.hint,
    this.onBack,
    this.restFocused = false,
    this.controllerMode = false,
  });

  final List<NavEntry> entries;

  /// The entry in the window, on the endless wheel.
  final int center;
  final bool open;
  final bool phone;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final ValueChanged<int> onTurn;
  final VoidCallback onSelect;
  final String openLabel;
  final String? hint;

  /// Shown on phone sub-pages that can go back.
  final VoidCallback? onBack;

  /// Whether the rest trigger is highlighted by controller/keyboard focus.
  final bool restFocused;

  /// Whether controller or keyboard navigation is active, used to show
  /// controller prompts instead of touch-only hints.
  final bool controllerMode;

  @override
  State<ReelNav> createState() => _ReelNavState();
}

class _ReelNavState extends State<ReelNav> with SingleTickerProviderStateMixin {
  double _drag = 0;
  DateTime _lastWheel = DateTime.fromMillisecondsSinceEpoch(0);
  late final AnimationController _openController;
  late final CurvedAnimation _openCurve;

  static const _turnDuration = AppMotion.normal;

  @override
  void initState() {
    super.initState();
    _openController = AnimationController(
      vsync: this,
      value: widget.open ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 190),
    );
    _openCurve = CurvedAnimation(
      parent: _openController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _openController.addStatusListener(_onOpenStatusChanged);
  }

  void _onOpenStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(ReelNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      if (widget.open) {
        _openController.forward();
      } else {
        _openController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _openController.removeStatusListener(_onOpenStatusChanged);
    _openCurve.dispose();
    _openController.dispose();
    super.dispose();
  }

  void _onWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    final now = DateTime.now();
    if (now.difference(_lastWheel) < const Duration(milliseconds: 110)) return;
    _lastWheel = now;
    widget.onTurn(event.scrollDelta.dy > 0 ? 1 : -1);
  }

  void _onDrag(DragUpdateDetails details) {
    _drag += details.delta.dy;
    const step = 56.0;
    while (_drag <= -step) {
      _drag += step;
      widget.onTurn(1);
    }
    while (_drag >= step) {
      _drag -= step;
      widget.onTurn(-1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final s = navStyleScale(size, phone: widget.phone);
    final showOverlay = widget.open || !_openController.isDismissed;
    if (!showOverlay) {
      return _buildRest(size, s);
    }
    return Stack(
      children: [
        if (!widget.open) _buildRest(size, s),
        IgnorePointer(
          ignoring: !widget.open,
          child: _buildAnimatedOpen(size, s),
        ),
      ],
    );
  }

  Widget _buildRest(Size size, double s) {
    if (widget.phone) {
      final onBack = widget.onBack;
      if (onBack == null) return const SizedBox.shrink();
      final top = MediaQuery.paddingOf(context).top;
      return Stack(
        children: [
          Positioned(
            top: top + 8,
            left: 8,
            child: navPhoneBackButton(onBack),
          ),
        ],
      );
    }

    final entries = widget.entries;
    final current = entries.isEmpty
        ? null
        : entries[currentNavEntryIndex(entries)];
    final accent = AppColorScheme.accent;
    final lit = widget.restFocused;

    Widget dot(double alpha) => AnimatedContainer(
      duration: AppMotion.fast,
      width: (lit ? 4.5 : 4) * s,
      height: (lit ? 4.5 : 4) * s,
      margin: EdgeInsets.symmetric(vertical: 3.5 * s),
      decoration: BoxDecoration(
        color: (lit ? accent : Colors.white).withValues(alpha: alpha),
        shape: BoxShape.circle,
      ),
    );
    return SizedBox(
      width: 72 * s,
      height: size.height,
      child: Stack(
        children: [
          Positioned(
            left: 10 * s,
            top: 0,
            bottom: 0,
            width: 48 * s,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                dot(0.18),
                dot(0.32),
                dot(0.5),
                Semantics(
                  button: true,
                  label: widget.openLabel,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: widget.onOpen,
                      child: AnimatedContainer(
                        duration: AppMotion.fast,
                        curve: AppMotion.enterCurve,
                        width: 44 * s,
                        height: 44 * s,
                        margin: EdgeInsets.symmetric(vertical: 5 * s),
                        decoration: BoxDecoration(
                          color: lit
                              ? const Color(0xFF1F2430)
                              : const Color(0xCC12151D),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: lit
                                ? accent
                                : Colors.white.withValues(alpha: 0.14),
                            width: lit ? 1.8 : 1.0,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: current?.buildIcon(24 * s, Colors.white),
                      ),
                    ),
                  ),
                ),
                dot(0.5),
                dot(0.32),
                dot(0.18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedOpen(Size size, double s) {
    final phone = widget.phone;
    final entries = widget.entries;
    final compactHeight = size.height < 560;
    final windowY = phone
        ? (compactHeight ? size.height * 0.48 : size.height * 0.52)
        : size.height * 0.5;
    final accent = AppColorScheme.accent;
    final slots = reelSlots(widget.center, entries.length, phone: phone);
    final itemHeight = (phone ? 54.0 : 58.0) * s;
    final iconSize = (phone ? 26.0 : 30.0) * s;
    final fontSize = (phone ? 23.0 : 28.0) * s;
    final halfWindow = (phone ? 30.0 : 35.0) * s;
    final windowLeft = (phone ? 14.0 : 18.0) * s;
    final panelWidth = math.min(
      (phone ? 350.0 : 440.0) * s,
      math.max(240.0, size.width * (phone ? 0.78 : 0.46)),
    );
    final windowWidth = math.max(180.0, panelWidth - windowLeft * 2);
    final maxItemWidth = math.max(130.0, windowWidth - 28 * s);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final items = [
      for (final slot in slots)
        AnimatedPositioned(
          key: ValueKey(slot.absolute),
          duration: _turnDuration,
          curve: AppMotion.enterCurve,
          left: slot.x * s,
          top: windowY + slot.dy * s - itemHeight / 2,
          height: itemHeight,
          child: RepaintBoundary(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: slot.distance == 0
                  ? widget.onSelect
                  : () => widget.onTurn(slot.distance),
              child: AnimatedOpacity(
                duration: _turnDuration,
                curve: AppMotion.enterCurve,
                opacity: slot.opacity,
                child: AnimatedScale(
                  duration: _turnDuration,
                  curve: AppMotion.enterCurve,
                  scale: slot.scale,
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxItemWidth),
                    child: _ReelItem(
                      entry: entries[slot.entry],
                      inWindow: slot.distance == 0,
                      iconSize: iconSize,
                      fontSize: fontSize,
                      accent: accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];

    Widget chevron(IconData icon, int delta, double top) => Positioned(
      left: 42 * s,
      top: top,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => widget.onTurn(delta),
          child: Container(
            width: 32 * s,
            height: 32 * s,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 22 * s,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );

    final panel = SizedBox(
      width: panelWidth,
      height: size.height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xF710131A),
          borderRadius: BorderRadius.horizontal(
            right: Radius.circular((phone ? 22 : 24) * s),
          ),
          border: Border(
            right: BorderSide(
              color: Colors.white.withValues(alpha: 0.09),
              width: 1,
            ),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0xB3000000),
              blurRadius: 36,
              offset: Offset(12, 0),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Solid, refined focus selection pill (no neon bloom)
            Positioned(
              left: windowLeft,
              top: windowY - halfWindow,
              width: windowWidth,
              height: halfWindow * 2,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D222E),
                    borderRadius: BorderRadius.circular(14 * s),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.11),
                      width: 1,
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 3.5 * s,
                      height: 26 * s,
                      margin: EdgeInsets.only(left: 7 * s),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(3 * s),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!phone && !compactHeight) ...[
              chevron(Icons.expand_less_rounded, -1, windowY - 238 * s),
              chevron(Icons.expand_more_rounded, 1, windowY + 206 * s),
            ],
            ...items,
            if (phone)
              Positioned(
                top: topInset + 10,
                right: 12,
                child: GestureDetector(
                  onTap: widget.onClose,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: Colors.white.withValues(alpha: 0.82),
                    ),
                  ),
                ),
              ),
            if (widget.controllerMode || !phone)
              Positioned(
                left: windowLeft,
                right: windowLeft,
                bottom: bottomInset + (compactHeight ? 12 : 20),
                child: IgnorePointer(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _ReelControllerHint(scale: s),
                  ),
                ),
              )
            else if (phone && widget.hint != null)
              Positioned(
                left: windowLeft,
                right: windowLeft,
                bottom: bottomInset + (compactHeight ? 14 : 24),
                child: IgnorePointer(
                  child: Text(
                    widget.hint!,
                    textAlign: TextAlign.left,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.48),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return SizedBox(
      width: size.width,
      height: size.height,
      child: Listener(
        onPointerSignal: _onWheel,
        child: GestureDetector(
          onVerticalDragUpdate: _onDrag,
          onVerticalDragEnd: (_) => _drag = 0,
          child: AnimatedBuilder(
            animation: _openCurve,
            builder: (context, child) {
              final t = _openCurve.value;
              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: widget.onClose,
                      child: ColoredBox(
                        color: Colors.black.withValues(
                          alpha: (phone ? 0.58 : 0.46) * t,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(-panelWidth * 0.24 * (1 - t), 0),
                        child: Transform.scale(
                          scale: 0.965 + 0.035 * t,
                          alignment: Alignment.centerLeft,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
            child: RepaintBoundary(child: panel),
          ),
        ),
      ),
    );
  }
}

class _ReelControllerHint extends StatelessWidget {
  const _ReelControllerHint({required this.scale});

  final double scale;

  Widget _badge(String keycap, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 6 * scale,
            vertical: 2 * scale,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(5 * scale),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Text(
            keycap,
            style: TextStyle(
              color: Colors.white,
              fontSize: 10.5 * scale,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        SizedBox(width: 5 * scale),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.62),
            fontSize: 11 * scale,
            fontWeight: FontWeight.w500,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10 * scale,
        vertical: 6 * scale,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF171B24),
        borderRadius: BorderRadius.circular(10 * scale),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _badge('↑↓', 'Spin'),
          SizedBox(width: 10 * scale),
          _badge('A', 'Open'),
          SizedBox(width: 10 * scale),
          _badge('B / Select', 'Close'),
        ],
      ),
    );
  }
}

class _ReelItem extends StatelessWidget {
  const _ReelItem({
    required this.entry,
    required this.inWindow,
    required this.iconSize,
    required this.fontSize,
    required this.accent,
  });

  final NavEntry entry;
  final bool inWindow;
  final double iconSize;
  final double fontSize;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final iconColor = inWindow
        ? Colors.white
        : Colors.white.withValues(alpha: 0.80);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.enterCurve,
          width: iconSize + (inWindow ? 8 : 0),
          height: iconSize + (inWindow ? 8 : 0),
          decoration: BoxDecoration(
            color: inWindow
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(child: entry.buildIcon(iconSize, iconColor)),
        ),
        SizedBox(width: iconSize * 0.42),
        Flexible(
          child: Text(
            entry.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: inWindow ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: -0.015 * fontSize,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        if (entry.badge > 0) ...[
          SizedBox(width: fontSize * 0.28),
          Container(
            width: fontSize * 0.26,
            height: fontSize * 0.26,
            decoration: const BoxDecoration(
              color: Color(0xFFE53935),
              shape: BoxShape.circle,
            ),
          ),
        ],
        if (entry.current) ...[
          SizedBox(width: fontSize * 0.30),
          Container(
            width: fontSize * 0.24,
            height: fontSize * 0.24,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    );
  }
}

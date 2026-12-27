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
  _SlotSpec(0, 44, 1, 1),
  _SlotSpec(76, 32, 0.74, 0.66),
  _SlotSpec(136, 22, 0.58, 0.36),
  _SlotSpec(184, 14, 0.48, 0.16),
];

const _phoneSlots = [
  _SlotSpec(0, 34, 1, 1),
  _SlotSpec(66, 26, 0.76, 0.66),
  _SlotSpec(118, 20, 0.62, 0.38),
  _SlotSpec(160, 14, 0.50, 0.18),
  _SlotSpec(194, 10, 0.42, 0.08),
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

/// The Reel sidebar. At rest it's the current section's icon on the left
/// edge, and open it's a wheel of destinations that turns through a fixed
/// focus window.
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

  /// Shown beside the phone menu pill on pages that can go back.
  final VoidCallback? onBack;

  /// Whether the rest trigger is highlighted by controller/keyboard focus.
  final bool restFocused;

  /// Whether controller or keyboard navigation is active, used to show
  /// controller prompts instead of touch-only hints.
  final bool controllerMode;

  @override
  State<ReelNav> createState() => _ReelNavState();
}

class _ReelNavState extends State<ReelNav> {
  double _drag = 0;
  DateTime _lastWheel = DateTime.fromMillisecondsSinceEpoch(0);

  static const _duration = AppMotion.normal;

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
    return widget.open ? _buildOpen(size, s) : _buildRest(size, s);
  }

  Widget _buildRest(Size size, double s) {
    final entries = widget.entries;
    final current = entries.isEmpty
        ? null
        : entries[currentNavEntryIndex(entries)];
    final accent = AppColorScheme.accent;
    final lit = widget.restFocused;

    if (widget.phone) {
      final top = MediaQuery.paddingOf(context).top;
      return Stack(
        children: [
          Positioned(
            top: top + 8,
            left: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label: widget.openLabel,
                  child: GestureDetector(
                    onTap: widget.onOpen,
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      curve: AppMotion.enterCurve,
                      height: 40,
                      padding: const EdgeInsets.fromLTRB(11, 0, 10, 0),
                      decoration: BoxDecoration(
                        color: lit
                            ? accent.withValues(alpha: 0.28)
                            : const Color(0xB80E1016),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: lit
                              ? accent
                              : Colors.white.withValues(alpha: 0.16),
                          width: lit ? 1.8 : 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: lit
                                ? accent.withValues(alpha: 0.35)
                                : Colors.black.withValues(alpha: 0.32),
                            blurRadius: lit ? 14 : 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (current != null) ...[
                            current.buildIcon(20, Colors.white),
                            const SizedBox(width: 7),
                            Text(
                              current.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Icon(
                            Icons.unfold_more_rounded,
                            size: 18,
                            color: lit
                                ? accent
                                : Colors.white.withValues(alpha: 0.65),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (widget.onBack case final onBack?)
                  navPhoneBackButton(onBack),
              ],
            ),
          ),
        ],
      );
    }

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
                dot(0.2),
                dot(0.36),
                dot(0.56),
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
                              ? accent.withValues(alpha: 0.28)
                              : Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: lit
                                ? accent
                                : Colors.white.withValues(alpha: 0.18),
                            width: lit ? 2.0 : 1.0,
                          ),
                          boxShadow: lit
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.42),
                                    blurRadius: 16 * s,
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: current?.buildIcon(24 * s, Colors.white),
                      ),
                    ),
                  ),
                ),
                dot(0.56),
                dot(0.36),
                dot(0.2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOpen(Size size, double s) {
    final phone = widget.phone;
    final entries = widget.entries;
    final compactHeight = size.height < 560;
    final windowY = phone
        ? (compactHeight ? size.height * 0.48 : size.height * 0.52)
        : size.height * 0.5;
    final accent = AppColorScheme.accent;
    final slots = reelSlots(widget.center, entries.length, phone: phone);
    final itemHeight = (phone ? 54.0 : 60.0) * s;
    final iconSize = (phone ? 28.0 : 32.0) * s;
    final fontSize = (phone ? 24.0 : 30.0) * s;
    final halfWindow = (phone ? 31.0 : 37.0) * s;
    final windowLeft = (phone ? 14.0 : 18.0) * s;
    final windowWidth = math.min(
      (phone ? 330.0 : 430.0) * s,
      math.max(200.0, size.width - windowLeft - 18.0),
    );
    final maxItemWidth = math.max(140.0, windowWidth - 28 * s);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final items = [
      for (final slot in slots)
        AnimatedPositioned(
          key: ValueKey(slot.absolute),
          duration: _duration,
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
                duration: _duration,
                curve: AppMotion.enterCurve,
                opacity: slot.opacity,
                child: AnimatedScale(
                  duration: _duration,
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
      left: 44 * s,
      top: top,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => widget.onTurn(delta),
          child: Container(
            width: 34 * s,
            height: 34 * s,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 24 * s,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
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
          child: Stack(
            children: [
              // Subtle cinematic scrim over background content
              Positioned.fill(
                child: GestureDetector(
                  onTap: widget.onClose,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: phone ? 0.52 : 0.36),
                  ),
                ),
              ),
              // Rich horizontal vignette backdrop
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: phone
                    ? math.min(size.width, windowWidth + 120)
                    : math.min(size.width, 560 * s),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: phone
                            ? const [
                                Color(0xFA07090F),
                                Color(0xEB07090F),
                                Color(0x8A07090F),
                                Color(0x0007090F),
                              ]
                            : const [
                                Color(0xFA07090F),
                                Color(0xE807090F),
                                Color(0x6607090F),
                                Color(0x0007090F),
                              ],
                        stops: phone
                            ? const [0.0, 0.54, 0.82, 1.0]
                            : const [0.0, 0.48, 0.78, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Soft ambient accent bloom behind the illuminated focus window
              Positioned(
                left: -40 * s,
                top: windowY - 120 * s,
                width: windowWidth + 120 * s,
                height: 240 * s,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.55, 0),
                        radius: 0.9,
                        colors: [
                          accent.withValues(alpha: 0.22),
                          accent.withValues(alpha: 0.06),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.52, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Illuminated focus window pill
              Positioned(
                left: windowLeft,
                top: windowY - halfWindow,
                width: windowWidth,
                height: halfWindow * 2,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18 * s),
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          accent.withValues(alpha: 0.20),
                          Colors.white.withValues(alpha: 0.09),
                          Colors.white.withValues(alpha: 0.02),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.55),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.22),
                          blurRadius: 24 * s,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 4 * s,
                        height: 28 * s,
                        margin: EdgeInsets.only(left: 7 * s),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(4 * s),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.75),
                              blurRadius: 10 * s,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!phone && !compactHeight) ...[
                chevron(Icons.expand_less_rounded, -1, windowY - 244 * s),
                chevron(Icons.expand_more_rounded, 1, windowY + 210 * s),
              ],
              ...items,
              if (phone)
                Positioned(
                  top: topInset + 8,
                  right: 12,
                  child: GestureDetector(
                    onTap: widget.onClose,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
                    ),
                  ),
                ),
              if (widget.controllerMode || !phone)
                Positioned(
                  left: windowLeft,
                  bottom: bottomInset + (compactHeight ? 12 : 20),
                  child: IgnorePointer(
                    child: _ReelControllerHint(accent: accent, scale: s),
                  ),
                )
              else if (phone && widget.hint != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset + (compactHeight ? 14 : 26),
                  child: IgnorePointer(
                    child: Text(
                      widget.hint!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReelControllerHint extends StatelessWidget {
  const _ReelControllerHint({required this.accent, required this.scale});

  final Color accent;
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
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6 * scale),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Text(
            keycap,
            style: TextStyle(
              color: Colors.white,
              fontSize: 11 * scale,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        SizedBox(width: 5 * scale),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            fontSize: 11.5 * scale,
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
        horizontal: 12 * scale,
        vertical: 6 * scale,
      ),
      decoration: BoxDecoration(
        color: const Color(0xA60B0D14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _badge('↑↓', 'Spin'),
          SizedBox(width: 12 * scale),
          _badge('A', 'Open'),
          SizedBox(width: 12 * scale),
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
        : Colors.white.withValues(alpha: 0.85);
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
                ? accent.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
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
              shadows: inWindow
                  ? [
                      Shadow(
                        color: accent.withValues(alpha: 0.35),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
        if (entry.badge > 0) ...[
          SizedBox(width: fontSize * 0.28),
          Container(
            width: fontSize * 0.28,
            height: fontSize * 0.28,
            decoration: const BoxDecoration(
              color: Color(0xFFE53935),
              shape: BoxShape.circle,
            ),
          ),
        ],
        if (entry.current) ...[
          SizedBox(width: fontSize * 0.32),
          Container(
            width: fontSize * 0.26,
            height: fontSize * 0.26,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.65),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

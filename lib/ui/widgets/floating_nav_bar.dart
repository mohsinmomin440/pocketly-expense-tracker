import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Bottom padding a scrollable tab page needs so its last item can scroll
/// clear of the floating bar (and the add button above it).
///
/// Inside [HomeShell] the Scaffold uses `extendBody`, which reports the bar's
/// height as bottom padding to the pages.
double navClearance(BuildContext context, {bool fab = true}) =>
    MediaQuery.paddingOf(context).bottom + (fab ? 84 : 16);

/// A frosted, pill-shaped navigation bar that floats above the content.
/// The selected tab shows a compact highlight capsule with its label; the
/// others show only icons.
class FloatingNavBar extends StatefulWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<FloatingNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _height = 64.0;
  static const _inset = 6.0;

  /// Highlight capsule around the selected tab: compact, fitted to content.
  static const pillHeight = 40.0;
  static const pillPadding = 14.0;
  static const iconSize = 22.0;
  static const labelGap = 6.0;
  static const labelStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: .2,
  );

  @override
  State<FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<FloatingNavBar>
    with SingleTickerProviderStateMixin {
  // One animation drives every width, so the slots always add up to exactly
  // the bar width (separate per-tab animations could drift apart and
  // overflow when tabs are tapped quickly).
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _anim,
    curve: Curves.easeOutCubic,
  );

  _Layout? _from;
  _Layout? _to;

  @override
  void didUpdateWidget(FloatingNavBar old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex && _to != null) {
      // Start from wherever the bar is right now (even mid-animation).
      _from = _Layout.lerp(_from ?? _to!, _to!, _t.value);
      _to = null; // recomputed at layout time, when the width is known
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  _Layout _target(double maxWidth) {
    final items = widget.items;
    final n = items.length;
    final even = maxWidth / n;
    // The selected capsule hugs its icon + label; measure the real label.
    final label = TextPainter(
      text: TextSpan(
        text: items[widget.selectedIndex].label,
        style: FloatingNavBar.labelStyle,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
      textDirection: Directionality.of(context),
    )..layout();
    const idlePill = FloatingNavBar.iconSize + FloatingNavBar.pillPadding * 2;
    final pill =
        FloatingNavBar.pillPadding * 2 +
        FloatingNavBar.iconSize +
        FloatingNavBar.labelGap +
        label.width;
    // Its slot is the capsule plus a little air: at least an even share, at
    // most half the bar. The other tabs share the rest evenly.
    final selectedSlot = (pill + 8).clamp(even, maxWidth * 0.5).toDouble();
    final otherSlot = (maxWidth - selectedSlot) / (n - 1);
    return _Layout(
      maxWidth,
      [
        for (var i = 0; i < n; i++)
          i == widget.selectedIndex ? selectedSlot : otherSlot,
      ],
      [
        for (var i = 0; i < n; i++)
          i == widget.selectedIndex
              ? math.min(pill, selectedSlot - 8)
              : math.min(idlePill, otherSlot),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final systemBottom = MediaQuery.viewPaddingOf(context).bottom;
    const radius = BorderRadius.all(
      Radius.circular(FloatingNavBar._height / 2),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, math.max(systemBottom, 8) + 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.45 : 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              height: FloatingNavBar._height,
              padding: const EdgeInsets.symmetric(
                horizontal: FloatingNavBar._inset,
              ),
              decoration: BoxDecoration(
                borderRadius: radius,
                color: colors.surfaceContainer.withValues(alpha: 0.86),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: LayoutBuilder(
                builder: (context, c) {
                  final target = _target(c.maxWidth);
                  if (_to == null || _to!.width != c.maxWidth) {
                    // First build, a tab change, or a resize (rotation):
                    // a resize snaps, a tab change animates from _from.
                    final resized = _to != null;
                    _to = target;
                    if (_from == null ||
                        resized ||
                        _from!.width != c.maxWidth) {
                      _from = target;
                    }
                  }
                  return AnimatedBuilder(
                    animation: _t,
                    builder: (context, _) {
                      final now = _Layout.lerp(_from!, _to!, _t.value);
                      return Row(
                        children: [
                          for (var i = 0; i < widget.items.length; i++)
                            _NavButton(
                              item: widget.items[i],
                              selected: i == widget.selectedIndex,
                              slotWidth: now.slots[i],
                              pillWidth: now.pills[i],
                              onTap: () {
                                if (i != widget.selectedIndex) {
                                  HapticFeedback.selectionClick();
                                }
                                widget.onSelected(i);
                              },
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slot and capsule widths for every tab at one moment.
class _Layout {
  const _Layout(this.width, this.slots, this.pills);
  final double width;
  final List<double> slots;
  final List<double> pills;

  static _Layout lerp(_Layout a, _Layout b, double t) => _Layout(
    b.width,
    [
      for (var i = 0; i < b.slots.length; i++)
        ui.lerpDouble(a.slots[i], b.slots[i], t)!,
    ],
    [
      for (var i = 0; i < b.pills.length; i++)
        ui.lerpDouble(a.pills[i], b.pills[i], t)!,
    ],
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.slotWidth,
    required this.pillWidth,
    required this.onTap,
  });

  final FloatingNavItem item;
  final bool selected;
  final double slotWidth;
  final double pillWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = selected ? colors.primary : colors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: selected ? '' : item.label,
        // The whole slot (full bar height) is the tap target; only the
        // capsule inside it is highlighted.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: slotWidth,
            height: double.infinity,
            child: Center(
              child: SizedBox(
                width: pillWidth,
                height: FloatingNavBar.pillHeight,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  decoration: BoxDecoration(
                    // A soft tint of the accent, not a solid block of color.
                    color: colors.primary.withValues(
                      alpha: selected ? 0.16 : 0,
                    ),
                    borderRadius: BorderRadius.circular(
                      FloatingNavBar.pillHeight / 2,
                    ),
                  ),
                  clipBehavior: Clip.hardEdge,
                  // Lets the label lay out at full width while the capsule is
                  // still growing; the clip hides the overflow mid-animation.
                  child: OverflowBox(
                    // minWidth 0: otherwise the Row is stretched to the capsule width
                    // and its content sits at the left instead of the centre.
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, a) =>
                              ScaleTransition(scale: a, child: child),
                          child: Icon(
                            selected ? item.selectedIcon : item.icon,
                            key: ValueKey(selected),
                            color: fg,
                            size: FloatingNavBar.iconSize,
                          ),
                        ),
                        if (selected)
                          _FadeIn(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: FloatingNavBar.labelGap,
                              ),
                              child: Text(
                                item.label,
                                maxLines: 1,
                                softWrap: false,
                                style: FloatingNavBar.labelStyle.copyWith(
                                  color: fg,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades its child in once when it first appears.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: const Interval(0.3, 1, curve: Curves.easeOut),
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: child,
    );
  }
}

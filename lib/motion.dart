import 'package:flutter/material.dart';

const focusEaseOut = Cubic(.23, 1, .32, 1);
const focusSelectionTime = Duration(milliseconds: 200);
const focusPaneTime = Duration(milliseconds: 180);
const focusToggleTime = Duration(milliseconds: 260);

Color selectionTint(double position, int index, Color idle, Color active) =>
    Color.lerp(idle, active, 1 - (position - index).abs().clamp(0.0, 1.0))!;

/// Keeps the selection marker out of layout while its tint follows the label.
class SelectionTrack extends StatelessWidget {
  const SelectionTrack({
    super.key,
    required this.count,
    required this.selected,
    required this.color,
    required this.radius,
    required this.builder,
  });

  final int count;
  final int selected;
  final Color color;
  final double radius;
  final Widget Function(BuildContext context, double position) builder;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (selected < 0) return builder(context, -1);
    return TweenAnimationBuilder<double>(
      key: ValueKey(reduced),
      tween: Tween(end: selected.toDouble()),
      duration: reduced ? Duration.zero : focusSelectionTime,
      curve: focusEaseOut,
      builder: (context, position, marker) => Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: 1 / count,
                child: FractionalTranslation(
                  translation: Offset(
                    Directionality.of(context) == TextDirection.ltr
                        ? position
                        : -position,
                    0,
                  ),
                  child: marker,
                ),
              ),
            ),
          ),
          builder(context, position),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// Blends through the fixed viewport's background to keep charts and text
/// legible. Only the new pane accepts input during the transition.
class ExpandedPane extends StatelessWidget {
  const ExpandedPane({super.key, required this.child});

  final Widget child;

  static Widget _fade(Widget child, Animation<double> animation) =>
      FadeTransition(opacity: animation, child: child);

  @override
  Widget build(BuildContext context) => Expanded(
    child: MediaQuery.disableAnimationsOf(context)
        ? child
        : ClipRect(
            child: AnimatedSwitcher(
              duration: focusPaneTime,
              reverseDuration: const Duration(milliseconds: 60),
              switchInCurve: const Interval(1 / 3, 1, curve: focusEaseOut),
              switchOutCurve: const FlippedCurve(focusEaseOut),
              transitionBuilder: _fade,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [
                  if (previous.isNotEmpty) _pane(previous.last, active: false),
                  if (current != null) _pane(current, active: true),
                ],
              ),
              child: child,
            ),
          ),
  );

  static Widget _pane(Widget child, {required bool active}) => ExcludeFocus(
    key: child.key,
    excluding: !active,
    child: ExcludeSemantics(
      excluding: !active,
      child: IgnorePointer(ignoring: !active, child: child),
    ),
  );
}

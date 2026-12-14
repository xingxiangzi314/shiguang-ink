import 'package:flutter/material.dart';

import 'motion.dart';
import 'ui.dart';

class DockIcon extends StatefulWidget {
  const DockIcon({
    super.key,
    required this.label,
    required this.outline,
    required this.filled,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.progress,
  });

  final String label;
  final IconData outline, filled;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double? progress;

  @override
  State<DockIcon> createState() => _DockIconState();
}

class _DockIconState extends State<DockIcon>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );
  late double target = widget.selected ? 1 : 0;
  bool holding = false;

  void setHolding(bool value) {
    if (value != holding) setState(() => holding = value);
  }

  double startFill = 0, startLift = 0, peak = 0;

  double get fill {
    final t = focusEaseOut.transform((motion.value / .65).clamp(0.0, 1.0));
    return startFill + (target - startFill) * t;
  }

  double get lift {
    final t = motion.value;
    if (t < .35) {
      return startLift + (peak - startLift) * Curves.easeOut.transform(t / .35);
    }
    return peak * (1 - Curves.easeOutBack.transform((t - .35) / .65));
  }

  // Retarget from the rendered frame even when taps arrive mid-bounce.
  void animate(double amplitude) {
    startFill = fill;
    startLift = lift;
    target = widget.selected ? 1 : 0;
    peak = amplitude;
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.value = 1;
    } else {
      motion.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) motion.value = 1;
  }

  @override
  void didUpdateWidget(DockIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected)
      animate(widget.selected ? 1 : -.35);
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final expand = holding && !MediaQuery.disableAnimationsOf(context);
    final idle = colors.blend(0xff999999, 0xff888888);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressDown: widget.onLongPress == null
            ? null
            : (_) => setHolding(true),
        onLongPressCancel: widget.onLongPress == null
            ? null
            : () => setHolding(false),
        onLongPressEnd: widget.onLongPress == null
            ? null
            : (_) => setHolding(false),
        onLongPress: widget.onLongPress,
        onTap: () {
          if (widget.selected) animate(.55);
          widget.onTap();
        },
        child: Tooltip(
          message: widget.label,
          triggerMode: widget.onLongPress == null
              ? TooltipTriggerMode.longPress
              : TooltipTriggerMode.manual,
          child: SizedBox(
            height: 50,
            child: Center(
              child: AnimatedScale(
                scale: expand ? 1.72 : 1,
                alignment: const Alignment(0, .65),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : Duration(milliseconds: expand ? 480 : 200),
                curve: expand ? Curves.easeInOut : Curves.easeOutCubic,
                child: AnimatedBuilder(
                  animation: motion,
                  builder: (context, _) {
                    final weight = fill;
                    final bounce = lift;
                    return Transform.translate(
                      offset: Offset(0, -2 * bounce),
                      child: Transform.scale(
                        scale: 1 + .15 * bounce,
                        child: Stack(
                          key: ValueKey('dock-icon-${widget.label}'),
                          alignment: Alignment.center,
                          children: [
                            if (widget.progress case final progress?)
                              SizedBox.square(
                                dimension: 32,
                                child: CircularProgressIndicator(
                                  key: const ValueKey('dock-focus-progress'),
                                  semanticsLabel: '专注进度',
                                  value: progress,
                                  strokeWidth: 2.3,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: colors.line,
                                  color: colors.ink,
                                ),
                              ),

                            if (weight < 1)
                              Icon(
                                widget.outline,
                                size: widget.progress == null ? 26 : 23,
                                color: idle.withValues(alpha: 1 - weight),
                              ),
                            if (weight > 0)
                              Icon(
                                widget.filled,
                                size: widget.progress == null ? 26 : 23,
                                color: colors.ink.withValues(alpha: weight),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

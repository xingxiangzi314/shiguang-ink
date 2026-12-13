import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'haptics.dart';
import 'statistics.dart';
import 'ui.dart';

String monthlyFocusDuration(int ms) =>
    '${ms ~/ 3600000}小时${ms ~/ 60000 % 60}分钟';

class AnnualFocusChart extends StatefulWidget {
  final int year, initialMonth;
  final List<TrendPoint> points;
  const AnnualFocusChart({
    super.key,
    required this.year,
    required this.points,
    required this.initialMonth,
  });

  @override
  State<AnnualFocusChart> createState() => _AnnualFocusChartState();
}

class _AnnualFocusChartState extends State<AnnualFocusChart> {
  final scroll = ScrollController();
  late int selected = widget.initialMonth.clamp(1, 12) - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => centerMonth());
  }

  // Show whole months and keep the selected month centered away from the ends.
  double _monthWidth(double viewport) => viewport / (viewport >= 350 ? 5 : 3);

  void centerMonth({bool user = false}) {
    if (!mounted || !scroll.hasClients) return;
    final viewport = scroll.position.viewportDimension;
    final target = ((selected + .5) * _monthWidth(viewport) - viewport / 2)
        .clamp(0.0, scroll.position.maxScrollExtent)
        .toDouble();
    if (user) {
      if ((scroll.offset - target).abs() < .5) return;
      AppHaptics.light();
    }
    if (!user || MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final scale = _ChartScale(widget.points);
    final textStyle = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(fontSize: 9, color: p.muted);
    return SizedBox(
      key: const ValueKey('annual-trend-chart'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _AxisPainter(scale, textStyle, p.line),
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) => SingleChildScrollView(
                          key: const ValueKey('annual-trend-scroll'),
                          controller: scroll,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: 12 * _monthWidth(constraints.maxWidth),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  painter: _AnnualPainter(
                                    widget.points,
                                    scale,
                                    selected,
                                    p.blue,
                                    p.line,
                                    textStyle.copyWith(backgroundColor: p.card),
                                  ),
                                ),
                                Row(
                                  children: [
                                    for (var i = 0; i < 12; i++)
                                      Expanded(
                                        child: Semantics(
                                          label:
                                              '${widget.year}年${i + 1}月，${monthlyFocusDuration(widget.points[i].duration)}',
                                          button: true,
                                          selected: i == selected,
                                          child: Tooltip(
                                            message:
                                                '${i + 1}月 · ${monthlyFocusDuration(widget.points[i].duration)}',
                                            child: GestureDetector(
                                              key: ValueKey(
                                                'annual-trend-month-${i + 1}',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () {
                                                if (selected == i) return;
                                                AppHaptics.selection();
                                                setState(() => selected = i);
                                              },
                                              child: const SizedBox.expand(),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (widget.points.every((point) => point.duration == 0))
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Center(
                              child: Text(
                                '本年度暂无专注记录',
                                style: textStyle.copyWith(fontSize: 11),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onDoubleTap: () => centerMonth(user: true),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${widget.year}年${selected + 1}月 · ${monthlyFocusDuration(widget.points[selected].duration)}',
                key: const ValueKey('annual-trend-summary'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: p.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartScale {
  late final double step, maximum;
  _ChartScale(List<TrendPoint> points) {
    final high =
        points.fold<int>(0, (n, p) => math.max(n, p.duration)) / 3600000;
    final target = math.max(1.0, high / 3);
    final power = math
        .pow(10, (math.log(target) / math.ln10).floor())
        .toDouble();
    final unit = target / power;
    step =
        (unit <= 1
            ? 1
            : unit <= 2
            ? 2
            : unit <= 5
            ? 5
            : 10) *
        power;
    maximum = math.max(step, (high / step).ceil() * step);
  }
  double y(double hours, double height) =>
      24 + (1 - hours / maximum) * (height - 48);
}

void _chartText(
  Canvas canvas,
  String value,
  Offset at,
  TextStyle style, {
  bool centered = false,
}) {
  final text = TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset(at.dx - (centered ? text.width / 2 : 0), at.dy));
}

class _AxisPainter extends CustomPainter {
  final _ChartScale scale;
  final TextStyle style;
  final Color line;
  _AxisPainter(this.scale, this.style, this.line);
  @override
  void paint(Canvas canvas, Size size) {
    _chartText(canvas, '小时', const Offset(0, 0), style);
    for (var value = 0.0; value <= scale.maximum; value += scale.step) {
      _chartText(
        canvas,
        value.toInt().toString(),
        Offset(0, scale.y(value, size.height) - 6),
        style,
      );
    }
  }

  @override
  bool shouldRepaint(_AxisPainter old) =>
      old.scale.maximum != scale.maximum ||
      old.scale.step != scale.step ||
      old.style != style ||
      old.line != line;
}

class _AnnualPainter extends CustomPainter {
  final List<TrendPoint> points;
  final _ChartScale scale;
  final int selected;
  final Color blue, line;
  final TextStyle style;
  _AnnualPainter(
    this.points,
    this.scale,
    this.selected,
    this.blue,
    this.line,
    this.style,
  );
  @override
  void paint(Canvas canvas, Size size) {
    final baseline = scale.y(0, size.height);
    for (var value = 0.0; value <= scale.maximum; value += scale.step) {
      final y = scale.y(value, size.height);
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = line.withValues(alpha: .65)
          ..strokeWidth = .6,
      );
    }
    final step = size.width / points.length;
    final offsets = List.generate(
      12,
      (i) => Offset(
        (i + .5) * step,
        scale.y(points[i].duration / 3600000, size.height),
      ),
    );
    final curve = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 1; i < offsets.length; i++) {
      final previous = offsets[i - 1], current = offsets[i];
      curve.cubicTo(
        previous.dx + step * .4,
        previous.dy,
        current.dx - step * .4,
        current.dy,
        current.dx,
        current.dy,
      );
    }
    final fill = Path.from(curve)
      ..lineTo(offsets.last.dx, baseline)
      ..lineTo(offsets.first.dx, baseline)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [blue.withValues(alpha: .28), blue.withValues(alpha: .015)],
        ).createShader(Rect.fromLTWH(0, 24, size.width, size.height - 48)),
    );
    canvas.drawPath(
      curve,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < offsets.length; i++) {
      final position = offsets[i], point = points[i];
      if (i == selected) {
        canvas.drawLine(
          Offset(position.dx, 24),
          Offset(position.dx, baseline),
          Paint()
            ..color = blue.withValues(alpha: .14)
            ..strokeWidth = 1,
        );
        canvas.drawCircle(
          position,
          7,
          Paint()..color = blue.withValues(alpha: .14),
        );
      }
      canvas.drawCircle(
        position,
        i == selected ? 3.8 : 2.7,
        Paint()..color = blue,
      );
      if (point.duration > 0) {
        final label =
            '${point.duration ~/ 3600000}小时${point.duration ~/ 60000 % 60}分';
        // Put the label below a low point so it stays off the slope.
        final below =
            baseline - position.dy > 22 &&
            (i == 0 || offsets[i - 1].dy < position.dy) &&
            (i == offsets.length - 1 || offsets[i + 1].dy < position.dy);
        _chartText(
          canvas,
          label,
          Offset(position.dx, position.dy + (below ? 7 : -18)),
          style.copyWith(color: i == selected ? blue : style.color),
          centered: true,
        );
      }
      _chartText(
        canvas,
        '${i + 1}月',
        Offset(position.dx, size.height - 16),
        style,
        centered: true,
      );
    }
  }

  @override
  bool shouldRepaint(_AnnualPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.blue != blue ||
      old.line != line ||
      old.style != style;
}

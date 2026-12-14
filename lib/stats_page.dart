import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'calendar_picker.dart';
import 'controller.dart';
import 'heatmap_dialog.dart';
import 'models.dart';
import 'motion.dart';
import 'records_page.dart';
import 'statistics.dart';
import 'ui.dart';

class StatsPage extends StatefulWidget {
  final FocusController controller;
  final String? requestedDate;
  final int requestId;
  final VoidCallback onContinued;
  const StatsPage({
    super.key,
    required this.controller,
    required this.onContinued,
    this.requestedDate,
    this.requestId = 0,
  });
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  FocusPeriod period = FocusPeriod.day;
  late DateTime anchor =
      beijingParseDate(widget.requestedDate ?? '') ?? beijingNow();
  final scroll = ScrollController();
  FocusController get c => widget.controller;
  @override
  void didUpdateWidget(StatsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.requestId != widget.requestId &&
        widget.requestedDate != null) {
      anchor = beijingParseDate(widget.requestedDate!)!;
      period = FocusPeriod.day;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final list = PrimaryScrollController.maybeOf(context) ?? scroll;
        if (list.hasClients) list.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void changePeriod(int delta) {
    final date = PeriodRange.of(period, anchor).shift(period, delta);
    if (date.isAfter(beijingNow())) return;
    c.feedback();
    setState(() {
      anchor = dayStart(date);
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _content(context, compact: constraints.maxHeight < 716),
  );

  Widget _content(BuildContext context, {required bool compact}) {
    final list = PrimaryScrollController.maybeOf(context) ?? scroll;
    final gap = SizedBox(height: compact ? 9 : 14);
    final p = AppColors.of(context), stats = c.statistics;
    final range = PeriodRange.of(period, anchor), now = beijingNow();
    final total = stats.inRange(range);
    return PageLayout(
      storageKey: const PageStorageKey('stats-scroll'),
      controller: list,
      header: PageHeader(
        title: '统计数据',
        action: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderAction(
              key: const ValueKey('view-focus-heatmap'),
              icon: Icons.apps_rounded,
              label: '查看热力图',
              glyphSize: 24,
              onTap: _showFocusHeatmap,
            ),
            HeaderAction(
              painter: CalendarDayPainter(day: now.day, color: p.ink),
              label: '选择统计日期',
              glyphSize: 22,
              onTap: () => _pickDate(context),
            ),
          ],
        ),
      ),
      children: [
        Surface(
          key: const ValueKey('statistics-cumulative'),
          radius: 20,
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: compact ? 8 : 14,
          ),
          child: Column(
            children: [
              SectionTitle(
                '累计专注',
                fontSize: 15,
                spacing: compact ? 5 : 9,
                trailing: Text(
                  '连续 ${stats.streak} 天',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ),
              Row(
                children: [
                  _metric(
                    context,
                    '专注次数',
                    _rolling(
                      context,
                      c.state.sessions.length,
                      _value(context, c.state.sessions.length, '次'),
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                  const SizedBox(width: 8),
                  _metric(
                    context,
                    '专注时长',
                    _duration(context, stats.total),
                    flex: 13,
                  ),
                  const SizedBox(width: 8),
                  _metric(
                    context,
                    '日均时长',
                    _duration(context, stats.dailyAverage),
                    alignment: Alignment.centerRight,
                  ),
                ],
              ),
            ],
          ),
        ),
        gap,
        _distributionCard(context, range, now, total, compact: compact),
        gap,
        Surface(
          key: const ValueKey('statistics-heatmap'),
          radius: 20,
          padding: EdgeInsets.fromLTRB(
            18,
            compact ? 8 : 14,
            18,
            compact ? 5 : 8,
          ),
          child: Heatmap(
            year: anchor.year,
            days: stats.days,
            selected: dayStart(anchor),
            onSelected: (d) {
              c.feedback();
              setState(() {
                anchor = d;
                period = FocusPeriod.day;
              });
              if (list.hasClients) {
                if (MediaQuery.disableAnimationsOf(context)) {
                  list.jumpTo(0);
                } else {
                  list.animateTo(
                    0,
                    duration: focusToggleTime,
                    curve: focusEaseOut,
                  );
                }
              }
              c.message(
                '${dateText(d)} · ${durationText(stats.days[dayKey(d)] ?? 0)}',
              );
            },
          ),
        ),
        SizedBox(height: compact ? 4 : 9),
        FocusRecordsSection(
          controller: c,
          range: range,
          selectedDate: anchor,
          onContinued: widget.onContinued,
        ),
      ],
    );
  }

  Future<void> _showFocusHeatmap() async {
    c.feedback();
    await showFocusDialog<void>(
      context: context,
      builder: (context) =>
          FocusHeatmapDialog(days: c.statistics.days, selected: anchor),
    );
  }

  Widget _distributionCard(
    BuildContext context,
    PeriodRange range,
    DateTime now,
    int total, {
    required bool compact,
  }) {
    return Surface(
      key: const ValueKey('statistics-distribution'),
      radius: 20,
      padding: EdgeInsets.fromLTRB(18, compact ? 5 : 10, 18, compact ? 10 : 15),
      child: Column(
        children: [
          _distributionHeading(context, range, now),
          SizedBox(height: compact ? 3 : 6),
          FractionallySizedBox(
            widthFactor: .68,
            child: ChoiceBar<FocusPeriod>(
              key: const ValueKey('statistics-periods'),
              compact: true,
              values: FocusPeriod.values,
              selected: period,
              label: (v) => v.label,
              onChanged: (v) {
                if (period == v) return;
                setState(() {
                  period = v;
                });
              },
            ),
          ),
          SizedBox(height: compact ? 10 : 15),
          DistributionChart(
            compact: compact,
            legendKey: ValueKey((period, range.start)),
            items: c.statistics.distribution(range),
            total: total,
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = beijingNow();
    final date = await showFocusCalendar(
      context,
      initialDate: anchor.isAfter(now) ? now : anchor,
      firstDate: beijingCalendar(2000),
      lastDate: now,
    );
    if (date != null && mounted)
      setState(() {
        anchor = dayStart(date);
      });
  }

  Widget _distributionHeading(
    BuildContext context,
    PeriodRange range,
    DateTime now,
  ) {
    final p = AppColors.of(context);
    final end = range.end.subtract(const Duration(days: 1));
    final label = switch (period) {
      FocusPeriod.day => '${anchor.year}.${anchor.month}.${anchor.day}',
      FocusPeriod.week =>
        '${range.start.month}.${range.start.day}–${end.month}.${end.day}',
      FocusPeriod.month => '${anchor.year}年${anchor.month}月',
      FocusPeriod.year => '${anchor.year}年',
    };
    return LayoutBuilder(
      builder: (context, space) => Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: const Text(
                '专注时长分布',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: space.maxWidth * .50,
            child: Row(
              key: const ValueKey('statistics-date'),
              children: [
                IconButton(
                  tooltip: '上一周期',
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 36,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: Size.zero,
                    foregroundColor: p.ink,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => changePeriod(-1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 19),
                ),
                Expanded(
                  child: Tooltip(
                    message: range.title(period),
                    child: InkWell(
                      enableFeedback: false,
                      onTap: () => _pickDate(context),
                      child: SizedBox(
                        height: 36,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(fontSize: 11, color: p.ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下一周期',
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 36,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: Size.zero,
                    foregroundColor: p.ink,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: range.shift(period, 1).isAfter(now)
                      ? null
                      : () => changePeriod(1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String label,
    Widget value, {
    int flex = 10,
    Alignment alignment = Alignment.center,
  }) => Expanded(
    flex: flex,
    child: Column(
      children: [
        SizedBox(
          height: 27,
          child: Align(alignment: alignment, child: value),
        ),
        const SizedBox(height: 1),
        Align(
          alignment: alignment,
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: AppColors.of(context).muted),
          ),
        ),
      ],
    ),
  );
}

Widget _rolling(BuildContext context, int value, Widget child) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return ClipRect(
    child: AnimatedSwitcher(
      duration: focusToggleTime,
      reverseDuration: focusPaneTime,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) {
          final entering = animation.status != AnimationStatus.reverse;
          final t = entering
              ? focusEaseOut.transform(animation.value)
              : 1 - focusEaseOut.transform(1 - animation.value);
          return FractionalTranslation(
            translation: Offset(0, (entering ? 1 : -1) * (1 - t)),
            child: Opacity(opacity: t, child: child),
          );
        },
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    ),
  );
}

Widget _duration(BuildContext context, int ms, {double size = 20}) =>
    _rolling(context, ms, _durationValue(context, ms, size));

Widget _durationValue(BuildContext context, int ms, double size) {
  if (ms >= 3600000) {
    return HoursMinutesText(milliseconds: ms, numberSize: size, unitSize: 10);
  }
  if (ms > 0 && ms < 60000) {
    return _value(context, ms ~/ 1000, '秒', size: size);
  }
  return _value(context, ms ~/ 60000, '分钟', size: size);
}

Widget _value(
  BuildContext context,
  int count,
  String unit, {
  double size = 20,
}) => FittedBox(
  fit: BoxFit.scaleDown,
  child: Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$count',
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
        ),
        TextSpan(
          text: ' $unit',
          style: TextStyle(fontSize: 10, color: AppColors.of(context).muted),
        ),
      ],
    ),
  ),
);

class CalendarDayPainter extends CustomPainter {
  const CalendarDayPainter({required this.day, required this.color});

  final int day;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromLTRBR(2.6, 4.2, 21.4, 21.4, const Radius.circular(4.6)),
      pen,
    );
    for (final x in const [7.7, 16.3]) {
      canvas.drawLine(Offset(x, 2.35), Offset(x, 4.35), pen);
    }
    canvas.drawRRect(
      RRect.fromLTRBR(3.4, 4.45, 20.6, 7.3, const Radius.circular(1.6)),
      pen..style = PaintingStyle.fill,
    );
    final digits = TextPainter(
      text: TextSpan(
        text: '$day',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 10.5,
          letterSpacing: -.45,
          fontWeight: FontWeight.w700,
          height: 1,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    digits.paint(
      canvas,
      Offset(11.8 - digits.width / 2, 14.65 - digits.height / 2),
    );
    digits.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(CalendarDayPainter oldDelegate) =>
      oldDelegate.day != day || oldDelegate.color != color;
}

class DistributionChart extends StatefulWidget {
  final List<Distribution> items;
  final int total;
  final bool compact;
  final Key? legendKey;
  const DistributionChart({
    super.key,
    required this.items,
    required this.total,
    this.compact = false,
    this.legendKey,
  });

  @override
  State<DistributionChart> createState() => _DistributionChartState();
}

class _DistributionChartState extends State<DistributionChart> {
  // The legend must not inherit the outer statistics page's saved scroll offset.
  final _legendScroll = ScrollController(keepScrollOffset: false);
  late List<double> shares = _shares();

  List<double> _shares() => [
    for (final item in widget.items)
      widget.total > 0 ? item.duration / widget.total : 0.0,
  ];

  @override
  void didUpdateWidget(DistributionChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _shares();
    // Keep the tween target stable on unrelated timer ticks.
    if (!listEquals(shares, next)) shares = next;
  }

  @override
  void dispose() {
    _legendScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final items = widget.items;
    final textScale = MediaQuery.textScalerOf(context);
    final lineHeight = (textScale.scale(13) + textScale.scale(10)) * 1.2 + 5;
    return LayoutBuilder(
      builder: (context, box) {
        final diameter = math.min(
          widget.compact ? 104.0 : 120.0,
          box.maxWidth * .42,
        );
        final rowHeight = math.max(diameter / 3, lineHeight);
        return SizedBox(
          height: rowHeight * 3,
          child: Row(
            children: [
              SizedBox.square(
                key: const ValueKey('distribution-donut'),
                dimension: diameter,
                child: TweenAnimationBuilder<List<double>>(
                  tween: _ShareTween(shares),
                  duration: reduced ? Duration.zero : focusToggleTime,
                  curve: focusEaseOut,
                  builder: (context, values, child) => CustomPaint(
                    painter: _RingPainter(values, p),
                    child: child,
                  ),
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: .60,
                      child: _duration(context, widget.total, size: 21),
                    ),
                  ),
                ),
              ),
              SizedBox(width: box.maxWidth < 280 ? 12 : 20),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          '暂无专注记录',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      )
                    : ListView.builder(
                        key: widget.legendKey,
                        controller: _legendScroll,
                        shrinkWrap: true,
                        itemCount: items.length,
                        itemExtent: rowHeight,
                        padding: EdgeInsets.zero,
                        itemBuilder: (context, i) =>
                            _legend(items[i], shares[i], i, p),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _legend(Distribution item, double share, int index, AppColors p) {
    final percent = share * 100;
    final label = percent < 1
        ? '<1%'
        : percent > 99 && percent < 100
        ? '>99%'
        : '${percent.round()}%';
    return Row(
      key: ValueKey('distribution-task-${item.taskId}'),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _sliceColor(p, index),
          ),
          child: const SizedBox.square(dimension: 8),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  durationText(item.duration),
                  maxLines: 1,
                  style: TextStyle(color: p.muted, fontSize: 10, height: 1.2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _rolling(
          context,
          percent.round(),
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        ),
      ],
    );
  }
}

Color _sliceColor(AppColors p, int index) {
  const levels = [0.0, .32, .55, .74, .18, .44, .66];
  return Color.lerp(p.ink, p.card, levels[index % levels.length])!;
}

// Interpolate by visible rank, fading missing slices to zero on period changes.
class _ShareTween extends Tween<List<double>> {
  _ShareTween(List<double> shares) : super(end: shares);

  @override
  List<double> lerp(double t) {
    final a = begin!, b = end!;
    return List.generate(
      math.max(a.length, b.length),
      (i) =>
          (i < a.length ? a[i] * (1 - t) : 0.0) +
          (i < b.length ? b[i] * t : 0.0),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.values, this.colors);
  final List<double> values;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final thickness = outer * .27;
    final radius = outer - thickness / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    // Expose the empty track while slices grow from, or shrink back to, zero.
    final filled = values.fold<double>(0, (sum, share) => sum + share);
    if (filled < .999 || values.first >= 1) {
      canvas.drawCircle(
        center,
        radius,
        paint..color = filled < .999 ? colors.well : colors.ink,
      );
      if (values.isEmpty || values.first >= 1) return;
    }
    var angle = -math.pi / 2;
    for (final (index, share) in values.indexed) {
      final sweep = share * 2 * math.pi;
      if (sweep <= 0) continue;
      // Limit both gap and rounding to keep even very short tasks visible.
      final corner = math.min(1.6, sweep * radius / 8);
      final inset = math.min(1.2 + corner, sweep * radius / 4) / radius;
      final start = angle + inset;
      final arc = sweep - 2 * inset;
      final path = Path()
        ..arcTo(
          Rect.fromCircle(center: center, radius: outer - corner),
          start,
          arc,
          false,
        )
        ..arcTo(
          Rect.fromCircle(center: center, radius: outer - thickness + corner),
          start + arc,
          -arc,
          false,
        )
        ..close();
      paint.color = _sliceColor(colors, index);
      canvas.drawPath(path, paint..style = PaintingStyle.fill);
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2 * corner,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.colors != colors || !listEquals(old.values, values);
}

class Heatmap extends StatefulWidget {
  final int year;
  final Map<String, int> days;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;
  const Heatmap({
    super.key,
    required this.year,
    required this.days,
    required this.selected,
    required this.onSelected,
  });
  @override
  State<Heatmap> createState() => _HeatmapState();
}

class _HeatmapState extends State<Heatmap> {
  static const _gap = 3.0;
  // Use whole weeks across the viewport, including both ends of the year.
  double _weekWidth(double width) => width / math.max(1, (width / 17).round());
  final scroll = ScrollController(keepScrollOffset: false);
  int get year => widget.year;
  Map<String, int> get days => widget.days;
  DateTime get selected => widget.selected;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => revealSelected());
  }

  @override
  void didUpdateWidget(Heatmap old) {
    super.didUpdateWidget(old);
    if (old.year != year || dayKey(old.selected) != dayKey(selected)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => revealSelected());
    }
  }

  void revealSelected() {
    if (!mounted || !scroll.hasClients) return;
    final first = beijingCalendar(year);
    final start = beijingCalendar(year, 1, 2 - first.weekday);
    final week = selected.difference(start).inDays ~/ 7;
    final viewport = scroll.position.viewportDimension;
    if (viewport <= 0) return;
    final pitch = _weekWidth(viewport);
    final halfView = (viewport / pitch).round() ~/ 2;
    final offset = ((week - halfView) * pitch)
        .clamp(0.0, scroll.position.maxScrollExtent)
        .toDouble();
    scroll.jumpTo(offset);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context),
        first = beijingCalendar(year),
        last = beijingCalendar(year + 1),
        now = dayStart(beijingNow());
    final start = beijingCalendar(year, 1, 2 - first.weekday);
    final count = (last.difference(start).inDays / 7).ceil();
    return LayoutBuilder(
      builder: (context, space) {
        final pitch = _weekWidth(space.maxWidth);
        return SingleChildScrollView(
          controller: scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var week = 0; week < count; week++)
                SizedBox(
                  width: pitch,
                  child: Column(
                    children: [
                      for (var day = 0; day < 7; day++)
                        _cell(
                          beijingCalendar(
                            start.year,
                            start.month,
                            start.day + week * 7 + day,
                          ),
                          now,
                          p,
                          pitch,
                        ),
                      SizedBox(
                        height: 18,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Text(
                            _monthLabel(start, week),
                            style: TextStyle(fontSize: 8, color: p.muted),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _monthLabel(DateTime start, int week) {
    for (var day = 0; day < 7; day++) {
      final date = beijingCalendar(
        start.year,
        start.month,
        start.day + week * 7 + day,
      );
      if (date.year == year && date.day == 1) return '${date.month}月';
    }
    return '';
  }

  Widget _cell(DateTime date, DateTime now, AppColors p, double pitch) {
    final inYear = date.year == year,
        future = date.isAfter(now),
        ms = days[dayKey(date)] ?? 0;
    return SizedBox.square(
      dimension: pitch,
      child: Semantics(
        button: inYear && !future,
        label: '${dateText(date)}，${durationText(ms)}',
        selected: date == selected,
        child: Tooltip(
          message: inYear ? '${dateText(date)} · ${durationText(ms)}' : '',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: inYear && !future ? () => widget.onSelected(date) : null,
            child: Container(
              margin: const EdgeInsets.all(_gap / 2),
              decoration: BoxDecoration(
                color: !inYear
                    ? Colors.transparent
                    : future
                    ? p.well.withValues(alpha: .4)
                    : focusHeatmapColor(ms, p),
                borderRadius: BorderRadius.circular(3),
                border: inYear && date == selected
                    ? Border.all(color: p.blue, width: 1.5)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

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
        _content(context, compact: constraints.maxHeight < 700),
  );

  Widget _content(BuildContext context, {required bool compact}) {
    final list = PrimaryScrollController.maybeOf(context) ?? scroll;
    final gap = SizedBox(height: compact ? 8 : 12);
    final p = AppColors.of(context), stats = c.statistics;
    final range = PeriodRange.of(period, anchor), now = beijingNow();
    final total = stats.inRange(range);
    return PageLayout(
      storageKey: const PageStorageKey('stats-scroll'),
      controller: list,
      header: PageHeader(
        title: '统计数据',
        action: HeaderAction(
          icon: Icons.calendar_today_outlined,
          label: '选择统计日期',
          glyphSize: 22,
          onTap: () => _pickDate(context),
        ),
      ),
      children: [
        Surface(
          key: const ValueKey('statistics-cumulative'),
          radius: 20,
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: compact ? 10 : 14,
          ),
          child: Column(
            children: [
              SectionTitle(
                '累计专注',
                fontSize: 15,
                spacing: compact ? 6 : 10,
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
                    _value(context, c.state.sessions.length, '次'),
                  ),
                  _metric(context, '专注时长', _duration(context, stats.total)),
                  _metric(
                    context,
                    '日均时长',
                    _duration(context, stats.dailyAverage),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap,
        _distributionCard(context, range, now, total),
        gap,
        Surface(
          key: const ValueKey('statistics-heatmap'),
          radius: 20,
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: compact ? 8 : 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                '${anchor.year} 年专注热力图',
                fontSize: 15,
                spacing: compact ? 4 : 7,
                trailing: Material(
                  color: p.well,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: const ValueKey('view-focus-heatmap'),
                    onTap: _showFocusHeatmap,
                    enableFeedback: false,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Text(
                        '查看热力图',
                        style: TextStyle(fontSize: 11, color: p.ink),
                      ),
                    ),
                  ),
                ),
              ),
              Heatmap(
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
            ],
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
    await showDialog<void>(
      context: context,
      builder: (context) =>
          FocusHeatmapDialog(days: c.statistics.days, selected: anchor),
    );
  }

  Widget _distributionCard(
    BuildContext context,
    PeriodRange range,
    DateTime now,
    int total,
  ) {
    return Surface(
      key: const ValueKey('statistics-distribution'),
      radius: 20,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
      child: Column(
        children: [
          _distributionHeading(context, range, now),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _duration(context, total, size: 22),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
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
            ],
          ),
          const SizedBox(height: 10),
          DistributionChart(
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

  Widget _metric(BuildContext context, String label, Widget value) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: AppColors.of(context).muted),
        ),
        const SizedBox(height: 3),
        SizedBox(height: 27, child: Center(child: value)),
      ],
    ),
  );

  Widget _duration(BuildContext context, int ms, {double size = 20}) {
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
}

class DistributionChart extends StatelessWidget {
  final List<Distribution> items;
  final int total;
  const DistributionChart({
    super.key,
    required this.items,
    required this.total,
  });
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Text('暂无专注记录', style: TextStyle(color: p.muted, fontSize: 12)),
      );
    }
    final rowHeight = math.max(
      30.0,
      MediaQuery.textScalerOf(context).scale(13) * 1.6 + 8,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: rowHeight * 3),
      child: SingleChildScrollView(
        primary: false,
        child: Column(
          children: [
            for (final (i, item) in items.indexed)
              SizedBox(
                height: rowHeight,
                key: ValueKey('distribution-task-${item.taskId}'),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: LinearProgressIndicator(
                        value: total > 0 ? item.duration / total : 0,
                        minHeight: 8,
                        color: Color.lerp(
                          p.ink,
                          p.card,
                          math.min(i * .20, .60),
                        ),
                        backgroundColor: p.well,
                        borderRadius: BorderRadius.circular(6),
                        semanticsLabel: item.title,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          durationText(item.duration),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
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
    );
  }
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
  static const _weekWidth = 15.0;
  final scroll = ScrollController();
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
    final halfView = (scroll.position.viewportDimension / (2 * _weekWidth))
        .floor();
    final offset = ((week - halfView) * _weekWidth)
        .clamp(0.0, scroll.position.maxScrollExtent)
        .toDouble();
    scroll.jumpTo(offset);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Color levelColor(int ms, AppColors p) {
    return focusHeatmapColor(ms, p);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context),
        first = beijingCalendar(year),
        last = beijingCalendar(year + 1),
        now = dayStart(beijingNow());
    final start = beijingCalendar(year, 1, 2 - first.weekday);
    final count = (last.difference(start).inDays / 7).ceil();
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 18, right: 7),
              child: Column(
                children: [
                  for (var day = 0; day < 7; day++)
                    SizedBox(
                      height: 15,
                      child: Text(
                        day.isEven
                            ? ['一', '二', '三', '四', '五', '六', '日'][day]
                            : '',
                        style: TextStyle(fontSize: 8, color: p.muted),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              // Keep the first and last visible weeks intact at either scroll limit.
              child: LayoutBuilder(
                builder: (context, space) => Padding(
                  padding: EdgeInsets.only(left: space.maxWidth % _weekWidth),
                  child: SingleChildScrollView(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var week = 0; week < count; week++)
                          Column(
                            children: [
                              SizedBox(
                                height: 18,
                                width: _weekWidth,
                                child: Text(
                                  _monthLabel(start, week),
                                  style: TextStyle(fontSize: 7, color: p.muted),
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                ),
                              ),
                              for (var day = 0; day < 7; day++)
                                _cell(
                                  context,
                                  beijingCalendar(
                                    start.year,
                                    start.month,
                                    start.day + week * 7 + day,
                                  ),
                                  now,
                                  p,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('少', style: TextStyle(fontSize: 9, color: p.muted)),
            const SizedBox(width: 6),
            for (final ms in heatmapSamples)
              Padding(
                padding: const EdgeInsets.only(right: 3),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: levelColor(ms, p),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            const SizedBox(width: 3),
            Text('多', style: TextStyle(fontSize: 9, color: p.muted)),
          ],
        ),
      ],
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

  Widget _cell(BuildContext context, DateTime date, DateTime now, AppColors p) {
    final inYear = date.year == year,
        future = date.isAfter(now),
        ms = days[dayKey(date)] ?? 0;
    return Padding(
      padding: const EdgeInsets.only(right: 3, bottom: 3),
      child: Semantics(
        button: inYear && !future,
        label: '${dateText(date)}，${durationText(ms)}',
        selected: date == selected,
        child: Tooltip(
          message: inYear ? '${dateText(date)} · ${durationText(ms)}' : '',
          child: GestureDetector(
            onTap: inYear && !future ? () => widget.onSelected(date) : null,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: !inYear
                    ? Colors.transparent
                    : future
                    ? p.well.withValues(alpha: .4)
                    : levelColor(ms, p),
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

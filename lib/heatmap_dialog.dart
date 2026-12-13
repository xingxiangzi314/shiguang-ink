import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';
import 'motion.dart';
import 'annual_focus_chart.dart';
import 'statistics.dart';
import 'haptics.dart';
import 'ui.dart';

Color focusHeatmapColor(int milliseconds, AppColors colors) => milliseconds <= 0
    ? colors.well
    : Color.alphaBlend(
        colors.blue.withValues(
          alpha: heatmapOpacity[heatmapLevel(milliseconds)],
        ),
        colors.card,
      );

String heatmapCellDuration(int milliseconds) {
  if (milliseconds <= 0) return '0m';
  if (milliseconds < 60000) return '${milliseconds ~/ 1000}s';
  if (milliseconds < 3600000) return '${milliseconds ~/ 60000}m';
  return '${(milliseconds / 3600000).toStringAsFixed(1)}h';
}

class FocusHeatmapDialog extends StatefulWidget {
  final Map<String, int> days;
  final DateTime selected;
  final DateTime? now;
  const FocusHeatmapDialog({
    super.key,
    required this.days,
    required this.selected,
    this.now,
  });

  @override
  State<FocusHeatmapDialog> createState() => _FocusHeatmapDialogState();
}

class _FocusHeatmapDialogState extends State<FocusHeatmapDialog> {
  late DateTime selected = dayStart(widget.selected);
  late DateTime month = beijingCalendar(selected.year, selected.month);
  bool showTrend = false;
  DateTime get today => dayStart(widget.now ?? beijingNow());

  void changeMonth(int delta) {
    setState(() {
      month = beijingCalendar(month.year, month.month + delta);
      final lastDay = beijingCalendar(month.year, month.month + 1, 0).day;
      selected = beijingCalendar(
        month.year,
        month.month,
        math.min(selected.day, lastDay),
      );
      if (selected.isAfter(today)) selected = today;
    });
  }

  void changeYear(int delta) {
    setState(() {
      final year = month.year + delta;
      final monthNumber = year == today.year
          ? math.min(month.month, today.month)
          : month.month;
      month = beijingCalendar(year, monthNumber);
      final lastDay = beijingCalendar(year, monthNumber + 1, 0).day;
      selected = beijingCalendar(
        year,
        monthNumber,
        math.min(selected.day, lastDay),
      );
      if (selected.isAfter(today)) selected = today;
    });
  }

  List<TrendPoint> get yearPoints {
    final totals = List<int>.filled(12, 0);
    for (final entry in widget.days.entries) {
      if (!entry.key.startsWith('${month.year}-')) continue;
      final index = int.tryParse(entry.key.substring(5, 7));
      if (index != null && index >= 1 && index <= 12)
        totals[index - 1] += entry.value;
    }
    return List.generate(
      12,
      (index) => TrendPoint('${index + 1}', totals[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final lastDay = beijingCalendar(month.year, month.month + 1, 0).day;
    final leading = month.weekday - 1;
    final weeks = ((leading + lastDay) / 7).ceil();
    final values = widget.days.entries.where(
      (entry) => entry.key.startsWith(
        showTrend
            ? '${month.year}-'
            : '${month.year}-${month.month.toString().padLeft(2, '0')}-',
      ),
    );
    final total = values.fold<int>(0, (sum, entry) => sum + entry.value);
    final focusedDays = values.where((entry) => entry.value > 0).length;
    final currentMonth = beijingCalendar(today.year, today.month);
    final media = MediaQuery.of(context);
    final availableHeight = math.max(
      0.0,
      media.size.height -
          media.viewInsets.vertical -
          media.padding.vertical -
          48,
    );
    final dialogHeight = math.min(448.0, availableHeight);
    return Dialog(
      key: const ValueKey('focus-heatmap-dialog'),
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SizedBox(
          key: const ValueKey('focus-records-dialog-frame'),
          height: dialogHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 180,
                          child: ChoiceBar<bool>(
                            key: const ValueKey('focus-records-view-mode'),
                            compact: true,
                            values: const [false, true],
                            selected: showTrend,
                            label: (v) => v ? '趋势图' : '热力图',
                            icon: (v) => v
                                ? Icons.show_chart_rounded
                                : Icons.grid_view_rounded,
                            onChanged: (v) => setState(() => showTrend = v),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭热力图',
                      onPressed: () => Navigator.pop(context),
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.close_rounded, size: 19, color: p.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _monthArrow(
                      p,
                      showTrend ? '上一年' : '上个月',
                      Icons.chevron_left_rounded,
                      month.isAfter(beijingCalendar(2000)) &&
                              (!showTrend || month.year > 2000)
                          ? () => showTrend ? changeYear(-1) : changeMonth(-1)
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        showTrend
                            ? '${month.year}年'
                            : '${month.year}年${month.month}月',
                        key: const ValueKey('heatmap-month'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: p.ink,
                        ),
                      ),
                    ),
                    _monthArrow(
                      p,
                      showTrend ? '下一年' : '下个月',
                      Icons.chevron_right_rounded,
                      (showTrend
                              ? month.year < today.year
                              : month.isBefore(currentMonth))
                          ? () => showTrend ? changeYear(1) : changeMonth(1)
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '累计 ${hoursMinutesText(total)}',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          color: p.muted,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '·',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          color: p.muted,
                        ),
                      ),
                    ),
                    Text(
                      '专注 $focusedDays 天',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ExpandedPane(
                  child: showTrend
                      ? KeyedSubtree(
                          key: const ValueKey('dialog-trend-pane'),
                          child: AnnualFocusChart(
                            key: ValueKey('dialog-annual-${month.year}'),
                            year: month.year,
                            initialMonth: month.month,
                            points: yearPoints,
                          ),
                        )
                      : _monthView(lastDay, leading, weeks),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 12,
                  child: showTrend
                      ? Text(
                          '按月汇总，点击月份查看时长',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.3,
                            color: p.muted,
                          ),
                        )
                      : _legend(p),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthView(int lastDay, int leading, int weeks) {
    final p = AppColors.of(context);
    return Column(
      key: const ValueKey('focus-records-month-view'),
      children: [
        Row(
          children: [
            for (final weekday in ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Text(
                  weekday,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, height: 1.3, color: p.muted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, space) {
              const gap = 5.0;
              final cellWidth = (space.maxWidth - gap * 6) / 7;
              final labelHeight =
                  (MediaQuery.textScalerOf(context).scale(9) * 1.2)
                      .ceilToDouble() +
                  2;
              final height = math.max(
                space.maxHeight,
                (24 + labelHeight) * weeks + gap * (weeks - 1),
              );
              final cellHeight =
                  (height - gap * (weeks - 1)) / weeks - labelHeight;
              return SingleChildScrollView(
                key: const ValueKey('month-calendar-scroll'),
                child: SizedBox(
                  height: height,
                  child: Column(
                    children: [
                      for (var week = 0; week < weeks; week++) ...[
                        if (week > 0) const SizedBox(height: gap),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var weekday = 0; weekday < 7; weekday++) ...[
                              if (weekday > 0) const SizedBox(width: gap),
                              SizedBox(
                                width: cellWidth,
                                child: _dayCell(
                                  context,
                                  week * 7 + weekday - leading + 1,
                                  lastDay,
                                  cellWidth,
                                  cellHeight,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _legend(AppColors p) => Row(
    children: [
      Text(
        'h 小时 · m 分钟',
        style: TextStyle(color: p.muted, fontSize: 9, height: 1.3),
      ),
      const Spacer(),
      Text('少', style: TextStyle(color: p.muted, fontSize: 9, height: 1.3)),
      const SizedBox(width: 5),
      for (final sample in heatmapSamples)
        Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            color: focusHeatmapColor(sample, p),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      Text('多', style: TextStyle(color: p.muted, fontSize: 9, height: 1.3)),
    ],
  );

  Widget _monthArrow(
    AppColors p,
    String label,
    IconData icon,
    VoidCallback? onTap,
  ) => IconButton(
    tooltip: label,
    onPressed: onTap,
    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      backgroundColor: onTap == null ? p.well : p.blueSoft,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(
      icon,
      size: 21,
      color: onTap == null ? p.muted.withValues(alpha: .4) : p.blue,
    ),
  );

  Widget _dayCell(
    BuildContext context,
    int day,
    int lastDay,
    double size,
    double cellHeight,
  ) {
    if (day < 1 || day > lastDay) return const SizedBox.shrink();
    final p = AppColors.of(context);
    final date = beijingCalendar(month.year, month.month, day);
    final ms = widget.days[dayKey(date)] ?? 0;
    final future = date.isAfter(today);
    final isSelected = date == selected;
    final color = focusHeatmapColor(ms, p);
    final ink = ms == 0
        ? p.muted
        : color.computeLuminance() > .179
        ? Colors.black
        : Colors.white;
    return Semantics(
      button: !future,
      selected: isSelected,
      label: '${dateText(date, year: true)}，${durationText(ms)}',
      child: Tooltip(
        message: '${dateText(date)} · ${durationText(ms)}',
        child: GestureDetector(
          onTap: future
              ? null
              : () {
                  if (selected == date) return;
                  AppHaptics.selection();
                  setState(() => selected = date);
                },
          child: Opacity(
            opacity: future ? .45 : 1,
            child: Column(
              children: [
                Container(
                  key: ValueKey('month-heatmap-${dayKey(date)}'),
                  width: size,
                  height: cellHeight,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected
                        ? Border.all(color: p.blue, width: 1.7)
                        : date == today
                        ? Border.all(
                            color: p.blue.withValues(alpha: .55),
                            width: 1,
                          )
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      heatmapCellDuration(ms),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: ms > 0
                            ? FontWeight.w600
                            : FontWeight.normal,
                        height: 1.2,
                        color: ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.2,
                    color: isSelected ? p.blueText : p.muted,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

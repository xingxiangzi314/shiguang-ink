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
    final totalText = switch (total) {
      0 => '0 分钟',
      < 3600000 => durationText(total),
      _ => hoursMinutesText(total),
    };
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SizedBox(
          key: const ValueKey('focus-records-dialog-frame'),
          height: dialogHeight,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: 188,
                          child: ChoiceBar<bool>(
                            key: const ValueKey('focus-records-view-mode'),
                            compact: true,
                            verticalPadding: 7,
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
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: '关闭热力图',
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: p.well,
                          foregroundColor: p.muted,
                          fixedSize: const Size.square(32),
                          minimumSize: Size.zero,
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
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
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: p.muted, fontSize: 11, height: 1.4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('累计 $totalText'),
                        const Text('   ·   '),
                        Text('专注 $focusedDays 天'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthView(int lastDay, int leading, int weeks) {
    final p = AppColors.of(context);
    final duration = widget.days[dayKey(selected)] ?? 0;
    const gap = 5.0;
    return Column(
      key: const ValueKey('focus-records-month-view'),
      children: [
        Row(
          spacing: gap,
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
        const SizedBox(height: 7),
        Expanded(
          child: LayoutBuilder(
            builder: (context, space) {
              final height = math.max(
                space.maxHeight,
                34.0 * weeks + gap * (weeks - 1),
              );
              return SingleChildScrollView(
                key: const ValueKey('month-calendar-scroll'),
                child: SizedBox(
                  height: height,
                  child: Column(
                    spacing: gap,
                    children: [
                      for (var week = 0; week < weeks; week++)
                        Expanded(
                          child: Row(
                            spacing: gap,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var weekday = 0; weekday < 7; weekday++)
                                Expanded(
                                  child: _dayCell(
                                    context,
                                    week * 7 + weekday - leading + 1,
                                    lastDay,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${selected.month}月${selected.day}日 · ${duration == 0 ? '暂无专注' : durationText(duration)}',
            key: const ValueKey('month-focus-summary'),
            style: TextStyle(
              color: p.ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthArrow(
    AppColors p,
    String label,
    IconData icon,
    VoidCallback? onTap,
  ) => IconButton(
    tooltip: label,
    onPressed: onTap,
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(
      icon,
      size: 21,
      color: onTap == null ? p.muted.withValues(alpha: .4) : p.ink,
    ),
  );

  Widget _dayCell(BuildContext context, int day, int lastDay) {
    if (day < 1 || day > lastDay) return const SizedBox.shrink();
    final p = AppColors.of(context);
    final date = beijingCalendar(month.year, month.month, day);
    final ms = widget.days[dayKey(date)] ?? 0;
    final future = date.isAfter(today);
    final isSelected = date == selected;
    final color = focusHeatmapColor(ms, p);
    final outline = heatmapLevel(ms) >= 4 ? p.card : p.ink;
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
          child: Container(
            key: ValueKey('month-heatmap-${dayKey(date)}'),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: future ? p.well.withValues(alpha: .4) : color,
              borderRadius: BorderRadius.circular(9),
              boxShadow: isSelected && outline == p.card
                  ? [BoxShadow(color: p.ink, spreadRadius: 1)]
                  : null,
              border: isSelected
                  ? Border.all(color: outline, width: 1.7)
                  : date == today
                  ? Border.all(color: outline.withValues(alpha: .55))
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: ms > 0 || isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: future
                          ? p.muted.withValues(alpha: .55)
                          : isSelected && ms == 0
                          ? p.ink
                          : ink,
                    ),
                  ),
                  if (ms > 0)
                    Text(
                      heatmapCellDuration(ms),
                      style: TextStyle(fontSize: 10, height: 1.25, color: ink),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'haptics.dart';
import 'models.dart';
import 'statistics.dart';
import 'ui.dart';

Future<void> showDayTimeline(
  BuildContext context,
  FocusStatistics stats,
  DateTime date,
) => showInputSheet<void>(
  context: context,
  builder: (_) => _TimelineSheet(stats: stats, initial: date),
);

class _TimelineSheet extends StatefulWidget {
  const _TimelineSheet({required this.stats, required this.initial});
  final FocusStatistics stats;
  final DateTime initial;
  @override
  State<_TimelineSheet> createState() => _TimelineSheetState();
}

class _TimelineSheetState extends State<_TimelineSheet> {
  late DateTime date = dayStart(widget.initial);
  late DayTimeline data = widget.stats.timeline(date);
  late int index = math.max(0, data.slices.length - 1);
  void shift(int delta) {
    AppHaptics.selection();
    setState(() {
      date = date.add(Duration(days: delta));
      data = widget.stats.timeline(date);
      index = math.max(0, data.slices.length - 1);
    });
  }

  void select(int next) {
    if (next == index) return;
    AppHaptics.selection();
    setState(() => index = next);
  }

  String hour(int value) => '${value.toString().padLeft(2, '0')}:00';
  String window(int? h) => h == null ? '—' : '${hour(h)} – ${hour(h + 1)}';

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final muted = TextStyle(fontSize: 12, color: p.muted);
    final slices = data.slices;
    final selected = slices.isEmpty ? null : slices[index];
    Widget summary(String label, int? h) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              window(h),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              '专注时间轴',
              spacing: 4,
              trailing: IconButton(
                tooltip: '关闭时间轴',
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: '前一天',
                  onPressed: date.isAfter(beijingCalendar(2000))
                      ? () => shift(-1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    dateText(date, year: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: '后一天',
                  onPressed: date.isBefore(dayStart(beijingNow()))
                      ? () => shift(1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, box) {
                void pick(double x) => select(data.nearest(x / box.maxWidth));
                return GestureDetector(
                  key: const ValueKey('day-time-track'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: selected == null
                      ? null
                      : (event) => pick(event.localPosition.dx),
                  onHorizontalDragUpdate: selected == null
                      ? null
                      : (event) => pick(event.localPosition.dx),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: CustomPaint(painter: _DayTrack(data, index, p)),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final h in ['00', '06', '12', '18', '24'])
                            Text(h, style: muted),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: p.well,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 15),
              child: selected == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('当天暂无专注记录')),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${timeText(selected.start)} – ${selected.end == data.start + DayTimeline.day ? '24:00' : timeText(selected.end)}',
                                style: muted,
                              ),
                            ),
                            IconButton(
                              tooltip: '上一段',
                              onPressed: index > 0
                                  ? () => select(index - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Text(
                              '${index + 1} / ${slices.length}',
                              style: muted,
                            ),
                            IconButton(
                              tooltip: '下一段',
                              onPressed: index + 1 < slices.length
                                  ? () => select(index + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
                            ),
                          ],
                        ),
                        Text(
                          selected.record.goalTitle,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (selected.record.goal.isNotEmpty)
                              selected.record.title,
                            durationText(selected.end - selected.start),
                          ].join(' · '),
                          style: muted,
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                summary('当天最专注', data.peakHour),
                const SizedBox(width: 16),
                summary('历史最常专注', widget.stats.frequentHour),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayTrack extends CustomPainter {
  _DayTrack(this.data, this.selected, this.colors);
  final DayTimeline data;
  final int selected;
  final AppColors colors;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colors.well;
    final unit = size.width / DayTimeline.day;
    void bar(double x, double w, double h, double radius) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, w, h),
          Radius.circular(radius),
        ),
        paint,
      );
    }

    bar(0, size.width, 26, 7);
    for (int i = 1; i < 24; i++) {
      paint.color = colors.card;
      final x = size.width * i / 24;
      canvas.drawLine(Offset(x, 11), Offset(x, 37), paint..strokeWidth = 1);
    }
    void draw(int i, bool active) {
      final s = data.slices[i];
      final w = math.max(3.0, (s.end - s.start) * unit);
      final x = (((s.start + s.end) / 2 - data.start) * unit - w / 2)
          .clamp(0.0, math.max(0.0, size.width - w))
          .toDouble();
      paint.color = active
          ? colors.ink
          : Color.lerp(colors.ink, colors.card, .35 + (i % 3) * .12)!;
      bar(x, w, active ? 38 : 26, 4);
    }

    for (var i = 0; i < data.slices.length; i++) {
      if (i != selected) draw(i, false);
    }
    if (data.slices.isNotEmpty) draw(selected, true);
  }

  @override
  bool shouldRepaint(_DayTrack old) =>
      old.data != data || old.selected != selected || old.colors != colors;
}

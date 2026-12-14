import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import 'haptics.dart';
import 'models.dart';
import 'statistics.dart';
import 'ui.dart';

Future<void> showDayTimeline(
  BuildContext context,
  FocusStatistics stats,
  DateTime date,
) => Navigator.of(context).push<void>(
  CupertinoPageRoute<void>(
    builder: (_) => DayTimelinePage(stats: stats, initial: date),
  ),
);

class DayTimelinePage extends StatefulWidget {
  const DayTimelinePage({
    super.key,
    required this.stats,
    required this.initial,
  });
  final FocusStatistics stats;
  final DateTime initial;
  @override
  State<DayTimelinePage> createState() => _DayTimelinePageState();
}

class _DayTimelinePageState extends State<DayTimelinePage> {
  final scroll = ScrollController();
  late DateTime date = dayStart(widget.initial);
  late DayTimeline data = widget.stats.timeline(date);
  int index = 0;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void shift(int delta) {
    AppHaptics.selection();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      date = date.add(Duration(days: delta));
      data = widget.stats.timeline(date);
      index = 0;
    });
  }

  void select(int next, double center, {bool drag = false}) {
    if (next != index) {
      AppHaptics.selection();
      setState(() => index = next);
    }
    if (!scroll.hasClients) return;
    final position = scroll.position;
    final y = (center - position.viewportDimension / 2)
        .clamp(0.0, position.maxScrollExtent)
        .toDouble();
    if (drag || MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(y);
    } else {
      scroll.animateTo(
        y,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String hour(int h) => h.toString().padLeft(2, '0');
  String window(int? h) =>
      h == null ? '—' : '${hour(h)}:00 – ${hour(h + 1)}:00';

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final extent = 46.0 + 62 * math.max(1.0, scale);
    return Scaffold(
      appBar: secondaryPageBar(context, '专注时间轴'),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxHeight < 498 || scale > 1.45;
                  return Column(
                    children: [
                      _dateBar(),
                      if (!compact) ...[
                        const SizedBox(height: 6),
                        _summary(context),
                        const SizedBox(height: 18),
                      ],
                      Expanded(
                        child: data.slices.isEmpty
                            ? const Center(child: Text('当天暂无专注记录'))
                            : _timeline(extent),
                      ),
                      if (compact) _summary(context, compact: true),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateBar() => Row(
    children: [
      IconButton(
        tooltip: '前一天',
        onPressed: date.isAfter(beijingCalendar(2000)) ? () => shift(-1) : null,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            dateText(date, year: true),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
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
  );

  Widget _summary(BuildContext context, {bool compact = false}) {
    final total = data.slices.fold<int>(
      0,
      (sum, part) => sum + part.end - part.start,
    );
    final muted = TextStyle(fontSize: 12, color: AppColors.of(context).muted);
    if (compact)
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${durationText(total)}   ·   当天最专注 ${window(data.peakHour)}   ·   历史最常专注 ${window(widget.stats.frequentHour)}',
          style: muted,
        ),
      );
    Widget peak(String label, int? h) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted),
          const SizedBox(height: 4),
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
    return Surface(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        children: [
          Row(
            children: [
              Text('当天专注', style: muted),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      durationText(total),
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              peak('当天最专注', data.peakHour),
              const SizedBox(width: 12),
              peak('历史最常专注', widget.stats.frequentHour),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timeline(double extent) => LayoutBuilder(
    builder: (context, box) {
      final parts = data.slices;
      final height = math.max(box.maxHeight, extent * parts.length);
      // Keep each card level with its time marker where space allows. Reserve a
      // full slot for each remaining record, including bursts close to midnight.
      final tops = <double>[];
      for (final (i, part) in parts.indexed) {
        final fraction =
            ((part.start + part.end) / 2 - data.start) / DayTimeline.day;
        final target = 12 + fraction * (height - 24) - extent / 2;
        final minTop = tops.isEmpty ? 0.0 : tops.last + extent;
        tops.add(
          target
              .clamp(
                minTop,
                math.max(minTop, height - (parts.length - i) * extent),
              )
              .toDouble(),
        );
      }
      void pick(int i, bool drag) =>
          select(i, tops[i] + extent / 2, drag: drag);
      return SingleChildScrollView(
        controller: scroll,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: 56,
                child: _DayTrack(data: data, index: index, onPick: pick),
              ),
              for (final (i, part) in parts.indexed)
                Positioned(
                  top: tops[i] + 4,
                  left: 68,
                  right: 0,
                  height: extent - 8,
                  child: _record(part, i, () => pick(i, false)),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _record(FocusSlice part, int i, VoidCallback onTap) {
    final p = AppColors.of(context);
    final active = i == index;
    final end = part.end == data.start + DayTimeline.day
        ? '24:00'
        : timeText(part.end);
    final ink = active ? p.card : p.ink;
    final secondary = active ? Color.lerp(ink, p.ink, .23) : p.muted;
    return Semantics(
      selected: active,
      child: Material(
        color: active ? p.ink : p.card,
        borderRadius: BorderRadius.circular(19),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('timeline-slice-$i'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${timeText(part.start)} – $end',
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  part.record.goalTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        part.record.goal.isEmpty ? '' : part.record.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: secondary, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            durationText(part.end - part.start),
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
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
    );
  }
}

class _DayTrack extends StatelessWidget {
  const _DayTrack({
    required this.data,
    required this.index,
    required this.onPick,
  });
  final DayTimeline data;
  final int index;
  final void Function(int, bool) onPick;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final height = math.max(1.0, box.maxHeight - 24);
        void pick(double y, bool drag) =>
            onPick(data.nearest((y - 12) / height), drag);
        final step = height < 220 ? 6 : 3;
        return GestureDetector(
          key: const ValueKey('day-time-track'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (event) => pick(event.localPosition.dy, false),
          onVerticalDragUpdate: (event) => pick(event.localPosition.dy, true),
          child: Stack(
            children: [
              Positioned(
                top: 12,
                bottom: 12,
                right: 6,
                width: 12,
                child: CustomPaint(painter: _TrackPainter(data, index, p)),
              ),
              for (var h = 0; h <= 24; h += step)
                Positioned(
                  left: 0,
                  top: height * h / 24,
                  width: 26,
                  height: 24,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        h.toString().padLeft(2, '0'),
                        style: TextStyle(fontSize: 11, color: p.muted),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.data, this.selected, this.colors);
  final DayTimeline data;
  final int selected;
  final AppColors colors;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colors.card;
    final unit = size.height / DayTimeline.day;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      paint,
    );
    for (var h = 1; h < 24; h++) {
      final y = size.height * h / 24;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint
          ..color = colors.background
          ..strokeWidth = 1,
      );
    }
    void mark(int i, bool active) {
      final part = data.slices[i];
      final height = math.max(
        active ? 7.0 : 4.0,
        (part.end - part.start) * unit,
      );
      final top =
          (((part.start + part.end) / 2 - data.start) * unit - height / 2)
              .clamp(0.0, math.max(0.0, size.height - height))
              .toDouble();
      final edge = active ? 4.0 : 0.0;
      paint.color = active ? colors.ink : colors.muted;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-edge, top, size.width + edge * 2, height),
          const Radius.circular(5),
        ),
        paint,
      );
    }

    for (var i = 0; i < data.slices.length; i++) {
      if (i != selected) mark(i, false);
    }
    mark(selected, true);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.data != data || old.selected != selected || old.colors != colors;
}

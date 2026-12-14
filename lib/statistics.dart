import 'dart:math' as math;

import 'models.dart';

enum FocusPeriod { day, week, month, year }

/// Zero is a separate empty state; the five positive bands use elapsed hours.
int heatmapLevel(int ms) => ms <= 0
    ? 0
    : ms < 3600000
    ? 1
    : ms < 10800000
    ? 2
    : ms < 21600000
    ? 3
    : ms < 28800000
    ? 4
    : 5;
const heatmapSamples = [0, 1, 3600000, 10800000, 21600000, 28800000];
const heatmapOpacity = [0.0, .20, .38, .58, .78, 1.0];

extension FocusPeriodLabel on FocusPeriod {
  String get label => ['日', '周', '月', '年'][index];
}

DateTime dayStart(DateTime d) => beijingCalendar(d.year, d.month, d.day);
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class PeriodRange {
  final DateTime start, end;
  const PeriodRange(this.start, this.end);
  factory PeriodRange.of(FocusPeriod period, DateTime anchor) {
    final d = dayStart(anchor);
    switch (period) {
      case FocusPeriod.day:
        return PeriodRange(d, beijingCalendar(d.year, d.month, d.day + 1));
      case FocusPeriod.week:
        final s = beijingCalendar(d.year, d.month, d.day - d.weekday + 1);
        return PeriodRange(s, beijingCalendar(s.year, s.month, s.day + 7));
      case FocusPeriod.month:
        return PeriodRange(
          beijingCalendar(d.year, d.month),
          beijingCalendar(d.year, d.month + 1),
        );
      case FocusPeriod.year:
        return PeriodRange(
          beijingCalendar(d.year),
          beijingCalendar(d.year + 1),
        );
    }
  }
  DateTime shift(FocusPeriod period, int delta) => switch (period) {
    FocusPeriod.day => beijingCalendar(
      start.year,
      start.month,
      start.day + delta,
    ),
    FocusPeriod.week => beijingCalendar(
      start.year,
      start.month,
      start.day + delta * 7,
    ),
    FocusPeriod.month => beijingCalendar(start.year, start.month + delta),
    FocusPeriod.year => beijingCalendar(start.year + delta),
  };
  String title(FocusPeriod period) => switch (period) {
    FocusPeriod.day => dateText(start, year: true),
    FocusPeriod.week =>
      '${dateText(start)} — ${dateText(end.subtract(const Duration(seconds: 1)))}',
    FocusPeriod.month => '${start.year}年${start.month}月',
    FocusPeriod.year => '${start.year}年',
  };
}

int overlap(FocusSession session, int start, int end) => session.segments.fold(
  0,
  (sum, p) =>
      sum + math.max(0, math.min(p.end, end) - math.max(p.start, start)),
);

class Distribution {
  final String taskId, title, color;
  final int duration;
  const Distribution(this.taskId, this.title, this.color, this.duration);
}

class TrendPoint {
  final String label;
  final int duration;
  const TrendPoint(this.label, this.duration);
}

typedef FocusSlice = ({FocusSession record, int start, int end});

class DayTimeline {
  DayTimeline(this.start, this.slices);
  final int start;
  final List<FocusSlice> slices;
  static const hour = Duration.millisecondsPerHour;
  static const day = Duration.millisecondsPerDay;

  // Bucket by Beijing wall-clock hour, excluding every pause.
  late final int? peakHour = _peak();
  int? _peak() {
    final totals = List.filled(24, 0);
    for (final slice in slices) {
      var offset = slice.start - start;
      while (offset < slice.end - start) {
        final h = offset ~/ hour;
        final next = math.min((h + 1) * hour, slice.end - start);
        totals[h] += next - offset;
        offset = next;
      }
    }
    return slices.isEmpty ? null : totals.indexOf(totals.reduce(math.max));
  }

  int nearest(double fraction) {
    final point = start + (day * fraction.clamp(0.0, 1.0)).round();
    int best = 0, distance = day;
    for (final (i, slice) in slices.indexed) {
      if (point >= slice.start && point < slice.end) return i;
      final gap = math.max(slice.start - point, point - slice.end);
      if (gap < distance) {
        best = i;
        distance = gap;
      }
    }
    return best;
  }
}

class FocusStatistics {
  final List<FocusSession> sessions;
  final DateTime now;
  final Map<String, FocusTask> _tasks;
  FocusStatistics(
    this.sessions, {
    DateTime? now,
    List<FocusTask> tasks = const [],
  }) : now = now ?? beijingNow(),
       _tasks = {for (final task in tasks) task.id: task};
  late final int total = sessions.fold(0, (sum, r) => sum + r.durationMs);
  late final Map<String, int> _taskDurations = _sumTaskDurations();

  Map<String, int> _sumTaskDurations() {
    final totals = <String, int>{};
    for (final record in sessions) {
      totals.update(
        record.taskId,
        (value) => value + record.durationMs,
        ifAbsent: () => record.durationMs,
      );
    }
    return totals;
  }

  int durationForTask(String taskId) => _taskDurations[taskId] ?? 0;
  int get dailyAverage {
    if (sessions.isEmpty) return 0;
    final first = sessions.map((r) => r.startAt).reduce(math.min);
    final start = dayStart(beijingTime(first));
    final end = dayStart(now);
    // Count fixed Beijing calendar days, including days without focus.
    final days =
        DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;
    return total ~/ math.max(1, days);
  }

  late final Map<String, int> days = _dayTotals();
  Map<String, int> _dayTotals() {
    final result = <String, int>{};
    for (final r in sessions) {
      for (final p in r.segments) {
        var start = p.start;
        while (start < p.end) {
          final d = beijingTime(start);
          final end = math.min(
            p.end,
            beijingEpoch(beijingCalendar(d.year, d.month, d.day + 1)),
          );
          final key = dayKey(d);
          result[key] = (result[key] ?? 0) + end - start;
          start = end;
        }
      }
    }
    return result;
  }

  DayTimeline timeline(DateTime date) {
    final start = beijingEpoch(dayStart(date));
    final end = start + DayTimeline.day;
    final slices = <FocusSlice>[];
    for (final record in sessions) {
      if (record.startAt >= end || record.endAt <= start) continue;
      for (final part in record.segments) {
        final from = math.max(start, part.start);
        final to = math.min(end, part.end);
        if (from < to) slices.add((record: record, start: from, end: to));
      }
    }
    slices.sort((a, b) => a.start.compareTo(b.start));
    return DayTimeline(start, slices);
  }

  // Count an hour at most once per day, using total focus as the tie breaker.
  late final int? frequentHour = _frequentHour();
  int? _frequentHour() {
    final days = List.generate(24, (_) => <int>{});
    final totals = List.filled(24, 0);
    const hour = DayTimeline.hour;
    for (final record in sessions) {
      for (final part in record.segments) {
        var t = part.start;
        while (t < part.end) {
          final bucket = t ~/ hour;
          final h = (bucket + beijingOffset.inHours) % 24;
          final next = math.min(part.end, (bucket + 1) * hour);
          days[h].add(bucket);
          totals[h] += next - t;
          t = next;
        }
      }
    }
    int? best;
    for (var h = 0; h < 24; h++) {
      if (totals[h] == 0) continue;
      if (best == null ||
          days[h].length > days[best].length ||
          (days[h].length == days[best].length && totals[h] > totals[best]))
        best = h;
    }
    return best;
  }

  int get today => days[dayKey(now)] ?? 0;
  int get streak {
    var d = dayStart(now), count = 0;
    if ((days[dayKey(d)] ?? 0) == 0)
      d = beijingCalendar(d.year, d.month, d.day - 1);
    while ((days[dayKey(d)] ?? 0) > 0) {
      count++;
      d = beijingCalendar(d.year, d.month, d.day - 1);
    }
    return count;
  }

  // Keep only the visible period. A different session list, task list or
  // Beijing date creates a fresh FocusStatistics in the controller.
  (int, int)? _bounds;
  late int _periodTotal;
  late List<FocusSession> _records;
  late List<Distribution> _distribution;

  void _indexPeriod(PeriodRange range) {
    final start = beijingEpoch(range.start), end = beijingEpoch(range.end);
    if (_bounds == (start, end)) return;
    final records = <FocusSession>[];
    final totals = <String, Distribution>{};
    var total = 0;
    for (final r in sessions) {
      if (r.startAt >= end || r.endAt <= start) continue;
      final ms = overlap(r, start, end);
      if (ms == 0) continue;
      total += ms;
      records.add(r);
      totals[r.taskId] = Distribution(
        r.taskId,
        r.title,
        _tasks[r.taskId]?.color ?? r.color,
        (totals[r.taskId]?.duration ?? 0) + ms,
      );
    }
    records.sort((a, b) => b.startAt.compareTo(a.startAt));
    _periodTotal = total;
    _records = List.unmodifiable(records);
    _distribution = List.unmodifiable(
      totals.values.toList()..sort((a, b) => b.duration.compareTo(a.duration)),
    );
    _bounds = (start, end);
  }

  int inRange(PeriodRange range) {
    _indexPeriod(range);
    return _periodTotal;
  }

  List<FocusSession> records(PeriodRange range) {
    _indexPeriod(range);
    return _records;
  }

  final _planTotals = <FocusPeriod, Map<String, int>>{};
  Map<String, int> planTotals(FocusPeriod period) => _planTotals.putIfAbsent(
    period,
    () => {
      for (final entry in distribution(PeriodRange.of(period, now)))
        entry.taskId: entry.duration,
    },
  );

  List<Distribution> distribution(PeriodRange range) {
    _indexPeriod(range);
    return _distribution;
  }

  List<TrendPoint> trend(FocusPeriod period, PeriodRange range) {
    final points = <TrendPoint>[];
    final visible = records(range);
    int sumPeriod(PeriodRange bucket) {
      final start = beijingEpoch(bucket.start), end = beijingEpoch(bucket.end);
      var total = 0;
      for (final record in visible) {
        if (record.startAt < end && record.endAt > start) {
          total += overlap(record, start, end);
        }
      }
      return total;
    }

    if (period == FocusPeriod.day) {
      for (var hour = 0; hour < 24; hour++) {
        final d = range.start;
        points.add(
          TrendPoint(
            '$hour',
            sumPeriod(
              PeriodRange(
                beijingCalendar(d.year, d.month, d.day, hour),
                beijingCalendar(d.year, d.month, d.day, hour + 1),
              ),
            ),
          ),
        );
      }
    } else if (period == FocusPeriod.year) {
      for (var month = 1; month <= 12; month++) {
        points.add(
          TrendPoint(
            '$month',
            sumPeriod(
              PeriodRange(
                beijingCalendar(range.start.year, month),
                beijingCalendar(range.start.year, month + 1),
              ),
            ),
          ),
        );
      }
    } else {
      var d = range.start;
      while (d.isBefore(range.end)) {
        final n = beijingCalendar(d.year, d.month, d.day + 1);
        points.add(
          TrendPoint(
            period == FocusPeriod.week
                ? ['一', '二', '三', '四', '五', '六', '日'][d.weekday - 1]
                : '${d.day}',
            sumPeriod(PeriodRange(d, n)),
          ),
        );
        d = n;
      }
    }
    return points;
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';

typedef TaskRound = ({
  String id,
  String title,
  int at,
  int durationMs,
  Json result,
  String? threadGoal,
});

class TaskProgress {
  const TaskProgress(this.goal, this.rounds);

  final String goal;
  final List<TaskRound> rounds;

  bool get completed =>
      rounds.any((round) => round.result['completed'] == true);

  String roundTitle(int index) {
    final round = rounds[index];
    return index > 0 && round.result['completed'] == true && round.title == goal
        ? '完成剩余内容'
        : round.title;
  }
}

typedef TaskProgressEntry = ({TaskProgress progress, int number});

/// The most recent stored round is the starting point for the next one.
class TaskFollowUps {
  TaskFollowUps(FocusState state)
    : sessions = state.sessions,
      records = {for (final record in state.sessions) record.id: record} {
    for (final record in sessions) {
      _latest[record.taskThreadId ?? record.id] = record.id;
      if (record.taskThreadId case final id?) _linked.add(id);
    }
    for (final node in state.ctdp.nodes) {
      if (node['taskThreadId'] case final String id) {
        _linked.add(id);
        if (node['taskResult'] case {'completed': true}) _closed.add(id);
      }
    }
    final groups = <String, List<TaskRound>>{};
    for (final record in sessions) {
      final thread = branch(record.id);
      if (thread == null || record.taskResult == null) continue;
      (groups[thread] ??= []).add((
        id: record.id,
        title: record.goalTitle,
        at: record.endAt,
        durationMs: record.durationMs,
        result: record.taskResult!,
        threadGoal: record.taskThreadGoal,
      ));
    }
    for (final node in state.ctdp.nodes) {
      if (node['kind'] != 'main' ||
          node['recordId'] is! String ||
          node['taskResult'] is! Map) {
        continue;
      }
      final id = node['recordId'] as String;
      if (records.containsKey(id)) continue;
      final thread = branch(id, storedId: node['taskThreadId'] as String?);
      if (thread == null) continue;
      (groups[thread] ??= []).add((
        id: id,
        title: node['goal'] as String? ?? '',
        at: number(node['at']),
        durationMs: number(node['durationMs']),
        result: Map<String, dynamic>.from(node['taskResult'] as Map),
        threadGoal: node['taskThreadGoal'] as String?,
      ));
    }
    for (final rounds in groups.values) {
      rounds.sort((a, b) {
        final byTime = a.at.compareTo(b.at);
        return byTime == 0 ? a.id.compareTo(b.id) : byTime;
      });
      final original = rounds.first;
      final goal =
          rounds.map((round) => round.threadGoal).nonNulls.firstOrNull ??
          original.result['plannedGoal'] as String? ??
          original.title;
      final progress = TaskProgress(goal, List.unmodifiable(rounds));
      for (final (index, round) in rounds.indexed) {
        _progressByRound[round.id] = (progress: progress, number: index + 1);
      }
    }
  }

  final List<FocusSession> sessions;
  final Map<String, FocusSession> records;
  final _latest = <String, String>{};
  final _linked = <String>{};
  final _closed = <String>{};
  final _progressByRound = <String, TaskProgressEntry>{};

  TaskProgressEntry? progressFor(String id) => _progressByRound[id];

  List<FocusSession> linkTargetsFor(FocusSession record) {
    if (record.protocol == null ||
        record.protocol?['outcome'] == 'pending' ||
        record.taskResult == null ||
        branch(record.id) != null) {
      return const [];
    }
    return sessions
        .takeWhile((other) => other.id != record.id)
        .where((other) => other.endAt <= record.startAt && canContinue(other))
        .toList(growable: false)
        .reversed
        .toList(growable: false);
  }

  String? branch(String recordId, {String? storedId}) {
    final id = storedId ?? records[recordId]?.taskThreadId ?? recordId;
    return _linked.contains(id) ? id : null;
  }

  FocusSession? latestAvailable(FocusState state) {
    if (!state.ctdp.enabled ||
        state.active != null ||
        state.ctdp.pending != null)
      return null;
    final reserved = state.ctdp.reservation?['taskId'];
    final eligible = {
      for (final task in state.tasks)
        if (!task.done && (reserved == null || reserved == task.id)) task.id,
    };
    for (final record in sessions.reversed) {
      if (eligible.contains(record.taskId) &&
          record.protocol?['outcome'] != 'pending' &&
          canContinue(record))
        return record;
    }
    return null;
  }

  bool canContinue(FocusSession record) {
    final id = record.taskThreadId ?? record.id;
    return record.protocol != null &&
        record.taskResult?['completed'] == false &&
        _latest[id] == record.id &&
        !_closed.contains(id);
  }
}

typedef _BranchStroke = ({int lane, bool above, bool below, bool node});
typedef _BranchSpan = ({int first, int last});

/// Assigns intersecting threads separate lanes while keeping the list in
/// chronological order, including rows that belong to other tasks.
class TaskBranchLayout {
  TaskBranchLayout(List<String?> branches)
    : _rows = List.generate(branches.length, (_) => []) {
    final spans = <String, _BranchSpan>{};
    for (final (i, id) in branches.indexed) {
      if (id != null) spans[id] = (first: spans[id]?.first ?? i, last: i);
    }
    final lanes = <String?>[];
    for (final (i, id) in branches.indexed) {
      final span = spans[id];
      if (id != null && span?.first == i && span!.last > i) {
        final vacant = lanes.indexOf(null);
        if (vacant < 0) {
          lanes.add(id);
        } else {
          lanes[vacant] = id;
        }
      }
      for (final (lane, active) in lanes.indexed) {
        if (active == null) continue;
        final bounds = spans[active]!;
        _rows[i].add((
          lane: lane,
          above: bounds.first < i,
          below: bounds.last > i,
          node: active == id,
        ));
        if (bounds.last == i) lanes[lane] = null;
      }
    }
    _laneCount = lanes.length;
  }

  final List<List<_BranchStroke>> _rows;
  late final int _laneCount;

  Widget row(
    int index,
    Color color,
    Widget child, {
    Offset? marker,
    Widget? heading,
  }) {
    final laneWidth = _laneCount == 0 ? 0.0 : math.min(14.0, 44.0 / _laneCount);
    final gutter = laneWidth * _laneCount + 6;
    Widget paint(
      List<_BranchStroke> strokes,
      Widget content, {
      bool isRow = false,
    }) {
      if (_laneCount == 0) return content;
      return Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: isRow ? ValueKey('task-branch-$index') : null,
                painter: _BranchPainter(
                  strokes,
                  color,
                  laneWidth,
                  isRow && marker != null ? marker + Offset(gutter, 0) : null,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: gutter),
            child: content,
          ),
        ],
      );
    }

    final strokes = _rows[index];
    final track = paint(strokes, child, isRow: true);
    if (heading == null) return track;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        paint([
          for (final stroke in strokes)
            if (stroke.above)
              (lane: stroke.lane, above: true, below: true, node: false),
        ], heading),
        track,
      ],
    );
  }
}

class _BranchPainter extends CustomPainter {
  const _BranchPainter(this.strokes, this.color, this.laneWidth, this.marker);

  final List<_BranchStroke> strokes;
  final Color color;
  final double laneWidth;
  final Offset? marker;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = math.min(1.6, laneWidth)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = color;
    final y = size.height * .5;
    for (final stroke in strokes) {
      final x = (stroke.lane + .5) * laneWidth;
      if (!stroke.node) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        continue;
      }
      if (marker case final anchor?) {
        canvas.drawPath(_markerPath(x, anchor, size.height, stroke), line);
        continue;
      }
      final through = stroke.above && stroke.below;
      final node = Offset(through ? x : x + laneWidth * .6, y);
      if (through) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      } else {
        canvas.drawPath(
          _markerPath(x, node, size.height, stroke, maxBend: 16),
          line,
        );
      }
      canvas.drawCircle(node, math.min(3.2, laneWidth * .38), dot);
    }
  }

  Path _markerPath(
    double x,
    Offset anchor,
    double height,
    _BranchStroke stroke, {
    double maxBend = 28,
  }) {
    final path = Path();
    // Both control points stay on the trunk near the join, so the curve
    // leaves the straight line vertically without bending back to the right.
    if (stroke.above) {
      final rise = math.min(maxBend, anchor.dy);
      path
        ..moveTo(x, 0)
        ..lineTo(x, anchor.dy - rise)
        ..cubicTo(
          x,
          anchor.dy - rise * .48,
          x,
          anchor.dy,
          anchor.dx,
          anchor.dy,
        );
    }
    if (stroke.below) {
      final fall = math.min(maxBend, height - anchor.dy);
      if (!stroke.above) path.moveTo(anchor.dx, anchor.dy);
      path
        ..cubicTo(x, anchor.dy, x, anchor.dy + fall * .48, x, anchor.dy + fall)
        ..lineTo(x, height);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _BranchPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.color != color ||
      oldDelegate.laneWidth != laneWidth ||
      oldDelegate.marker != marker;
}

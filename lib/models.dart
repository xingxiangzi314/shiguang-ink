import 'dart:convert';
import 'package:flutter/material.dart' show IconData, Icons;
import 'ctdp_models.dart';

typedef Json = Map<String, dynamic>;
int number(dynamic value) => (value as num?)?.toInt() ?? 0;
const maxFocusGoalLength = 200;
const focusGoalLengthError = '任务目标最多 200 字';

class FocusTask {
  final String id, title, color, icon, mode;
  final int minutes;
  final bool done;
  const FocusTask({
    required this.id,
    required this.title,
    required this.color,
    required this.icon,
    required this.mode,
    required this.minutes,
    this.done = false,
  });
  factory FocusTask.fromJson(Json j) => FocusTask(
    id: j['id'] as String,
    title: j['title'] as String,
    color: j['color'] as String,
    icon: j['icon'] as String? ?? 'book',
    mode: j['mode'] as String,
    minutes: number(j['minutes']),
    done: j['done'] == true,
  );
}

class TimeSegment {
  final int start, end;
  const TimeSegment(this.start, this.end);
  factory TimeSegment.fromJson(Json j) =>
      TimeSegment(number(j['start']), number(j['end']));
}

class FocusSession {
  final String id, taskId, title, color, mode, goal;
  final int startAt, endAt, durationMs;
  final List<TimeSegment> segments;
  final Json? protocol;
  final Json? taskResult;
  final String? taskThreadId;
  final String? taskThreadGoal;
  const FocusSession({
    required this.id,
    required this.taskId,
    required this.title,
    required this.color,
    required this.mode,
    required this.startAt,
    required this.endAt,
    required this.durationMs,
    required this.segments,
    this.goal = '',
    this.protocol,
    this.taskResult,
    this.taskThreadId,
    this.taskThreadGoal,
  });
  String get goalTitle => goal.isEmpty ? title : goal;
  factory FocusSession.fromJson(Json j) => FocusSession(
    id: j['id'] as String,
    taskId: j['taskId'] as String,
    goal: (j['goal'] as String? ?? '').trim(),
    taskThreadId: j['taskThreadId'] as String?,
    taskThreadGoal: j['taskThreadGoal'] as String?,
    taskResult: j['taskResult'] is Map
        ? Map<String, dynamic>.from(j['taskResult'] as Map)
        : null,
    protocol: j['ctdp'] is Map
        ? Map<String, dynamic>.from(j['ctdp'] as Map)
        : null,
    title: j['title'] as String,
    color: j['color'] as String,
    mode: j['mode'] as String,
    startAt: number(j['startAt']),
    endAt: number(j['endAt']),
    durationMs: number(j['durationMs']),
    segments: (j['segments'] as List)
        .map((v) => TimeSegment.fromJson(Map<String, dynamic>.from(v as Map)))
        .toList(growable: false),
  );
}

class ActiveFocus {
  final String taskId, title, color, icon, mode, goal;
  final int targetMs;
  final bool running;
  final Json? protocol;
  const ActiveFocus({
    required this.taskId,
    required this.title,
    required this.color,
    required this.icon,
    required this.mode,
    required this.targetMs,
    required this.running,
    this.goal = '',
    this.protocol,
  });
  factory ActiveFocus.fromJson(Json j) => ActiveFocus(
    taskId: j['taskId'] as String,
    goal: (j['goal'] as String? ?? '').trim(),
    protocol: j['ctdp'] is Map
        ? Map<String, dynamic>.from(j['ctdp'] as Map)
        : null,
    title: j['title'] as String,
    color: j['color'] as String,
    icon: j['icon'] as String? ?? 'book',
    mode: j['mode'] as String,
    targetMs: number(j['targetMs']),
    running: j['running'] == true,
  );
}

enum DialStyle {
  digits('数字时钟', Icons.schedule_rounded),
  rain('雨云进度', Icons.cloud_outlined),
  flip('翻页时钟', Icons.view_week_outlined),
  sand('沙漏时钟', Icons.hourglass_bottom_rounded),
  breath('呼吸圆环', Icons.radio_button_unchecked),
  minimal('极简数字', Icons.numbers_rounded),
  plant('植物生长', Icons.eco_outlined);

  final String label;
  final IconData icon;
  const DialStyle(this.label, this.icon);
}

class FocusSettings {
  final DialStyle dial;
  final bool oled;
  final int goal;
  final String theme;
  final bool sound, hapticsEnabled, keepAwake, promptFocusGoal;
  const FocusSettings({
    this.dial = DialStyle.rain,
    this.oled = false,
    this.goal = 120,
    this.theme = 'system',
    this.sound = true,
    this.hapticsEnabled = true,
    this.keepAwake = false,
    this.promptFocusGoal = false,
  });
  factory FocusSettings.fromJson(Json j) => FocusSettings(
    goal: number(j['goal']),
    theme: j['theme'] as String? ?? 'system',
    dial: DialStyle.values.firstWhere(
      (v) => v.name == j['dial'],
      orElse: () => DialStyle.rain,
    ),
    oled: j['oled'] == true,
    sound: j['sound'] != false,
    hapticsEnabled: (j['hapticsEnabled'] ?? j['haptics']) != false,
    keepAwake: j['keepAwake'] == true,
    promptFocusGoal: j['promptFocusGoal'] == true,
  );
}

class FocusState {
  final List<Json> plans;
  final int dataBytes;
  final List<FocusTask> tasks;
  final List<FocusSession> sessions;
  final ActiveFocus? active;
  final FocusSettings settings;
  final String selectedTaskId;
  final int elapsedMs;
  final CtdpState ctdp;
  final int reservationRemainingMs;
  const FocusState({
    this.plans = const [],
    this.dataBytes = 0,
    this.tasks = const [],
    this.sessions = const [],
    this.active,
    this.settings = const FocusSettings(),
    this.selectedTaskId = '',
    this.elapsedMs = 0,
    this.ctdp = const CtdpState(),
    this.reservationRemainingMs = 0,
  });
  factory FocusState.decode(String text) {
    final j = jsonDecode(text) as Json;
    return FocusState(
      plans: (j['plans'] as List? ?? const []).cast<Json>(),
      dataBytes: number(j['dataBytes']),
      tasks: (j['tasks'] as List)
          .map((v) => FocusTask.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList(growable: false),
      sessions: (j['sessions'] as List)
          .map(
            (v) => FocusSession.fromJson(Map<String, dynamic>.from(v as Map)),
          )
          .toList(growable: false),
      active: j['active'] is Map
          ? ActiveFocus.fromJson(Map<String, dynamic>.from(j['active'] as Map))
          : null,
      settings: FocusSettings.fromJson(
        Map<String, dynamic>.from(j['settings'] as Map),
      ),
      selectedTaskId: j['selectedTaskId'] as String? ?? '',
      elapsedMs: number(j['elapsedMs']),
      ctdp: CtdpState.fromJson(j['ctdp']),
      reservationRemainingMs: number(j['reservationRemainingMs']),
    );
  }
  FocusTask? get selected {
    for (final t in tasks) {
      if (t.id == selectedTaskId && !t.done) return t;
    }
    for (final t in tasks) {
      if (!t.done) return t;
    }
    return null;
  }

  FocusState withTimer(Json j) => FocusState(
    plans: plans,
    dataBytes: dataBytes,
    tasks: tasks,
    sessions: sessions,
    settings: settings,
    selectedTaskId: j['selectedTaskId'] as String? ?? selectedTaskId,
    active: j['active'] is Map
        ? ActiveFocus.fromJson(Map<String, dynamic>.from(j['active'] as Map))
        : null,
    elapsedMs: number(j['elapsedMs']),
    ctdp: ctdp,
    reservationRemainingMs: number(j['reservationRemainingMs']),
  );
  bool get countingDown =>
      (active?.mode ?? (ctdp.enabled ? ctdp.focusMode : selected?.mode)) ==
      'down';
  bool get canWithdrawInterruption {
    final pending = ctdp.pending, a = active;
    if (pending == null || a == null || a.running || a.protocol == null)
      return false;
    return pending['type'] == 'interruption' &&
        pending['chainKind'] == 'main' &&
        const ['pause', 'finish'].contains(pending['action']) &&
        !pending.containsKey('recordId') &&
        pending['canWithdraw'] != false &&
        a.protocol!['outcome'] == 'active' &&
        pending['chainId'] == a.protocol!['chainId'] &&
        pending['chainId'] == ctdp.mainId;
  }

  int get clockMs => active != null
      ? countingDown
            ? (active!.targetMs - elapsedMs).clamp(0, active!.targetMs)
            : elapsedMs
      : countingDown
      ? (ctdp.enabled ? ctdp.focusMinutes : selected?.minutes ?? 25) * 60000
      : 0;
  double get focusProgress => countingDown
      ? progress
      : (elapsedMs / (settings.goal * 60000)).clamp(0.0, 1.0);
  double get progress => active != null && countingDown
      ? (elapsedMs / active!.targetMs).clamp(0, 1)
      : 0;
}

String clockText(int ms, {bool countdown = false}) {
  final seconds = countdown ? (ms / 1000).ceil() : ms ~/ 1000;
  return [
    seconds ~/ 3600,
    seconds ~/ 60 % 60,
    seconds % 60,
  ].map((n) => n.toString().padLeft(2, '0')).join(':');
}

String durationText(int ms) {
  final minutes = ms ~/ 60000;
  if (minutes >= 60)
    return '${minutes ~/ 60} 小时${minutes % 60 > 0 ? ' ${minutes % 60} 分钟' : ''}';
  return minutes > 0 ? '$minutes 分钟' : '${ms ~/ 1000} 秒';
}

String goalHoursText(int minutes) =>
    (minutes / 60).toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

String hoursMinutesText(int ms) => '${ms ~/ 3600000}小时${ms ~/ 60000 % 60}分钟';

const beijingOffset = Duration(hours: 8);

/// Calendar fields in fixed UTC+8. This UTC-backed value represents wall-clock
/// fields; convert with [beijingEpoch] before comparing it with a saved instant.
DateTime beijingCalendar(
  int year, [
  int month = 1,
  int day = 1,
  int hour = 0,
  int minute = 0,
  int second = 0,
  int millisecond = 0,
  int microsecond = 0,
]) => DateTime.utc(
  year,
  month,
  day,
  hour,
  minute,
  second,
  millisecond,
  microsecond,
);
DateTime beijingTime(int epoch) =>
    DateTime.fromMillisecondsSinceEpoch(epoch, isUtc: true).add(beijingOffset);
DateTime beijingNow() => beijingTime(DateTime.now().millisecondsSinceEpoch);
int beijingEpoch(DateTime calendar) => beijingCalendar(
  calendar.year,
  calendar.month,
  calendar.day,
  calendar.hour,
  calendar.minute,
  calendar.second,
  calendar.millisecond,
  calendar.microsecond,
).subtract(beijingOffset).millisecondsSinceEpoch;
DateTime? beijingParseDate(String date) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)
    ? DateTime.tryParse('${date}T00:00:00Z')
    : null;

String dateText(DateTime d, {bool year = false}) =>
    '${year ? '${d.year}年' : ''}${d.month}月${d.day}日';
String timeText(int epoch) {
  final d = beijingTime(epoch);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

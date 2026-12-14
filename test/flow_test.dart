import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/day_timeline.dart';
import 'package:shiguang_focus/ui.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/tasks.dart';
import 'package:shiguang_focus/task_follow_up.dart';

import 'app_test.dart' show launch;
import 'ctdp_gateway.dart';
import 'test_gateway.dart';

void main() {
  test('按北京时间切分跨日、暂停，历史按不同天数统计', () {
    final date = beijingCalendar(2026, 12, 13);
    final start = beijingEpoch(date);
    const m = Duration.millisecondsPerMinute;
    final stats = FocusStatistics([
      FocusSession(
        id: 'one',
        taskId: 'math',
        title: '数学',
        color: '#000000',
        mode: 'up',
        startAt: start - 10 * m,
        endAt: start + 1435 * m,
        durationMs: 70 * m,
        segments: [
          TimeSegment(start - 10 * m, start + 5 * m),
          TimeSegment(start + 530 * m, start + 570 * m),
          TimeSegment(start + 580 * m, start + 590 * m),
          TimeSegment(start + 1430 * m, start + 1435 * m),
        ],
      ),
    ]);
    final today = stats.timeline(date);
    expect(today.slices.first.start, start);
    expect(today.slices.length, 4);
    expect(today.peakHour, 9);
    expect(stats.frequentHour, 23);
    expect(today.nearest(585 / 1440), 2);
    expect(today.nearest(1), 3);
    final yesterday = stats.timeline(date.subtract(const Duration(days: 1)));
    expect(yesterday.slices.single.end, start);
    expect(yesterday.peakHour, 23);
    expect(stats.timeline(date.add(const Duration(days: 1))).peakHour, isNull);
    expect(FocusStatistics([]).frequentHour, isNull);
  });

  test('只显示最近可续做的任务，完成、预约不符或关闭协议时隐藏', () {
    final data = protocolFixture('task-result-partial');
    FocusSession? latest() {
      final s = FocusState.decode(jsonEncode(data));
      return TaskFollowUps(s).latestAvailable(s);
    }

    final session = data['sessions'][0];
    expect(latest()?.id, session['id']);
    data['ctdp']['enabled'] = false;
    expect(latest(), isNull);
    data['ctdp']['enabled'] = true;
    data['ctdp']['reservation'] = {'taskId': 'another'};
    expect(latest(), isNull);
    data['ctdp'].remove('reservation');
    final task = (data['tasks'] as List).firstWhere(
      (e) => e['id'] == session['taskId'],
    );
    task['done'] = true;
    expect(latest(), isNull);
    task['done'] = false;
    data['sessions'].add({
      ...session,
      'id': 'next',
      'taskThreadId': session['id'],
    });
    expect(latest()?.id, 'next');
    data['sessions'][1]['taskResult'] = {'completed': true};
    expect(latest(), isNull);
  });

  testWidgets('待办一键续做并进入专注页', (tester) async {
    final g = CtdpTestGateway('task-result-partial')
      ..respond('start', 'active-up');
    final c = await launch(tester, g);
    final record = c.state.sessions.single;
    expect(find.text(record.taskResult!['plannedGoal']), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-resume-task')));
    await tester.pumpAndSettle();
    expect(g.requests.last.params, {'continueFrom': record.id});
    expect(c.state.active, isNotNull);
    expect(find.byType(FocusScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-resume-task')), findsNothing);
  });

  testWidgets('连续勾选时提交完成，动画结束后归入已完成', (tester) async {
    final g = TestGateway();
    final c = await launch(tester, g);
    for (final name in ['数学', '阅读']) {
      await tester.tap(find.byTooltip('完成$name'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(c.state.tasks.firstWhere((e) => e.title == name).done, isTrue);
    }
    await tester.pumpAndSettle();
    expect(find.text('已完成 2'), findsOneWidget);
    expect(find.text('待办已全部完成'), findsOneWidget);
  });

  testWidgets('时间轴切换时段与空白日期', (tester) async {
    final g = TestGateway();
    final day = beijingEpoch(dayStart(beijingNow()));
    for (final hour in [8, 18]) {
      final start = day + hour * Duration.millisecondsPerHour;
      await g.command('addSession', {
        'taskId': 'math',
        'startAt': start,
        'endAt': start + 1800000,
        'goal': '复习 $hour',
      });
    }
    await launch(tester, g);
    await tester.tap(find.byTooltip('统计数据'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-day-timeline')));
    await tester.pumpAndSettle();
    final track = find.byKey(const ValueKey('day-time-track'));
    final rect = tester.getRect(track);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('专注时间轴'), findsOneWidget);
    expect(rect.height, greaterThan(rect.width));
    final early = find.byKey(const ValueKey('timeline-slice-0'));
    final late = find.byKey(const ValueKey('timeline-slice-1'));
    expect(tester.getTopLeft(early).dy, lessThan(tester.getTopLeft(late).dy));
    expect(find.text('复习 8'), findsOneWidget);
    expect(find.text('复习 18'), findsOneWidget);
    bool selected(Finder row) => tester
        .widget<Semantics>(
          find
              .ancestor(
                of: row,
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.selected != null,
                ),
              )
              .first,
        )
        .properties
        .selected!;
    expect(selected(early), isTrue);
    await tester.dragFrom(rect.center, Offset(0, rect.height * .31));
    await tester.pumpAndSettle();
    expect(selected(late), isTrue);
    await tester.tapAt(rect.topCenter + Offset(0, rect.height * .34));
    await tester.pumpAndSettle();
    expect(selected(early), isTrue);
    await tester.tap(late);
    await tester.pumpAndSettle();
    expect(selected(late), isTrue);
    await tester.tap(find.byTooltip('前一天'));
    await tester.pumpAndSettle();
    expect(find.text('当天暂无专注记录'), findsOneWidget);
    await tester.tap(find.byTooltip('后一天'));
    await tester.pumpAndSettle();
    expect(find.text('复习 18'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-day-timeline')), findsOneWidget);
  });

  testWidgets('小屏幕靠近午夜的密集时段不会重叠，横屏仍能看最后一段', (tester) async {
    final date = beijingCalendar(2026, 12, 12);
    final start = beijingEpoch(date) + 23 * Duration.millisecondsPerHour;
    final stats = FocusStatistics([
      FocusSession(
        id: 'late',
        taskId: 'a',
        title: '数学',
        color: '#000000',
        mode: 'up',
        goal: '整理今天的错题和复习明天的小测验',
        startAt: start,
        endAt: start + 3600000,
        durationMs: 1800000,
        segments: List.generate(
          10,
          (i) => TimeSegment(
            start + 360000 * i + 180000,
            start + 360000 * (i + 1),
          ),
        ),
      ),
    ]);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: focusTheme(Brightness.dark),
        home: DayTimelinePage(stats: stats, initial: date),
      ),
    );
    await tester.pumpAndSettle();
    Rect row(int n) =>
        tester.getRect(find.byKey(ValueKey('timeline-slice-$n')));
    for (var i = 1; i < 10; i++) {
      expect(row(i).top, greaterThan(row(i - 1).bottom));
    }
    tester.view.physicalSize = const Size(640, 320);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('timeline-slice-9')));
    await tester.pumpAndSettle();
    expect(row(9).bottom, lessThanOrEqualTo(320));
    expect(find.textContaining('24:00'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

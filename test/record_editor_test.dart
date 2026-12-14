import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/record_editor.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';
import 'package:shiguang_focus/wheel_time_picker.dart';

import 'test_gateway.dart';

Future<FocusController> launchEditor(
  WidgetTester tester,
  TestGateway gateway, {
  Size size = const Size(412, 915),
  bool adding = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final now = beijingNow();
  final start = beijingEpoch(
    beijingCalendar(now.year, now.month, now.day - 1, 10),
  );
  (gateway.data['sessions'] as List).add({
    'id': 'edit-record',
    'taskId': 'math',
    'title': '数学',
    'color': '#087dff',
    'mode': 'down',
    'startAt': start,
    'endAt': start + 3600000,
    'durationMs': 3000000,
    'segments': [
      {'start': start, 'end': start + 1200000},
      {'start': start + 1800000, 'end': start + 3600000},
    ],
  });
  final controller = FocusController(gateway);
  await controller.initialize(polling: false);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: focusTheme(brightness),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => adding
                ? addFocusRecord(
                    context,
                    controller,
                    initialDate: beijingCalendar(
                      now.year,
                      now.month,
                      now.day - 1,
                    ),
                  )
                : editFocusRecord(
                    context,
                    controller,
                    controller.state.sessions.firstWhere(
                      (s) => s.id == 'edit-record',
                    ),
                  ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> chooseEnd(WidgetTester tester, String hour, String minute) async {
  await tester.tap(find.byKey(const ValueKey('record-end-time')));
  await tester.pumpAndSettle();
  expect(find.byType(WheelTimePickerDialog), findsOneWidget);
  expect(find.byType(DatePickerDialog), findsNothing);
  final hours =
      tester
              .widget<ListWheelScrollView>(
                find.byKey(const ValueKey('time-wheel-hour')),
              )
              .controller
          as FixedExtentScrollController;
  final minutes =
      tester
              .widget<ListWheelScrollView>(
                find.byKey(const ValueKey('time-wheel-minute')),
              )
              .controller
          as FixedExtentScrollController;
  hours.jumpToItem(48 + int.parse(hour));
  minutes.jumpToItem(120 + int.parse(minute));
  await tester.pumpAndSettle();
  await tester.tap(find.text('确定').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('延长记录时只提醒与其他记录实际专注片段重叠的时长', (tester) async {
    final gateway = TestGateway();
    final now = beijingNow();
    final from = beijingEpoch(
      beijingCalendar(now.year, now.month, now.day - 1, 11),
    );
    (gateway.data['sessions'] as List).add({
      'id': 'other',
      'taskId': 'read',
      'title': '阅读',
      'mode': 'up',
      'color': '#087dff',
      'startAt': from,
      'endAt': from + 1800000,
      'durationMs': 1200000,
      'segments': [
        {'start': from, 'end': from + 600000},
        {'start': from + 1200000, 'end': from + 1800000},
      ],
    });
    await launchEditor(tester, gateway);
    await chooseEnd(tester, '11', '30');
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(find.textContaining('共 1 条记录'), findsOneWidget);
    expect(find.textContaining('重叠 20 分钟'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(gateway.edits, isEmpty);
  });

  testWidgets('重叠时可以取消后修改，也可以明确保留两条记录', (tester) async {
    final gateway = TestGateway();
    final now = beijingNow();
    final from = beijingEpoch(
      beijingCalendar(now.year, now.month, now.day - 1, 17, 45),
    );
    (gateway.data['sessions'] as List).add({
      'id': 'existing',
      'taskId': 'read',
      'title': '阅读',
      'mode': 'up',
      'color': '#087dff',
      'startAt': from,
      'endAt': from + 1800000,
      'durationMs': 1800000,
      'segments': [
        {'start': from, 'end': from + 1800000},
      ],
    });
    await launchEditor(tester, gateway, adding: true);
    final save = find.byKey(const ValueKey('save-focus-record'));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('重叠 15 分钟'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(gateway.additions, isEmpty);
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.tap(find.text('仍然保存'));
    await tester.pumpAndSettle();
    expect(gateway.additions, hasLength(1));
  });

  for (final brightness in Brightness.values) {
    testWidgets('记录分类无任务图标，保存按钮随主题反色 $brightness', (tester) async {
      await launchEditor(tester, TestGateway(), brightness: brightness);
      expect(find.byType(TaskBadge), findsNothing);
      final label = find.text('保存修改');
      final text = tester.renderObject<RenderParagraph>(label).text;
      expect(
        text.style!.color,
        Theme.of(tester.element(label)).colorScheme.onPrimary,
      );
      await tester.tap(find.byKey(const ValueKey('record-task-selector')));
      await tester.pumpAndSettle();
      expect(find.byType(TaskBadge), findsNothing);
      expect(
        find.byKey(const ValueKey('record-task-option-read')),
        findsOneWidget,
      );
    });
  }
  testWidgets(
    'Adding a missed session updates totals and retains existing history on a small screen',
    (tester) async {
      final gateway = TestGateway();
      final c = await launchEditor(
        tester,
        gateway,
        adding: true,
        size: const Size(320, 640),
      );
      final before = c.state.sessions.single;
      expect(find.text('补记专注记录'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('save-focus-record')),
      );
      await tester.tap(find.byKey(const ValueKey('save-focus-record')));
      await tester.pumpAndSettle();
      expect(gateway.additions.length, 1);
      expect(gateway.edits, isEmpty);
      expect(c.state.sessions.length, 2);
      expect(c.state.sessions.first.id, before.id);
      expect(c.state.sessions.first.durationMs, before.durationMs);
      expect(c.state.sessions.last.durationMs, 1800000);
      expect(c.statistics.total, before.durationMs + 1800000);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('A missed session uses chosen clock times and task', (
    tester,
  ) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway, adding: true);
    await chooseEnd(tester, '19', '15');
    await tester.tap(find.byKey(const ValueKey('record-task-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('record-task-option-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(c.state.sessions.last.taskId, 'read');
    expect(c.state.sessions.last.durationMs, 105 * 60000);
    final chosenEnd = beijingTime(gateway.additions.single['endAt'] as int);
    expect(chosenEnd.hour, 19);
    expect(chosenEnd.minute, 15);
    expect(c.statistics.days[dayKey(chosenEnd)], c.statistics.total);
  });

  testWidgets('An invalid missed interval is not saved', (tester) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway, adding: true);
    await chooseEnd(tester, '17', '00');
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(find.text('结束时间必须晚于开始时间'), findsOneWidget);
    expect(gateway.additions, isEmpty);
    expect(c.state.sessions.length, 1);
  });

  testWidgets('Closing a missed session discards it', (tester) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway, adding: true);
    await tester.tap(find.byTooltip('关闭记录补记'));
    await tester.pumpAndSettle();
    expect(gateway.additions, isEmpty);
    expect(c.state.sessions.length, 1);
    expect(find.byType(FocusRecordEditor), findsNothing);
  });

  testWidgets('No task gives guidance instead of creating an invalid record', (
    tester,
  ) async {
    final gateway = TestGateway();
    gateway.data['tasks'] = [];
    await launchEditor(tester, gateway, adding: true);
    await tester.tap(find.byKey(const ValueKey('record-task-selector')));
    await tester.pumpAndSettle();
    expect(find.text('还没有学习任务，请先到待办页添加。'), findsOneWidget);
    await tester.tapAt(const Offset(15, 100));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(find.text('请先到待办页添加学习任务'), findsOneWidget);
    expect(gateway.additions, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Changing only the task keeps paused effective time', (
    tester,
  ) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway);
    final old = c.state.sessions.single;
    await tester.tap(find.byKey(const ValueKey('record-task-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('record-task-option-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(c.state.sessions.single.taskId, 'read');
    expect(c.state.sessions.single.durationMs, 3000000);
    expect(c.state.sessions.single.segments.length, 2);
    expect(gateway.edits.single['startAt'], old.startAt);
    expect(gateway.edits.single['endAt'], old.endAt);
    expect(find.byType(FocusRecordEditor), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edited end time updates duration and saves Beijing timestamps', (
    tester,
  ) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway);
    final start = c.state.sessions.single.startAt;
    await chooseEnd(tester, '11', '30');
    expect(find.text('原记录含暂停，保存后将按新的完整时段计算时长。'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(gateway.edits.single['endAt'], start + 5400000);
    expect(c.state.sessions.single.durationMs, 5400000);
    expect(c.state.sessions.single.segments.length, 1);
    expect(c.statistics.total, 5400000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('End before start shows an error without sending a save', (
    tester,
  ) async {
    final gateway = TestGateway();
    await launchEditor(tester, gateway);
    await chooseEnd(tester, '09', '00');
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(find.text('结束时间必须晚于开始时间'), findsOneWidget);
    expect(gateway.edits, isEmpty);
    expect(find.byType(FocusRecordEditor), findsOneWidget);
  });

  testWidgets('Closing the editor discards the draft', (tester) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway);
    await tester.tap(find.byKey(const ValueKey('record-task-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('record-task-option-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭记录编辑'));
    await tester.pumpAndSettle();
    expect(c.state.sessions.single.taskId, 'math');
    expect(gateway.edits, isEmpty);
  });

  testWidgets('Clock opens directly and cancelling keeps the original time', (
    tester,
  ) async {
    final gateway = TestGateway();
    final c = await launchEditor(tester, gateway);
    final before = c.state.sessions.single;
    await tester.tap(find.byKey(const ValueKey('record-start-time')));
    await tester.pumpAndSettle();
    expect(find.byType(WheelTimePickerDialog), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.text('调整开始时刻'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(gateway.edits.single['startAt'], before.startAt);
    expect(gateway.edits.single['endAt'], before.endAt);
    expect(c.state.sessions.single.durationMs, before.durationMs);
  });

  testWidgets(
    'Secondary date entry does not open a clock or alter time of day',
    (tester) async {
      final gateway = TestGateway();
      final c = await launchEditor(tester, gateway);
      final before = c.state.sessions.single;
      await tester.tap(find.byKey(const ValueKey('record-start-date')));
      await tester.pumpAndSettle();
      expect(find.text('调整开始日期'), findsOneWidget);
      expect(find.byTooltip('上个月'), findsOneWidget);
      expect(find.byType(WheelTimePickerDialog), findsNothing);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.byType(WheelTimePickerDialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey('save-focus-record')));
      await tester.pumpAndSettle();
      expect(gateway.edits.single['startAt'], before.startAt);
      expect(gateway.edits.single['endAt'], before.endAt);
    },
  );

  testWidgets('Editor can scroll to save on a small screen', (tester) async {
    final gateway = TestGateway();
    await launchEditor(tester, gateway, size: const Size(320, 640));
    await tester.ensureVisible(find.byKey(const ValueKey('save-focus-record')));
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(gateway.edits.length, 1);
    expect(tester.takeException(), isNull);
  });
}

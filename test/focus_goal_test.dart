import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/focus_goal_dialog.dart';
import 'package:shiguang_focus/focus_toggle.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/record_editor.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/tasks.dart';

import 'ctdp_gateway.dart';
import 'test_gateway.dart';

Future<FocusController> launchGoals(
  WidgetTester tester,
  TestGateway gateway, {
  int page = 1,
  Size size = const Size(412, 915),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final c = FocusController(gateway);
  addTearDown(c.dispose);
  await tester.pumpWidget(
    ShiguangApp(controller: c, startPolling: false, initialPage: page),
  );
  await tester.pumpAndSettle();
  return c;
}

Finder get goalInput => find.byKey(const ValueKey('focus-goal-input'));
Finder get goalConfirm => find.byKey(const ValueKey('confirm-focus-goal'));

void main() {
  testWidgets('常用时长只更新当前任务，切换正计时后仍记住时长', (tester) async {
    final c = await launchGoals(
      tester,
      TestGateway(),
      page: 2,
      size: const Size(320, 640),
    );
    await tester.tap(find.text('45分'));
    await tester.pumpAndSettle();
    expect(c.state.selected!.minutes, 45);
    expect(c.state.tasks.length, 2);
    expect(c.state.tasks.last.minutes, 25);
    await tester.tap(find.text('正计时'));
    await tester.pumpAndSettle();
    expect(c.state.countingDown, isFalse);
    expect(find.text('45分').hitTestable(), findsNothing);
    await tester.tap(find.text('倒计时'));
    await tester.pumpAndSettle();
    expect(c.state.clockMs, 45 * 60000);
    await tester.tap(find.byTooltip('开始专注'));
    await tester.pumpAndSettle();
    expect(c.state.active!.targetMs, 45 * 60000);
    expect(find.byType(ClockDigits), findsOneWidget);
    expect(find.text('自定义'), findsNothing);
    await tester.tap(find.byTooltip('切换简洁进度'));
    await tester.pumpAndSettle();
    expect(find.byType(ClockDigits), findsOneWidget);
    await tester.tap(find.byTooltip('暂停专注'));
    await tester.pumpAndSettle();
    expect(find.text('已暂停'), findsOneWidget);
    expect(find.text('结束并保存').hitTestable(), findsOneWidget);
  });

  testWidgets('本轮目标在计时与暂停时都出现在专注页', (tester) async {
    final c = await launchGoals(tester, TestGateway(), page: 2);
    const goal = '整理第三章错题并完成两道变式题';
    final title = find.text(goal);
    expect(title, findsNothing);
    expect(await c.command('start', {'goal': goal}), isTrue);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(title).data, goal);
    await c.command('pause');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(title).data, goal);
    await c.command('finish');
    await tester.pumpAndSettle();
    expect(title, findsNothing);
  });

  testWidgets('矮屏大字号下能滚动到结束操作，退出按钮固定', (tester) async {
    final c = await launchGoals(tester, TestGateway());
    await c.command('start', {'goal': '梳理第三章的全部笔记并完成本周错题复盘和拓展训练'});
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('专注'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(520, 340);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final exit = find.byTooltip('退出沉浸模式');
    final stop = find.descendant(
      of: find.byType(FocusScreen),
      matching: find.text('结束并保存'),
    );
    final exitRect = tester.getRect(exit);
    await tester.ensureVisible(stop);
    await tester.pumpAndSettle();
    expect(stop.hitTestable(), findsOneWidget);
    expect(tester.getRect(exit), exitRect);
    expect(tester.takeException(), isNull);
  });

  for (final entry in ['dock', 'task', 'immersive']) {
    testWidgets('Ordinary $entry starts directly or prompts when enabled', (
      tester,
    ) async {
      final g = TestGateway();
      final c = await launchGoals(tester, g);
      expect(find.text('学习待办'), findsNothing);
      if (entry == 'immersive') {
        await tester.tap(find.byTooltip('专注'));
        await tester.pumpAndSettle();
      }
      Future<void> open() async {
        if (entry == 'dock') {
          await tester.longPress(find.byTooltip('专注'));
        } else
          await tester.tap(
            entry == 'task'
                ? find.byTooltip('开始数学')
                : find.byTooltip('开始专注').first,
          );
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.byType(FocusGoalDialog), findsNothing);
      expect(c.state.active!.goal, isEmpty);
      expect(c.state.active!.running, isTrue);
      await c.command('finish');
      await c.command('setting', {'key': 'promptFocusGoal', 'value': true});
      await tester.pumpAndSettle();
      await open();
      expect(find.byType(FocusGoalDialog), findsOneWidget);
      expect(c.state.active, isNull);
      expect(g.calls.where((name) => name == 'start'), hasLength(1));
      expect(tester.widget<FilledButton>(goalConfirm).onPressed, isNotNull);
      await tester.enterText(goalInput, '  \n\u3000 ');
      await tester.pump();
      expect(tester.widget<FilledButton>(goalConfirm).onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('cancel-focus-goal')));
      await tester.pumpAndSettle();
      expect(c.state.active, isNull);
      expect(c.goalPromptOpen, isFalse);

      await open();
      expect(tester.widget<TextField>(goalInput).controller!.text, isEmpty);
      await tester.enterText(goalInput, '  完成第三章的 10 道练习题  ');
      await tester.pump();
      await tester.tap(goalConfirm);
      await tester.pumpAndSettle();
      expect(c.state.active!.goal, '完成第三章的 10 道练习题');
      expect(c.state.active!.running, isTrue);
      expect(g.calls.where((name) => name == 'start'), hasLength(2));

      await c.command('pause');
      await tester.pumpAndSettle();
      if (entry == 'dock') {
        await tester.longPress(find.byTooltip('专注'));
      } else
        await tester.tap(
          entry == 'task'
              ? find.byTooltip('继续数学')
              : find.byTooltip('继续专注').first,
        );
      await tester.pumpAndSettle();
      expect(find.byType(FocusGoalDialog), findsNothing);
      expect(c.state.active!.goal, '完成第三章的 10 道练习题');
      expect(g.calls.last, 'resume');

      await c.command('finish');
      await tester.pumpAndSettle();
      await open();
      expect(tester.widget<TextField>(goalInput).controller!.text, isEmpty);
      expect(c.state.active, isNull);
      await tester.tap(goalConfirm);
      await tester.pumpAndSettle();
      expect(c.state.active!.goal, isEmpty);
      expect(c.state.active!.running, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('CTDP still requires a commitment goal', (tester) async {
    final gateway = CtdpTestGateway('idle');
    await launchGoals(tester, gateway, page: 2);
    expect(find.text('自定义'), findsNothing);
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    expect(find.text('本轮专注承诺'), findsOneWidget);
    expect(tester.widget<FilledButton>(goalConfirm).onPressed, isNull);
    await tester.enterText(goalInput, ' \n\u3000 ');
    await tester.pump();
    expect(tester.widget<FilledButton>(goalConfirm).onPressed, isNull);
    expect(gateway.calls, isNot(contains('start')));
  });

  testWidgets('Repeated start requests open only one goal prompt', (
    tester,
  ) async {
    final g = TestGateway();
    (g.data['settings'] as Json)['promptFocusGoal'] = true;
    final c = await launchGoals(tester, g, page: 2);
    final onTap = tester
        .widget<FocusToggleButton>(find.byType(FocusToggleButton).first)
        .onTap!;
    onTap();
    onTap();
    await tester.pumpAndSettle();
    expect(find.byType(FocusGoalDialog), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cancel-focus-goal')));
    await tester.pumpAndSettle();
    expect(c.goalPromptOpen, isFalse);
  });

  testWidgets('Dark small-screen prompt stays usable above the keyboard', (
    tester,
  ) async {
    final g = TestGateway();
    (g.data['settings'] as Json)['theme'] = 'dark';
    (g.data['settings'] as Json)['promptFocusGoal'] = true;
    final c = await launchGoals(tester, g, page: 2, size: const Size(320, 640));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    await tester.enterText(goalInput, '认真复习今天的错题');
    await tester.pumpAndSettle();
    await tester.ensureVisible(goalConfirm);
    await tester.tap(goalConfirm);
    await tester.pumpAndSettle();
    expect(c.state.active!.goal, '认真复习今天的错题');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Session list and details prioritize goal; editor preserves it', (
    tester,
  ) async {
    final g = TestGateway();
    final now = beijingNow();
    final start = beijingEpoch(dayStart(now)) + 60000;
    (g.data['sessions'] as List).add({
      'id': 'goal-record',
      'taskId': 'math',
      'title': '数学',
      'goal': '完成第三章的 10 道练习题',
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
    final c = await launchGoals(tester, g, page: 3);
    final row = find.byKey(const ValueKey('focus-record-goal-record'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final title = tester.widget<Text>(
      find.descendant(of: row, matching: find.text('完成第三章的 10 道练习题')),
    );
    final rendered = tester.widget<RichText>(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is RichText && widget.text.toPlainText() == title.data,
        ),
      ),
    );
    expect(rendered.text.style?.fontWeight, FontWeight.w600);
    expect(title.maxLines, 2);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('任务分类 · 数学'), findsOneWidget);
    await tester.tap(find.text('编辑记录'));
    await tester.pumpAndSettle();
    expect(find.byType(FocusRecordEditor), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('record-goal-input')),
      '整理第三章错题并完成复盘',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('save-focus-record')));
    await tester.tap(find.byKey(const ValueKey('save-focus-record')));
    await tester.pumpAndSettle();
    expect(c.state.sessions.single.goal, '整理第三章错题并完成复盘');
    expect(c.state.sessions.single.durationMs, 3000000);
    expect(c.state.sessions.single.segments.length, 2);
    expect(tester.takeException(), isNull);
  });

  test('Legacy records and active rounds decode without inventing goals', () {
    final record = FocusSession.fromJson({
      'id': 'legacy',
      'taskId': 'math',
      'title': '数学',
      'color': '#087dff',
      'mode': 'down',
      'startAt': 0,
      'endAt': 20000,
      'durationMs': 20000,
      'segments': [
        {'start': 0, 'end': 20000},
      ],
    });
    expect(record.goal, isEmpty);
    expect(record.goalTitle, '数学');
  });
}

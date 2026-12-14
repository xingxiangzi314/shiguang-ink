import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/ctdp_task_result.dart';
import 'package:shiguang_focus/ctdp_ui.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';
import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;
import 'record_navigation.dart';

Future<void> showProtocolRecords(WidgetTester tester, FocusController c) async {
  final year = beijingTime(c.state.sessions.last.startAt).year;
  c.openStatisticsDate('$year-01-01');
  await tester.pumpAndSettle();
  await showStatsRecords(tester, period: FocusPeriod.year);
}

void main() {
  testWidgets('Link a standalone round and open progress from either round', (
    tester,
  ) async {
    final gateway = CtdpTestGateway('task-progress-independent')
      ..respond('linkTaskRound', 'task-progress-linked');
    final c = await mountProtocol(tester, gateway);
    final first = c.state.sessions.first;
    final last = c.state.sessions.last;
    await showProtocolRecords(tester, c);
    final latestRecord = find.byKey(ValueKey('focus-record-${last.id}'));
    await tester.ensureVisible(latestRecord);
    await tester.pumpAndSettle();
    await tester.tap(latestRecord);
    await tester.pumpAndSettle();
    final link = find.text('关联到已有目标');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('link-task-target-${first.id}')));
    await tester.pumpAndSettle();
    expect(gateway.requests.last.params, {
      'id': last.id,
      'previousId': first.id,
    });
    expect(c.state.sessions.last.taskThreadId, first.id);

    final recordRow = find.byKey(ValueKey('focus-record-${last.id}'));
    Finder field(String label) =>
        find.descendant(of: recordRow, matching: find.text(label));
    final title = tester.getRect(field(last.goalTitle));
    final status = tester.getRect(field('完成'));
    final category = tester.getRect(field(last.title));
    final start = tester.getRect(
      field('${dateText(beijingTime(last.startAt))} ${timeText(last.startAt)}'),
    );
    final duration = tester.getRect(field(durationText(last.durationMs)));
    expect(status.center.dy, closeTo(title.center.dy, 3));
    expect(status.right, closeTo(duration.right, .1));
    expect(duration.center.dy, closeTo(category.center.dy, .1));
    expect(duration.center.dy, closeTo(start.center.dy, .1));
    expect(tester.getSize(recordRow).height, closeTo(60, 1));

    final firstTrack = find.byKey(const ValueKey('task-branch-0'));
    final trackCanvas = TestRecordingCanvas();
    tester
        .widget<CustomPaint>(firstTrack)
        .painter!
        .paint(trackCanvas, tester.getSize(firstTrack));
    final [trackDraw, dotDraw] = trackCanvas.invocations
        .map((entry) => entry.invocation)
        .toList();
    expect(trackDraw.memberName, #drawPath);
    expect(dotDraw.memberName, #drawCircle);
    final branch = (trackDraw.positionalArguments.first as Path)
        .computeMetrics()
        .single;
    final tip = branch.getTangentForOffset(0)!;
    final dot = dotDraw.positionalArguments.first as Offset;
    expect((tip.position - dot).distance, lessThan(.1));
    expect(tip.vector.dx, lessThan(-.9));

    await showCtdpHistory(tester);
    final progress = find.byKey(const ValueKey('task-progress'));
    for (final record in [last, first]) {
      final marker = find.byKey(ValueKey('ctdp-timeline-node-${record.id}'));
      final graphRow = find
          .ancestor(of: marker, matching: find.byType(Stack))
          .first;
      final track = find.descendant(
        of: graphRow,
        matching: find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('task-branch-'),
        ),
      );
      final bounds = tester.getRect(track);
      final anchor = tester.getCenter(marker) - bounds.topLeft;
      final canvas = TestRecordingCanvas();
      tester.widget<CustomPaint>(track).painter!.paint(canvas, bounds.size);
      final draw = canvas.invocations.map((entry) => entry.invocation).single;
      expect(draw.memberName, #drawPath);
      final curve = (draw.positionalArguments.first as Path)
          .computeMetrics()
          .single;
      final isNewest = record == last;
      final tip = curve.getTangentForOffset(isNewest ? 0 : curve.length)!;
      expect((tip.position - anchor).distance, lessThan(.1));
      expect(tip.vector.dx, closeTo(isNewest ? -1 : 1, .1));

      final entry = find.byKey(ValueKey('timeline-task-progress-${record.id}'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(progress, findsOneWidget);
      expect(
        find.descendant(of: progress, matching: find.text('写完一张卷子')),
        findsOneWidget,
      );
      expect(find.text('已完成'), findsOneWidget);
      expect(find.text('· 共 2 轮'), findsOneWidget);
      final early = find.text('第 1 轮 · 写完前 6 道题');
      final late = find.text('第 2 轮 · 写完剩余题目');
      expect(tester.getTopLeft(early).dy, lessThan(tester.getTopLeft(late).dy));
      final reason = find.text('未完成原因：剩余题目留到下一轮');
      expect(reason, findsNothing);
      await tester.tap(early);
      await tester.pumpAndSettle();
      expect(reason, findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'An unfinished record can start its next round from CTDP history',
    (tester) async {
      final gateway = CtdpTestGateway('task-result-partial')
        ..respond('start', 'active-up');
      final c = await mountProtocol(tester, gateway);
      final record = c.state.sessions.single;
      await showCtdpHistory(tester);
      final button = find.byKey(ValueKey('continue-task-${record.id}'));
      final disclosure = find.byKey(
        ValueKey('timeline-task-result-${record.id}'),
      );
      expect(button, findsNothing);
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      expect(
        find.ancestor(of: button, matching: find.byType(TaskResultSummary)),
        findsOneWidget,
      );
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('上轮完成：'), findsOneWidget);
      await tester.tap(find.text('开始续做'));
      await tester.pumpAndSettle();
      expect(gateway.requests.last.params, {'continueFrom': record.id});
      expect(c.state.active, isNotNull);
      expect(find.byTooltip('暂停${c.state.active!.title}'), findsOneWidget);
    },
  );

  testWidgets('Both views color outcomes and timeline reasons expand on tap', (
    tester,
  ) async {
    final g = CtdpTestGateway('task-result-partial')
      ..includeCompletedTaskResult();
    final c = await mountProtocol(tester, g);
    await showProtocolRecords(tester, c);
    void checkStatus() {
      final complete = find.text('完成');
      final incomplete = find.text('未完成');
      final colors = AppColors.of(tester.element(complete));
      expect(tester.widget<Text>(complete).style!.color, colors.blue);
      expect(tester.widget<Text>(incomplete).style!.color, colors.coralInk);
    }

    checkStatus();
    await showCtdpHistory(tester);
    checkStatus();

    final incomplete = find.text('未完成');
    final title = find.text('背完 Unit 6 的前 20 个单词');
    final reason = find.textContaining('未完成原因：生词比预期多');
    expect(
      tester.getRect(incomplete).left,
      greaterThan(tester.getRect(title).right),
    );
    final titleStyle = tester.widget<Text>(title).style!;
    expect(
      tester.getCenter(incomplete).dy - tester.getTopLeft(title).dy,
      inInclusiveRange(0, titleStyle.fontSize! * titleStyle.height!),
    );
    expect(reason, findsNothing);
    await tester.ensureVisible(incomplete);
    await tester.tap(incomplete);
    await tester.pumpAndSettle();
    expect(reason, findsOneWidget);
    await tester.tap(incomplete);
    await tester.pumpAndSettle();
    expect(reason, findsNothing);
  });

  testWidgets(
    'Record details show original target and reason with actions visible',
    (tester) async {
      final c = await mountProtocol(
        tester,
        CtdpTestGateway('task-result-partial'),
      );
      final r = c.state.sessions.single;
      await showProtocolRecords(tester, c);
      await tester.ensureVisible(find.byKey(ValueKey('focus-record-${r.id}')));
      await tester.tap(find.byKey(ValueKey('focus-record-${r.id}')));
      await tester.pumpAndSettle();
      expect(find.textContaining('原目标：背完 Unit 6 的 30 个单词'), findsOneWidget);
      expect(find.textContaining('未完成原因：生词比预期多'), findsOneWidget);
      expect(find.text('编辑记录').hitTestable(), findsOneWidget);
      expect(find.text('删除记录').hitTestable(), findsOneWidget);
    },
  );
  testWidgets('Task outcome is required independently of focus commitment', (
    tester,
  ) async {
    final g = CtdpTestGateway('task-result-pending');
    final c = await mountProtocol(tester, g);
    await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
    await tester.tap(find.byKey(const ValueKey('ctdp-review')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('ctdp-confirm-completion')),
    );
    await tester.tap(find.byKey(const ValueKey('ctdp-confirm-completion')));
    await tester.pumpAndSettle();
    expect(find.text('请选择预设任务是否完成'), findsOneWidget);
    expect(c.state.ctdp.mainCount, 0);
    expect(g.requests.where((e) => e.name == 'ctdpConfirm'), isEmpty);
  });

  testWidgets(
    'Uninterrupted partial task requires work and reason and updates record and proof',
    (tester) async {
      final g = CtdpTestGateway('task-result-pending')
        ..respond('ctdpConfirm', 'task-result-partial');
      final c = await mountProtocol(tester, g);
      final duration = c.statistics.total;
      await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
      await tester.tap(find.byKey(const ValueKey('ctdp-review')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('未完成'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-confirm-completion')),
      );
      await tester.tap(find.byKey(const ValueKey('ctdp-confirm-completion')));
      await tester.pumpAndSettle();
      expect(find.text('请填写实际完成内容和未完成原因'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-completed-work')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-completed-work')),
        '背完 Unit 6 的前 20 个单词',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-incomplete-reason')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-incomplete-reason')),
        '生词比预期多，复习和默写用时较长',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-confirm-completion')),
      );
      await tester.tap(find.byKey(const ValueKey('ctdp-confirm-completion')));
      await tester.pumpAndSettle();
      expect(g.requests.last.params, {
        'taskCompleted': false,
        'completedWork': '背完 Unit 6 的前 20 个单词',
        'incompleteReason': '生词比预期多，复习和默写用时较长',
      });
      expect(c.state.ctdp.mainCount, 1);
      expect(c.state.sessions.single.goalTitle, '背完 Unit 6 的前 20 个单词');
      expect(
        c.state.ctdp.nodes.single['goal'],
        c.state.sessions.single.goalTitle,
      );
      expect(
        c.state.sessions.single.taskResult!['plannedGoal'],
        '背完 Unit 6 的 30 个单词',
      );
      expect(c.statistics.total, duration);
      expect(find.byType(ProtocolReviewSheet), findsNothing);
    },
  );

  testWidgets(
    'Partial report on a small screen remains usable above the keyboard',
    (tester) async {
      final g = CtdpTestGateway('task-result-pending');
      await mountProtocol(tester, g, size: const Size(320, 640));
      await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
      await tester.tap(find.byKey(const ValueKey('ctdp-review')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('未完成'));
      await tester.tap(find.text('未完成'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-incomplete-reason')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-incomplete-reason')),
        '预估不足',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-confirm-completion')),
      );
      expect(
        find.byKey(const ValueKey('ctdp-confirm-completion')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

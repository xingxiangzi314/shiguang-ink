import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/ctdp_ui.dart';
import 'package:shiguang_focus/ctdp_timeline.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/ui.dart';

import 'ctdp_gateway.dart';
import 'record_navigation.dart';

Future<FocusController> mountProtocol(
  WidgetTester tester,
  CtdpTestGateway g, {
  Size size = const Size(412, 915),
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (dark) (g.data['settings'] as Json)['theme'] = 'dark';
  final c = FocusController(g);
  addTearDown(c.dispose);
  await tester.pumpWidget(ShiguangApp(controller: c, startPolling: false));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'Precedents open from a standard row below the reservation switch',
    (tester) async {
      await mountProtocol(tester, CtdpTestGateway('precedents'));
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      final settings = find.text('CTDP 链式专注');
      await tester.ensureVisible(settings);
      await tester.pumpAndSettle();
      final row = find
          .ancestor(of: settings, matching: find.byType(InkWell))
          .first;
      final standardHeight = tester.getSize(row).height;
      await tester.tap(settings);
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('ctdp-precedents-entry'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      final reservation = find.byKey(
        const ValueKey('ctdp-reservation-enabled'),
      );
      expect(
        tester.getTopLeft(entry).dy,
        greaterThan(tester.getBottomLeft(reservation).dy),
      );
      expect(tester.getSize(entry).height, standardHeight);
      expect(find.text('规则'), findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ctdp-precedents-page')),
        findsOneWidget,
      );
      expect(find.text('专注链判例'), findsOneWidget);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(entry.hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'Approved pause resumes the same round without a second judgment',
    (tester) async {
      final g = CtdpTestGateway('active')
        ..respond('pause', 'interruption')
        ..respond('ctdpResolve', 'precedents')
        ..respond('resume', 'resumed');
      final c = await mountProtocol(tester, g);
      final goal = c.state.active!.goal;
      final count = c.state.ctdp.mainCount;
      await tester.tap(find.byTooltip('专注'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('暂停专注').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-precedent-label')),
        '必要来电',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-precedent-scope')),
        '必须即时接听的来电，处理后继续本轮',
      );
      final save = find.byKey(const ValueKey('ctdp-save-decision'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolReviewSheet), findsNothing);
      expect(c.state.active!.running, isFalse);
      expect(c.state.ctdp.pending, isNull);
      await tester.ensureVisible(find.byTooltip('继续专注').first);
      await tester.tap(find.byTooltip('继续专注').first);
      await tester.pumpAndSettle();
      expect(g.requests.last.name, 'resume');
      expect(c.state.active!.running, isTrue);
      expect(c.state.active!.goal, goal);
      expect(c.state.ctdp.mainCount, count);
      expect(c.state.ctdp.pending, isNull);
      expect(find.byType(ProtocolReviewSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Reservation rule hides its entry but keeps auxiliary history', (
    tester,
  ) async {
    final g = CtdpTestGateway('idle');
    final reply = protocolFixture('idle');
    (reply['ctdp'] as Json)['reservationEnabled'] = false;
    g.responses['ctdpConfigure'] = reply;
    final c = await mountProtocol(tester, g);
    await tester.tap(find.byKey(const ValueKey('ctdp-details')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('ctdp-reservation-enabled')),
    );
    await tester.tap(find.byKey(const ValueKey('ctdp-reservation-enabled')));
    await tester.pumpAndSettle();
    expect(g.requests.last.params, {'reservationEnabled': false});
    expect(c.state.ctdp.reservationEnabled, isFalse);
    expect(c.state.ctdp.auxCount, 8);
    expect(find.text('预约启动窗口'), findsNothing);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ctdp-reserve')), findsNothing);
    expect(
      find.text('直接开始，无需预约'),
      findsNothing,
    ); // part of the two-line summary
    expect(find.textContaining('直接开始，无需预约'), findsOneWidget);
  });

  testWidgets(
    'Changing an established timer mode requires archive confirmation',
    (tester) async {
      final g = CtdpTestGateway('idle')
        ..respond('ctdpConfigure', 'optional-up');
      final c = await mountProtocol(tester, g);
      await tester.tap(find.byKey(const ValueKey('ctdp-details')));
      await tester.pumpAndSettle();
      final up = find.descendant(
        of: find.byKey(const ValueKey('ctdp-focus-mode')),
        matching: find.text('正计时'),
      );
      await tester.tap(up);
      await tester.pumpAndSettle();
      expect(find.text('更改专注链计时方式？'), findsOneWidget);
      final archive = tester.element(find.text('归档并更改'));
      expect(
        DefaultTextStyle.of(archive).style.color,
        AppColors.of(archive).dangerInk,
      );
      expect(g.requests.where((r) => r.name == 'ctdpConfigure'), isEmpty);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.focusMode, 'down');
      await tester.tap(up);
      await tester.pumpAndSettle();
      await tester.tap(find.text('归档并更改'));
      await tester.pumpAndSettle();
      expect(g.requests.last.params, {'focusMode': 'up'});
      expect(c.state.countingDown, isFalse);
      expect(c.state.clockMs, 0);
    },
  );

  testWidgets(
    'Count-up clock follows native protocol mode and actual elapsed time',
    (tester) async {
      final gateway = CtdpTestGateway('active-up');
      (gateway.data['settings'] as Json)['dial'] = 'digits';
      final c = await mountProtocol(tester, gateway);
      expect(c.state.countingDown, isFalse);
      expect(c.state.clockMs, 750000);
      await tester.tap(find.byTooltip('专注'));
      await tester.pumpAndSettle();
      expect(find.text('12:30'), findsOneWidget);
      expect(find.textContaining('正计时'), findsWidgets);
    },
  );

  testWidgets(
    'History cards filter operations and the All button restores both chains',
    (tester) async {
      final gateway = CtdpTestGateway('history-events');
      final events = (gateway.data['ctdp'] as Json)['events'] as List;
      events.add({
        ...(events.first as Json),
        'id': 'preview-focus-operation',
        'kind': 'withdrawn',
        'chainKind': 'main',
        'detail': '撤回本轮暂停',
      });
      await mountProtocol(tester, gateway);
      await showCtdpHistory(tester);
      expect(find.byType(ProtocolTimeline), findsOneWidget);
      expect(find.text('预约链 · 发起预约'), findsOneWidget);
      expect(find.text('预约链 · 判例允许'), findsOneWidget);
      expect(find.text('专注链 · 撤回操作'), findsOneWidget);
      expect(find.text('操作与变更日志'), findsNothing);
      expect(find.textContaining('从第一轮开始'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ctdp-history-main')));
      await tester.pumpAndSettle();
      expect(find.text('预约链 · 发起预约'), findsNothing);
      expect(find.text('专注链 · 撤回操作'), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ctdp-history-aux')));
      await tester.pumpAndSettle();
      expect(find.text('专注链 · 撤回操作'), findsNothing);
      expect(find.text('预约链 · 发起预约'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ctdp-history-all')));
      await tester.pumpAndSettle();
      expect(find.text('专注链 · 撤回操作'), findsOneWidget);
      expect(find.text('预约链 · 发起预约'), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNothing);
    },
  );

  testWidgets(
    'Timeline keeps one proof per success and can load older entries',
    (tester) async {
      final g = CtdpTestGateway('history');
      final protocol = g.data['ctdp'] as Json;
      final base = (protocol['events'] as List).first as Json;
      for (var i = 0; i < 35; i++) {
        (protocol['events'] as List).add({
          ...base,
          'id': 'older-$i',
          'kind': 'reserved',
          'at': 1 + i,
          'detail': '较早预约 $i',
        });
      }
      await mountProtocol(tester, g);
      await showCtdpHistory(tester);
      expect(find.text('专注链 · 节点 #13'), findsOneWidget);
      expect(find.text('专注链 · 链条归档'), findsOneWidget);
      final historyTab = find.text('CTDP 历史');
      final tabCenter = tester.getCenter(historyTab);
      final more = find.byKey(const ValueKey('ctdp-timeline-more'));
      for (var page = 0; page < 4 && more.evaluate().isNotEmpty; page++) {
        for (
          var scroll = 0;
          scroll < 30 && more.hitTestable().evaluate().isEmpty;
          scroll++
        ) {
          await tester.drag(
            find.byKey(const PageStorageKey('ctdp-history-scroll')),
            const Offset(0, -600),
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(more);
        await tester.pumpAndSettle();
      }
      expect(find.text('较早预约 0'), findsOneWidget);
      expect(find.text('专注链 · success'), findsNothing);
      // The fixed heading shrinks about its center when the list scrolls.
      expect(tester.getCenter(historyTab), tabCenter);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A reserved task cannot be silently replaced by another task row',
    (tester) async {
      final g = CtdpTestGateway('reservation');
      final c = await mountProtocol(tester, g);
      final other = c.state.tasks.firstWhere((t) => t.id == 'read');
      final button = find.byTooltip('开始${other.title}');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('请先处理当前预约，再切换任务'), findsOneWidget);
      expect(find.byKey(const ValueKey('focus-goal-dialog')), findsNothing);
      expect(c.state.ctdp.reservation!['taskId'], 'learn');
      expect(g.calls.where((name) => name == 'start'), isEmpty);
    },
  );

  testWidgets('CTDP can be enabled through settings and stays optional', (
    tester,
  ) async {
    final g = CtdpTestGateway('idle')..respond('ctdpConfigure', 'idle');
    (g.data['ctdp'] as Json)['enabled'] = false;
    final c = await mountProtocol(tester, g);
    expect(find.byKey(const ValueKey('ctdp-summary')), findsNothing);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('CTDP 链式专注'));
    await tester.tap(find.text('CTDP 链式专注'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ctdp-enabled')));
    await tester.pumpAndSettle();
    expect(c.state.ctdp.enabled, isTrue);
    expect(g.requests.last.params, {'enabled': true});
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Reservation is a real promise; goal confirmation starts both ledgers correctly',
    (tester) async {
      final g = CtdpTestGateway('idle')
        ..respond('ctdpReserve', 'reservation')
        ..respond('start', 'active');
      final c = await mountProtocol(tester, g);
      await tester.ensureVisible(find.byKey(const ValueKey('ctdp-reserve')));
      await tester.tap(find.byKey(const ValueKey('ctdp-reserve')));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.mainCount, 12);
      expect(c.state.ctdp.auxCount, 8);
      expect(find.text('12:42'), findsOneWidget);
      final cancel = tester.element(find.text('取消预约'));
      expect(
        DefaultTextStyle.of(cancel).style.color,
        AppColors.of(cancel).dangerInk,
      );
      expect(g.requests.last.name, 'ctdpReserve');
      await tester.tap(find.byKey(const ValueKey('ctdp-start-reserved')));
      await tester.pumpAndSettle();
      expect(find.text('本轮专注承诺'), findsOneWidget);
      final input = find.byKey(const ValueKey('focus-goal-input'));
      expect(tester.widget<TextField>(input).decoration?.hintText, isNull);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('confirm-focus-goal')),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(input, '整理第三章错题并完成复盘');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('confirm-focus-goal')));
      await tester.pumpAndSettle();
      expect(g.requests.last.params['goal'], '整理第三章错题并完成复盘');
      expect(c.state.ctdp.auxCount, 9);
      expect(c.state.ctdp.mainCount, 12);
      expect(c.state.active!.protocol, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Closing an unconfirmed user pause withdraws it and resumes the round',
    (tester) async {
      final g = CtdpTestGateway('active')
        ..respond('pause', 'interruption')
        ..respond('ctdpWithdraw', 'resumed');
      final c = await mountProtocol(tester, g);
      await tester.tap(find.byTooltip('专注'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('暂停专注').first);
      await tester.pumpAndSettle();
      expect(find.text('本轮中断判定'), findsOneWidget);
      expect(c.state.active!.running, isFalse);
      final decision = find.text('认定断链');
      final colors = AppColors.of(tester.element(decision));
      expect(tester.widget<Text>(decision).style!.color, colors.dangerInk);
      await tester.tap(decision);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(decision).style!.color, colors.dangerOnInk);
      final archive = tester.element(find.text('归档并结束本链'));
      expect(DefaultTextStyle.of(archive).style.color, colors.dangerInk);
      await tester.tap(find.byKey(const ValueKey('ctdp-close-review')));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.pending, isNull);
      expect(c.state.active!.running, isTrue);
      expect(find.byType(ProtocolReviewSheet), findsNothing);
      expect(g.requests.last.name, 'ctdpWithdraw');
      expect(g.calls.where((name) => name == 'resume'), isEmpty);
    },
  );

  testWidgets('A new precedent requires a name and explicit scope', (
    tester,
  ) async {
    final g = CtdpTestGateway('interruption')
      ..respond('ctdpResolve', 'precedents');
    final c = await mountProtocol(tester, g);
    await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
    await tester.tap(find.byKey(const ValueKey('ctdp-review')));
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('ctdp-save-decision'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('请填写判例名称与具体适用条件'), findsOneWidget);
    expect(g.calls.where((name) => name == 'ctdpResolve'), isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('ctdp-precedent-label')),
      '必要来电',
    );
    await tester.enterText(
      find.byKey(const ValueKey('ctdp-precedent-scope')),
      '仅限必须即时接听的工作或家人来电，处理后继续本轮',
    );
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(g.requests.last.params['decision'], 'allow');
    expect(g.requests.last.params['scope'], contains('处理后继续本轮'));
    expect(c.state.ctdp.pending, isNull);
    expect(c.state.active!.running, isFalse);
    expect(c.state.ctdp.rules('main').length, 1);
  });

  testWidgets(
    'Completion requires personal confirmation before main-chain progress',
    (tester) async {
      final g = CtdpTestGateway('completion')
        ..respond('ctdpConfirm', 'confirmed');
      final c = await mountProtocol(tester, g);
      expect(c.state.ctdp.mainCount, 12);
      final duration = c.statistics.total;
      await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
      await tester.tap(find.byKey(const ValueKey('ctdp-review')));
      await tester.pumpAndSettle();
      expect(find.text('确认本轮专注'), findsWidgets);
      await tester.ensureVisible(find.text('已完成'));
      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('ctdp-confirm-completion')),
      );
      await tester.tap(find.byKey(const ValueKey('ctdp-confirm-completion')));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.mainCount, 13);
      expect(c.statistics.total, duration);
      expect(c.state.sessions.last.protocol!['outcome'], 'success');
      expect(find.byType(ProtocolReviewSheet), findsNothing);
    },
  );

  testWidgets('Rule settings lock during an unresolved commitment', (
    tester,
  ) async {
    await mountProtocol(tester, CtdpTestGateway('interruption'));
    await tester.ensureVisible(find.byKey(const ValueKey('ctdp-details')));
    await tester.tap(find.byKey(const ValueKey('ctdp-details')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('ctdp-enabled')))
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<Switch>(
            find.byKey(const ValueKey('ctdp-reservation-enabled')),
          )
          .onChanged,
      isNull,
    );
    final modes = tester.widgetList<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('ctdp-focus-mode')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(modes, hasLength(2));
    expect(modes.every((button) => button.onPressed == null), isTrue);
    await tester.tap(find.text('最少专注时间'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets(
    'Minimum editor submits the new value and retains the current chain and precedents',
    (tester) async {
      final g = CtdpTestGateway('minimum-before')
        ..respond('ctdpConfigure', 'minimum-after');
      final c = await mountProtocol(tester, g);
      final id = c.state.ctdp.mainId, count = c.state.ctdp.mainCount;
      final ruleId = c.state.ctdp.precedents.single['id'];
      await tester.ensureVisible(find.byKey(const ValueKey('ctdp-details')));
      await tester.tap(find.byKey(const ValueKey('ctdp-details')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最少专注时间'));
      await tester.pumpAndSettle();
      expect(find.textContaining('保留当前专注链和判例'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('ctdp-minutes-input')),
        '1',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ctdp-save-minutes')));
      await tester.pumpAndSettle();
      expect(g.requests.last.params, {'focusMinutes': 1});
      expect(c.state.ctdp.focusMinutes, 1);
      expect(c.state.ctdp.mainId, id);
      expect(c.state.ctdp.mainCount, count);
      expect(c.state.ctdp.precedents.single['id'], ruleId);
      expect(c.state.ctdp.history, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'Small-screen judgment can be submitted above keyboard; dark=$dark',
      (tester) async {
        final g = CtdpTestGateway('interruption')
          ..respond('ctdpResolve', 'precedents');
        await mountProtocol(tester, g, size: const Size(320, 640), dark: dark);
        await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
        await tester.tap(find.byKey(const ValueKey('ctdp-review')));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 250);
        addTearDown(tester.view.resetViewInsets);
        final label = find.byKey(const ValueKey('ctdp-precedent-label'));
        await tester.ensureVisible(label);
        await tester.enterText(label, '必要来电');
        final scope = find.byKey(const ValueKey('ctdp-precedent-scope'));
        await tester.ensureVisible(scope);
        await tester.enterText(scope, '必须即时接听的工作电话，结束后继续本轮');
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(scope);
        expect(field.decoration!.labelText, isNull);
        final externalLabel = find.text('具体适用条件');
        expect(
          tester.getBottomLeft(externalLabel).dy,
          lessThan(tester.getTopLeft(scope).dy),
        );
        final save = find.byKey(const ValueKey('ctdp-save-decision'));
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(g.requests.last.name, 'ctdpResolve');
        expect(tester.takeException(), isNull);
      },
    );
  }
}

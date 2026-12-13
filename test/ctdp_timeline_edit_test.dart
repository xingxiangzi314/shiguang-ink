import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/wheel_time_picker.dart';

import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;
import 'ctdp_test_tools_test.dart' show manager;
import 'record_navigation.dart';

Future<FocusController> history(
  WidgetTester tester,
  CtdpTestGateway g, {
  Size size = const Size(412, 915),
}) async {
  final c = await mountProtocol(tester, g, size: size);
  await showCtdpHistory(tester);
  g.requests.clear();
  return c;
}

Future<void> openMenu(WidgetTester tester, String id) async {
  final menu = find.byKey(ValueKey('timeline-menu-$id'));
  await tester.ensureVisible(menu);
  await tester.pumpAndSettle();
  await tester.tap(menu);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Normal history hides timeline editing controls', (tester) async {
    final g = CtdpTestGateway('test-timeline');
    (g.data['ctdp'] as Json)['testMode'] = false;
    await history(tester, g);
    expect(find.byTooltip('编辑时间线记录'), findsNothing);
  });

  testWidgets(
    'History edits one log with a wheel time picker and refreshes ordering',
    (tester) async {
      final g = CtdpTestGateway('test-timeline')
        ..respond('ctdpTestSaveEvent', 'test-timeline-edited');
      final c = await history(tester, g);
      final event = c.state.ctdp.events.last;
      final records = c.state.sessions.length, count = c.state.ctdp.mainCount;
      await openMenu(tester, event['id'] as String);
      await tester.tap(find.text('编辑记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('timeline-edit-time')));
      await tester.pumpAndSettle();
      expect(find.byType(WheelTimePickerDialog), findsOneWidget);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('timeline-edit-detail')),
        '必要来电 · 已核对说明',
      );
      await tester.tap(find.byKey(const ValueKey('timeline-edit-save')));
      await tester.pumpAndSettle();
      expect(g.requests.last.name, 'ctdpTestSaveEvent');
      expect(g.requests.last.params, {
        'id': event['id'],
        'at': event['at'],
        'detail': '必要来电 · 已核对说明',
      });
      expect(c.state.ctdp.events.last['detail'], '必要来电 · 已核对说明');
      expect(c.state.sessions.length, records);
      expect(c.state.ctdp.mainCount, count);
      expect(find.byKey(const ValueKey('timeline-edit-save')), findsNothing);
    },
  );

  testWidgets(
    'Deleting a timeline log removes only that entry with confirmation',
    (tester) async {
      final g = CtdpTestGateway('test-timeline-edited')
        ..respond('ctdpTestDeleteEvent', 'test-timeline-deleted');
      final c = await history(tester, g);
      final event = c.state.ctdp.events.last;
      final length = c.state.ctdp.events.length, total = c.statistics.total;
      await openMenu(tester, event['id'] as String);
      await tester.tap(find.text('删除记录'));
      await tester.pumpAndSettle();
      expect(g.requests, isEmpty);
      expect(find.text('仅删除这条操作日志，专注时长、判例和链条节点保留。'), findsOneWidget);
      await tester.tap(find.text('删除记录').last);
      await tester.pumpAndSettle();
      expect(g.requests.last.name, 'ctdpTestDeleteEvent');
      expect(c.state.ctdp.events.length, length - 1);
      expect(c.statistics.total, total);
      expect(
        find.byKey(ValueKey('timeline-menu-${event['id']}')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Test manager has a timeline tab and active timers lock log editing',
    (tester) async {
      final g = CtdpTestGateway('test-timeline');
      g.data['active'] = protocolFixture('active')['active'];
      final c = await manager(tester, g);
      await tester.tap(find.text('时间线'));
      await tester.pumpAndSettle();
      final menu = find.byKey(
        ValueKey('timeline-menu-${c.state.ctdp.events.last['id']}'),
      );
      expect(tester.widget<PopupMenuButton<String>>(menu).enabled, isFalse);
      expect(find.text('当前有计时或待处理事项，结束后可编辑日志。'), findsOneWidget);
    },
  );

  testWidgets(
    'Small screen log editor handles keyboard and failed saves without closing',
    (tester) async {
      final g = CtdpTestGateway('test-timeline');
      final c = await history(tester, g, size: const Size(320, 640));
      await openMenu(tester, c.state.ctdp.events.last['id'] as String);
      await tester.tap(find.text('编辑记录'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('timeline-edit-detail')),
        '',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('timeline-edit-save')),
      );
      await tester.tap(find.byKey(const ValueKey('timeline-edit-save')));
      await tester.pumpAndSettle();
      expect(g.requests, isEmpty);
      expect(find.text('请填写记录内容，时间不能晚于现在'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('timeline-edit-detail')),
        '调整后的记录',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('timeline-edit-save')),
      );
      await tester.tap(find.byKey(const ValueKey('timeline-edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('保存失败，请确认测试开关已开启且没有待处理事项'), findsOneWidget);
      expect(find.byKey(const ValueKey('timeline-edit-save')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

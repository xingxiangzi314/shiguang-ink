import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/ctdp_test_tools.dart';
import 'package:shiguang_focus/models.dart';

import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;

Future<FocusController> manager(
  WidgetTester tester,
  CtdpTestGateway g, {
  Size size = const Size(412, 915),
}) async {
  final c = await mountProtocol(tester, g, size: size);
  await tester.tap(find.byKey(const ValueKey('ctdp-details')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('ctdp-test-tools')));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('Hidden switch needs seven version taps and can be turned off', (
    tester,
  ) async {
    final g = CtdpTestGateway('history')..respond('ctdpTestMode', 'test-tools');
    final c = await mountProtocol(tester, g);
    await tester.tap(find.byKey(const ValueKey('ctdp-details')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ctdp-test-tools')), findsNothing);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('关于软件'));
    await tester.tap(find.text('关于软件'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('使用帮助与关于'));
    await tester.tap(find.text('使用帮助与关于'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byKey(const ValueKey('about-version')));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('ctdp-test-mode')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('about-version')));
    await tester.pumpAndSettle();
    expect(c.state.ctdp.testMode, isFalse);
    await tester.tap(find.byKey(const ValueKey('ctdp-test-mode')));
    await tester.pumpAndSettle();
    expect(c.state.ctdp.testMode, isTrue);
    expect(g.requests.last.params, {'enabled': true});
    await tester.tap(find.byKey(const ValueKey('about-open-test-tools')));
    await tester.pumpAndSettle();
    expect(find.byType(CtdpTestToolsPage), findsOneWidget);
    g.respond('ctdpTestMode', 'test-off');
    await tester.tap(find.byKey(const ValueKey('test-tools-switch')));
    await tester.pumpAndSettle();
    expect(c.state.ctdp.testMode, isFalse);
    expect(find.byType(CtdpTestToolsPage), findsNothing);
  });

  testWidgets(
    'Test rule editor saves name scope and original chain ownership',
    (tester) async {
      final g = CtdpTestGateway('test-tools')
        ..respond('ctdpTestSaveRule', 'test-rule-edited');
      final c = await manager(tester, g);
      final rule = c.state.ctdp.precedents.first;
      await tester.tap(find.byKey(ValueKey('test-edit-rule-${rule['id']}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('test-edit-first')),
        '临时事务',
      );
      await tester.enterText(
        find.byKey(const ValueKey('test-edit-second')),
        '仅限必须立即处理的临时事务，处理完后继续专注',
      );
      expect(find.text('暂停与提前结束共用'), findsOneWidget);
      expect(find.byKey(const ValueKey('test-rule-action')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('test-edit-save')));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.precedents.first['label'], '临时事务');
      expect(c.state.ctdp.precedents.first['chainId'], rule['chainId']);
      expect(g.requests.last.name, 'ctdpTestSaveRule');
      expect(g.requests.last.params['action'], 'focusInterruption');
      expect(find.byKey(const ValueKey('test-rule-action')), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('Deleting a test rule updates list while keeping study time', (
    tester,
  ) async {
    final g = CtdpTestGateway('test-tools')
      ..respond('ctdpTestDeleteRule', 'test-rule-deleted');
    final c = await manager(tester, g);
    final total = c.statistics.total, rule = c.state.ctdp.precedents.first;
    await tester.tap(find.byKey(ValueKey('test-delete-rule-${rule['id']}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(c.state.ctdp.precedents, isEmpty);
    expect(c.statistics.total, total);
    expect(find.text('暂无判例'), findsOneWidget);
  });

  testWidgets(
    'Chain controls adjust count and longest without changing totals',
    (tester) async {
      final g = CtdpTestGateway('test-tools')
        ..respond('ctdpTestSaveChain', 'test-chain-raised');
      final c = await manager(tester, g);
      final total = c.statistics.total;
      await tester.tap(find.text('链条').first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('test-edit-chain-${c.state.ctdp.auxId}')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('test-edit-first')),
        '12',
      );
      await tester.enterText(
        find.byKey(const ValueKey('test-edit-second')),
        '12',
      );
      await tester.tap(find.byKey(const ValueKey('test-edit-save')));
      await tester.pumpAndSettle();
      expect(c.state.ctdp.auxCount, 12);
      expect(c.state.ctdp.auxBest, 12);
      expect(c.statistics.total, total);
      expect(g.requests.last.params, {
        'id': c.state.ctdp.auxId,
        'count': 12,
        'best': 12,
      });
    },
  );

  testWidgets('Invalid chain fields stay in editor without a native mutation', (
    tester,
  ) async {
    final g = CtdpTestGateway('test-tools');
    final c = await manager(tester, g);
    await tester.tap(find.text('链条').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('test-edit-chain-${c.state.ctdp.mainId}')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('test-edit-first')), '');
    await tester.tap(find.byKey(const ValueKey('test-edit-save')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(g.requests.where((r) => r.name == 'ctdpTestSaveChain'), isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Active timer makes test data read only while switch remains available',
    (tester) async {
      final g = CtdpTestGateway('active');
      (g.data['ctdp'] as Json)['testMode'] = true;
      final c = await manager(tester, g);
      await tester.tap(find.text('链条').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byKey(ValueKey('test-edit-chain-${c.state.ctdp.mainId}')),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('当前有计时或待处理事项，结束后可编辑。'), findsOneWidget);
      expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('test-tools-switch')))
            .onChanged,
        isNotNull,
      );
    },
  );

  testWidgets('Small-screen rule editor remains usable above keyboard', (
    tester,
  ) async {
    final g = CtdpTestGateway('test-tools')
      ..respond('ctdpTestSaveRule', 'test-rule-edited');
    final c = await manager(tester, g, size: const Size(320, 640));
    await tester.tap(
      find.byKey(
        ValueKey('test-edit-rule-${c.state.ctdp.precedents.first['id']}'),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('test-edit-second')));
    await tester.enterText(
      find.byKey(const ValueKey('test-edit-second')),
      '仅限必须立即处理的事务',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('test-edit-save')));
    await tester.tap(find.byKey(const ValueKey('test-edit-save')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

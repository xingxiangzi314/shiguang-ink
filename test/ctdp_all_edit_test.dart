import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'ctdp_gateway.dart';
import 'ctdp_timeline_edit_test.dart' show history, openMenu;

void main() {
  testWidgets(
    'Archived timeline entry opens chain editor and saves its reason',
    (tester) async {
      final g = CtdpTestGateway('all-edit-base')
        ..respond('ctdpTestSaveChain', 'all-edit-archive-saved');
      final c = await history(tester, g);
      final archive = c.state.ctdp.history.first;
      await openMenu(tester, archive['id'] as String);
      await tester.tap(find.text('调整链条'));
      await tester.pumpAndSettle();
      expect(find.text('调整链条'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('test-edit-second')),
        '测试阶段归档说明已修正',
      );
      await tester.tap(find.byKey(const ValueKey('test-edit-save')));
      await tester.pumpAndSettle();
      expect(g.requests.last.name, 'ctdpTestSaveChain');
      expect(g.requests.last.params, {
        'id': archive['id'],
        'count': 13,
        'reason': '测试阶段归档说明已修正',
      });
      expect(c.state.ctdp.history.first['reason'], '测试阶段归档说明已修正');
    },
  );

  testWidgets(
    'Success nodes can be edited directly and update their study record title',
    (tester) async {
      final g = CtdpTestGateway('all-edit-base')
        ..respond('ctdpTestSaveNode', 'all-edit-node-saved');
      final c = await history(tester, g);
      final node = c.state.ctdp.nodes.firstWhere((n) => n['kind'] == 'main');
      await openMenu(tester, node['id'] as String);
      await tester.tap(find.text('编辑节点'));
      await tester.pumpAndSettle();
      expect(find.text('编辑成功节点'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('timeline-edit-detail')),
        '修正任务：完成第一组错题复盘',
      );
      await tester.tap(find.byKey(const ValueKey('timeline-edit-save')));
      await tester.pumpAndSettle();
      expect(g.requests.last.params, {
        'id': node['id'],
        'at': node['at'],
        'goal': '修正任务：完成第一组错题复盘',
      });
      expect(c.state.sessions.first.goalTitle, '修正任务：完成第一组错题复盘');
      expect(c.state.ctdp.history.first['count'], 13);
    },
  );

  testWidgets(
    'Deleting an individual proof updates its archived count and later record indexes',
    (tester) async {
      final g = CtdpTestGateway('all-edit-node-saved')
        ..respond('ctdpTestDeleteNode', 'all-edit-node-deleted');
      final c = await history(tester, g);
      final node = c.state.ctdp.nodes.firstWhere((n) => n['kind'] == 'main');
      final total = c.statistics.total, records = c.state.sessions.length;
      await openMenu(tester, node['id'] as String);
      await tester.tap(find.text('删除节点'));
      await tester.pumpAndSettle();
      expect(g.requests, isEmpty);
      await tester.tap(find.text('删除节点').last);
      await tester.pumpAndSettle();
      expect(g.requests.last.name, 'ctdpTestDeleteNode');
      expect(c.state.ctdp.history.first['count'], 12);
      expect(c.state.sessions.first.protocol, isNull);
      expect(c.state.sessions[1].protocol!['node'], 1);
      expect(c.state.sessions.length, records);
      expect(c.statistics.total, total);
    },
  );
}

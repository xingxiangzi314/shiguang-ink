import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/ctdp_models.dart';
import 'package:shiguang_focus/ctdp_ui.dart';
import 'package:shiguang_focus/models.dart';

import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;

void main() {
  test('Legacy pause and finish rules expose the same set in both dialogs', () {
    for (final legacyAction in [
      'pause',
      'finish',
      'completion',
      'focusInterruption',
    ]) {
      final data = protocolFixture('shared-pause')['ctdp'] as Json;
      ((data['precedents'] as List).first as Json)['action'] = legacyAction;
      final rules = CtdpState.fromJson(data);
      expect(
        rules.rules('main', 'pause').map((r) => r['id']),
        rules.rules('main', 'finish').map((r) => r['id']),
      );
      expect(rules.rules('main', 'finish'), hasLength(1));
      expect(rules.rules('aux', 'reservationCancel'), isEmpty);
    }
  });

  for (final action in ['pause', 'finish']) {
    testWidgets(
      'Shared precedent is selectable for $action without creating another rule',
      (tester) async {
        final g = CtdpTestGateway('shared-$action')
          ..respond(
            'ctdpResolve',
            action == 'pause' ? 'shared-paused-allowed' : 'shared-ended',
          );
        final c = await mountProtocol(tester, g);
        final id = c.state.ctdp.precedents.single['id'];
        await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
        await tester.tap(find.byKey(const ValueKey('ctdp-review')));
        await tester.pumpAndSettle();
        expect(find.text('必要来电'), findsOneWidget);
        await tester.tap(find.text('必要来电'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ctdp-precedent-label')),
          findsNothing,
        );
        expect(find.text('按此判例允许'), findsOneWidget);
        if (action == 'finish') {
          await tester.ensureVisible(find.text('已完成'));
          await tester.tap(find.text('已完成'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(
          find.byKey(const ValueKey('ctdp-save-decision')),
        );
        await tester.tap(find.byKey(const ValueKey('ctdp-save-decision')));
        await tester.pumpAndSettle();
        expect(g.requests.last.params, {
          if (action == 'finish') 'taskCompleted': true,
          'decision': 'allow',
          'precedentId': id,
        });
        expect(c.state.ctdp.precedents, hasLength(1));
        expect(c.state.ctdp.mainCount, 0);
        expect(c.state.ctdp.pending, isNull);
        expect(c.state.active == null, action == 'finish');
        expect(find.byType(ProtocolReviewSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

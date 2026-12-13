import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/ctdp_ui.dart';

import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;

void main() {
  for (final action in ['pause', 'finish']) {
    testWidgets(
      'Withdraw $action with incomplete precedent restores the original timer',
      (tester) async {
        final g = CtdpTestGateway('undo-$action')
          ..respond(
            'ctdpWithdraw',
            action == 'pause' ? 'undo-resumed' : 'undo-finish-resumed',
          );
        final c = await mountProtocol(tester, g);
        final before = c.state;
        await tester.tap(find.byKey(const ValueKey('ctdp-review')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ctdp-precedent-label')),
          '尚未填完',
        );
        await tester.ensureVisible(find.byKey(const ValueKey('ctdp-withdraw')));
        await tester.tap(find.byKey(const ValueKey('ctdp-withdraw')));
        await tester.pumpAndSettle();
        expect(c.state.ctdp.pending, isNull);
        expect(c.state.active!.running, isTrue);
        expect(c.state.active!.goal, before.active!.goal);
        expect(c.state.elapsedMs, before.elapsedMs);
        expect(c.state.ctdp.mainCount, before.ctdp.mainCount);
        expect(c.state.ctdp.precedents.length, before.ctdp.precedents.length);
        expect(c.state.sessions.length, before.sessions.length);
        expect(find.byType(ProtocolReviewSheet), findsNothing);
        expect(g.requests.where((r) => r.name == 'ctdpResolve'), isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('System back from $action judgment withdraws and resumes', (
      tester,
    ) async {
      final g = CtdpTestGateway('undo-$action')
        ..respond(
          'ctdpWithdraw',
          action == 'pause' ? 'undo-resumed' : 'undo-finish-resumed',
        );
      final c = await mountProtocol(tester, g);
      await tester.tap(find.byKey(const ValueKey('ctdp-review')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(c.state.active!.running, isTrue);
      expect(c.state.ctdp.pending, isNull);
      expect(g.requests.last.name, 'ctdpWithdraw');
      expect(find.byType(ProtocolReviewSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Failed withdrawal keeps the judgment visible and permits retry',
    (tester) async {
      final g = CtdpTestGateway('undo-pause');
      final c = await mountProtocol(tester, g);
      await tester.tap(find.byKey(const ValueKey('ctdp-review')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ctdp-withdraw')));
      await tester.pumpAndSettle();
      expect(find.text('未能恢复计时，请重试。当前判定尚未撤回。'), findsOneWidget);
      expect(find.byType(ProtocolReviewSheet), findsOneWidget);
      expect(c.state.active!.running, isFalse);
      expect(c.state.ctdp.pending, isNotNull);
      g.respond('ctdpWithdraw', 'undo-resumed');
      await tester.tap(find.byKey(const ValueKey('ctdp-withdraw')));
      await tester.pumpAndSettle();
      expect(c.state.active!.running, isTrue);
      expect(find.byType(ProtocolReviewSheet), findsNothing);
    },
  );

  for (final fixture in [
    'completion',
    'reservation-missed',
    'recovery-interruption',
  ]) {
    testWidgets(
      '$fixture keeps its original judgment and offers no withdrawal',
      (tester) async {
        final g = CtdpTestGateway(fixture);
        final c = await mountProtocol(tester, g);
        final pending = c.state.ctdp.pending;
        await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
        await tester.tap(find.byKey(const ValueKey('ctdp-review')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ctdp-withdraw')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('ctdp-close-review')));
        await tester.pumpAndSettle();
        expect(c.state.ctdp.pending, same(pending));
        expect(g.requests.where((r) => r.name == 'ctdpWithdraw'), isEmpty);
      },
    );
  }
}

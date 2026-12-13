import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'test_gateway.dart';

void main() {
  for (final size in [const Size(384, 853), const Size(360, 780)]) {
    testWidgets('统计首页单条记录完整显示在导航栏上方 $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 43, bottom: 18);
      tester.view.viewPadding = tester.view.padding;
      addTearDown(tester.view.reset);
      final gateway = TestGateway();
      final start = beijingEpoch(dayStart(beijingNow()));
      await gateway.command('addSession', {
        'taskId': 'math',
        'startAt': start,
        'endAt': start + 120000,
      });
      final controller = FocusController(gateway);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ShiguangApp(
          controller: controller,
          initialPage: 3,
          startPolling: false,
        ),
      );
      await tester.pumpAndSettle();

      final viewport = tester.getRect(
        find.byKey(const PageStorageKey('stats-scroll')),
      );
      final records = tester.getRect(
        find.byKey(const ValueKey('focus-records-card')),
      );
      final dock = tester.getRect(
        find.byKey(const ValueKey('focus-bottom-navigation')),
      );
      expect(records.top, greaterThan(viewport.top));
      expect(records.bottom, lessThanOrEqualTo(viewport.bottom));
      expect(dock.top - records.bottom, greaterThanOrEqualTo(10));
      final row = find.byKey(const ValueKey('focus-record-manual-1'));
      expect(row.hitTestable(), findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('数学')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('上一周期'));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      expect(
        find.byKey(const ValueKey('add-focus-record')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('下一周期'));
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsOneWidget);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/stats_page.dart';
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

      final summary = find.byKey(const ValueKey('statistics-cumulative'));
      final labels = ['专注次数', '专注时长', '日均时长'];
      final values = find.descendant(
        of: summary,
        matching: find.byType(FittedBox),
      );
      expect(values, findsNWidgets(3));
      final anchors = [
        tester.getTopLeft(find.text('累计专注')).dx,
        tester.getCenter(summary).dx,
        tester.getTopRight(find.textContaining('连续 ')).dx,
      ];
      for (final (i, label) in labels.indexed) {
        final value = tester.getRect(values.at(i));
        final caption = tester.getRect(find.text(label));
        expect(value.bottom, lessThan(caption.top));
        for (final rect in [value, caption]) {
          final x = [rect.left, rect.center.dx, rect.right][i];
          expect(x, closeTo(anchors[i], .1));
        }
        expect(value.center.dy, closeTo(tester.getCenter(values.first).dy, .1));
      }

      final grid = find.byType(Heatmap);
      final cells = find.descendant(of: grid, matching: find.byType(Tooltip));
      final months = find.descendant(
        of: grid,
        matching: find.textContaining(RegExp(r'^\d+月$')),
      );
      expect(months, findsNWidgets(12));
      final monthGap =
          tester.getTopLeft(months.first).dy -
          tester.getBottomLeft(cells.last).dy;
      expect(monthGap, closeTo(1.5, 0.1));
      final button = find.byKey(const ValueKey('view-focus-heatmap'));
      expect(find.textContaining('年专注热力图'), findsNothing);
      expect(
        find.descendant(
          of: grid,
          matching: find.textContaining(RegExp(r'^[一三五日少多]$')),
        ),
        findsNothing,
      );
      expect(
        tester.getCenter(button).dy,
        closeTo(tester.getCenter(find.byTooltip('选择统计日期')).dy, .1),
      );
      expect(find.text('100%'), findsOneWidget);
      final ring = find.byKey(const ValueKey('distribution-donut'));
      final bounds = tester.getRect(ring);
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
      expect(find.text('暂无专注记录'), findsOneWidget);
      expect(tester.getRect(ring), bounds);
      expect(
        find.byKey(const ValueKey('add-focus-record')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('下一周期'));
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsOneWidget);
    });
  }

  testWidgets('日历图标显示北京时间的今天，翻看历史不改变图标，点击打开日期选择', (tester) async {
    tester.view.physicalSize = const Size(384, 853);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = FocusController(TestGateway());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ShiguangApp(controller: controller, initialPage: 3, startPolling: false),
    );
    await tester.pumpAndSettle();
    final button = find.byTooltip('选择统计日期');
    final icon = find.descendant(
      of: button,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is CalendarDayPainter,
      ),
    );
    CalendarDayPainter painter() =>
        tester.widget<CustomPaint>(icon).painter! as CalendarDayPainter;
    expect(painter().day, beijingNow().day);
    expect(tester.getSize(icon), const Size.square(22));
    final initial = painter();
    await tester.tap(find.byTooltip('上一周期'));
    await tester.pumpAndSettle();
    expect(painter().day, beijingNow().day);
    await controller.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    expect(painter().color, isNot(initial.color));
    expect(painter().shouldRepaint(initial), isTrue);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byTooltip('输入日期'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('环形图明细显示三项，切换周期后回到首项', (tester) async {
    tester.view.physicalSize = const Size(384, 853);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gateway = TestGateway();
    final start = beijingEpoch(dayStart(beijingNow()));
    const minutes = [50, 30, 15, 5];
    var cursor = start;
    for (final (i, duration) in minutes.indexed) {
      final end = cursor + duration * 60000;
      (gateway.data['sessions'] as List).add({
        'id': 's$i',
        'taskId': 'task$i',
        'title': '科目$i',
        'color': '#087dff',
        'mode': 'up',
        'startAt': cursor,
        'endAt': end,
        'durationMs': end - cursor,
        'segments': [
          {'start': cursor, 'end': end},
        ],
      });
      cursor = end;
    }
    final controller = FocusController(gateway);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ShiguangApp(controller: controller, initialPage: 3, startPolling: false),
    );
    await tester.pumpAndSettle();
    final chart = find.byType(DistributionChart);
    final legend = find.descendant(of: chart, matching: find.byType(ListView));
    final box = tester.getRect(legend);
    for (var i = 0; i < 3; i++) {
      final row = find.byKey(ValueKey('distribution-task-task$i'));
      expect(
        find.descendant(of: row, matching: find.text('${minutes[i]}%')),
        findsOneWidget,
      );
      expect(tester.getRect(row).bottom, lessThanOrEqualTo(box.bottom + .01));
    }
    expect(find.text('5%').hitTestable(), findsNothing);
    await tester.drag(legend, const Offset(0, -65));
    await tester.pumpAndSettle();
    expect(find.text('5%').hitTestable(), findsOneWidget);
    final picker = find.byKey(const ValueKey('statistics-periods'));
    await tester.tap(find.descendant(of: picker, matching: find.text('周')));
    await tester.pumpAndSettle();
    expect(find.text('50%').hitTestable(), findsOneWidget);
    expect(tester.getRect(legend), box);
  });
}

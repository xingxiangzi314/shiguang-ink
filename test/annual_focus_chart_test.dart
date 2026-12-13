import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/annual_focus_chart.dart';
import 'package:shiguang_focus/heatmap_dialog.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/stats_page.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';
import 'app_test.dart' show launch;
import 'test_gateway.dart';

Future<void> openRecordDialog(WidgetTester tester) async {
  await tester.tap(find.byTooltip('统计数据').last);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('view-focus-heatmap')));
  await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Annual monthly totals split paused segments at Beijing month and year boundaries',
    () {
      int at(int year, int month, int day, int hour, int minute) =>
          beijingEpoch(beijingCalendar(year, month, day, hour, minute));
      final segments = [
        TimeSegment(at(2025, 12, 31, 23, 30), at(2026, 1, 1, 0, 30)),
        TimeSegment(at(2026, 1, 31, 23, 50), at(2026, 2, 1, 0, 10)),
      ];
      final s = FocusStatistics([
        FocusSession(
          id: 'split',
          taskId: 'deleted',
          title: '旧任务',
          color: '#087dff',
          mode: 'up',
          startAt: segments.first.start,
          endAt: segments.last.end,
          durationMs: 80 * 60000,
          segments: segments,
        ),
      ]);
      final points = s.trend(
        FocusPeriod.year,
        PeriodRange.of(FocusPeriod.year, beijingCalendar(2026)),
      );
      expect(points.length, 12);
      expect(points[0].duration, 40 * 60000);
      expect(points[1].duration, 10 * 60000);
      expect(points.skip(2).every((p) => p.duration == 0), isTrue);
      expect(
        points.fold<int>(0, (sum, point) => sum + point.duration),
        s.inRange(PeriodRange.of(FocusPeriod.year, beijingCalendar(2026))),
      );
    },
  );

  testWidgets(
    'a3 statistics card has no mode switch; opening and closing the dialog retains its geometry',
    (tester) async {
      final gateway = TestGateway();
      await launch(tester, gateway);
      await tester.tap(find.byTooltip('统计数据').last);
      await tester.pumpAndSettle();
      expect(find.byType(Heatmap), findsOneWidget);
      expect(find.byType(AnnualFocusChart), findsNothing);
      expect(find.text('趋势图'), findsNothing);
      final reference = tester.getRect(
        find.byKey(const ValueKey('statistics-heatmap')),
      );
      await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
      await tester.pumpAndSettle();
      expect(find.text('专注热力图'), findsNothing);
      expect(
        find.byKey(const ValueKey('focus-records-view-mode')),
        findsOneWidget,
      );
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      expect(find.byType(AnnualFocusChart), findsOneWidget);
      await tester.tap(find.byTooltip('关闭热力图'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('statistics-heatmap'))),
        reference,
      );
      expect(find.text('趋势图'), findsNothing);
      expect(gateway.calls.every((call) => call == 'snapshot'), isTrue);
    },
  );

  for (final size in [const Size(360, 800), const Size(412, 915)]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Four, five and six week months and both modes retain the fixed frame: $size dark=$dark',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: focusTheme(dark ? Brightness.dark : Brightness.light),
              home: Scaffold(
                body: FocusHeatmapDialog(
                  selected: beijingCalendar(2027, 2, 10),
                  now: beijingCalendar(2028, 11, 7),
                  days: const {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final frame = find.byKey(
            const ValueKey('focus-records-dialog-frame'),
          );
          final reference = tester.getRect(frame);
          expect(reference.height, 448);
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byTooltip('下个月'));
            await tester.pumpAndSettle();
            expect(tester.getRect(frame), reference);
          }
          expect(find.text('2027年5月'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('month-heatmap-2027-05-31')),
            findsOneWidget,
          );
          for (final label in ['趋势图', '热力图', '趋势图']) {
            await tester.tap(find.text(label));
            await tester.pump();
            for (var i = 0; i < 4; i++) {
              await tester.pump(const Duration(milliseconds: 55));
              expect(tester.getRect(frame), reference);
            }
            await tester.pumpAndSettle();
          }
          await tester.tap(find.byTooltip('上一年'));
          await tester.pumpAndSettle();
          expect(tester.getRect(frame), reference);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'Dialog year navigation blocks future years and leaves the main card year alone',
    (tester) async {
      await launch(tester, TestGateway());
      await openRecordDialog(tester);
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      final now = beijingNow();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == '下一年',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('上一年'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnnualFocusChart>(find.byType(AnnualFocusChart)).year,
        now.year - 1,
      );
      await tester.tap(find.text('热力图'));
      await tester.pumpAndSettle();
      expect(find.text('${now.year - 1}年${now.month}月'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭热力图'));
      await tester.pumpAndSettle();
      expect(tester.widget<Heatmap>(find.byType(Heatmap)).year, now.year);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dialog trend totals match Beijing day totals and selected month duration',
    (tester) async {
      final gateway = TestGateway(), now = beijingNow();
      final start = beijingEpoch(beijingCalendar(now.year, 1, 5, 8));
      (gateway.data['sessions'] as List).add({
        'id': 'january',
        'taskId': 'math',
        'title': '数学',
        'color': '#087dff',
        'mode': 'up',
        'startAt': start,
        'endAt': start + 83 * 60000,
        'durationMs': 83 * 60000,
        'segments': [
          {'start': start, 'end': start + 83 * 60000},
        ],
      });
      await launch(tester, gateway);
      await openRecordDialog(tester);
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: find.byKey(const ValueKey('annual-trend-scroll')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('annual-trend-month-1')),
        -180,
        scrollable: scrollable,
      );
      await tester.tap(find.byKey(const ValueKey('annual-trend-month-1')));
      await tester.pumpAndSettle();
      expect(find.text('${now.year}年1月 · 1小时23分钟'), findsOneWidget);
      expect(
        tester
            .widget<AnnualFocusChart>(find.byType(AnnualFocusChart))
            .points
            .fold<int>(0, (sum, point) => sum + point.duration),
        83 * 60000,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets('Empty dialog trend fits 320 by 640, dark=$dark', (
      tester,
    ) async {
      final gateway = TestGateway();
      (gateway.data['settings'] as Map)['theme'] = dark ? 'dark' : 'light';
      await launch(tester, gateway, size: const Size(320, 640));
      await openRecordDialog(tester);
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      expect(find.text('本年度暂无专注记录'), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('focus-records-dialog-frame')))
            .height,
        448,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Short screen clamps the fixed frame and scrolls the calendar internally',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: focusTheme(Brightness.light),
          home: Scaffold(
            body: FocusHeatmapDialog(
              selected: beijingCalendar(2026, 3, 31),
              now: beijingCalendar(2026, 11, 7),
              days: const {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final frame = find.byKey(const ValueKey('focus-records-dialog-frame'));
      final reference = tester.getRect(frame);
      expect(reference.height, 432);
      await tester.ensureVisible(
        find.byKey(const ValueKey('month-heatmap-2026-03-31')),
      );
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      expect(tester.getRect(frame), reference);
      expect(tester.takeException(), isNull);
    },
  );
}

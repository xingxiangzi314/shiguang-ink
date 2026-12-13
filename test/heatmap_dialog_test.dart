import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/heatmap_dialog.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';

void main() {
  test('Compact cell labels retain zero and short focus durations', () {
    expect(heatmapCellDuration(0), '0m');
    expect(heatmapCellDuration(20000), '20s');
    expect(heatmapCellDuration(45 * 60000), '45m');
    expect(heatmapCellDuration(90 * 60000), '1.5h');
  });

  testWidgets('热力块每档文字在浅色和深色主题均清晰可读', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: focusTheme(brightness),
          home: Scaffold(
            body: FocusHeatmapDialog(
              selected: beijingCalendar(2026, 11, 6),
              now: beijingCalendar(2026, 11, 18),
              days: {
                for (final (index, value) in heatmapSamples.indexed)
                  '2026-11-0${index + 1}': value,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final (index, value) in heatmapSamples.indexed) {
        final cell = find.byKey(
          ValueKey('month-heatmap-2026-11-0${index + 1}'),
        );
        final label = find.descendant(
          of: cell,
          matching: find.text(
            value == 0 ? '${index + 1}' : heatmapCellDuration(value),
          ),
        );
        final bg = (tester.widget<Container>(cell).decoration as BoxDecoration)
            .color!
            .computeLuminance();
        if (index == heatmapSamples.length - 1) {
          final decoration =
              tester.widget<Container>(cell).decoration as BoxDecoration;
          final border = decoration.border as Border;
          expect(border.top.color, isNot(decoration.color));
        }
        final fg = tester.widget<Text>(label).style!.color!.computeLuminance();
        expect(
          fg > bg ? (fg + .05) / (bg + .05) : (bg + .05) / (fg + .05),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness, heatmap level $index',
        );
      }
    }
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Month navigation, selection and theme: $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      DateTime? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: focusTheme(brightness),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<DateTime>(
                    context: context,
                    builder: (_) => FocusHeatmapDialog(
                      selected: beijingCalendar(2026, 10, 26),
                      now: beijingCalendar(2026, 11, 2),
                      days: const {'2026-10-26': 5400000, '2026-11-01': 60000},
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('2026年10月'), findsOneWidget);
      expect(find.text('累计 1小时30分钟'), findsOneWidget);
      expect(find.text('专注 1 天'), findsOneWidget);
      expect(find.text('1.5h'), findsOneWidget);
      final context = tester.element(find.byType(FocusHeatmapDialog));
      final p = AppColors.of(context);
      expect(p.dark, brightness == Brightness.dark);
      final cell = tester.widget<Container>(
        find.byKey(const ValueKey('month-heatmap-2026-10-26')),
      );
      expect(
        (cell.decoration as BoxDecoration).color,
        focusHeatmapColor(5400000, p),
      );
      await tester.tap(find.byTooltip('下个月'));
      await tester.pumpAndSettle();
      expect(find.text('2026年11月'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) => widget is IconButton && widget.tooltip == '下个月',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('month-heatmap-2026-11-01')));
      await tester.pumpAndSettle();
      expect(find.text('查看当天'), findsNothing);
      expect(find.text('11月1日 · 1 分钟'), findsOneWidget);
      expect(find.text('0m'), findsNothing);
      final selectedCell = tester.widget<Container>(
        find.byKey(const ValueKey('month-heatmap-2026-11-01')),
      );
      final selectedBorder =
          (selectedCell.decoration as BoxDecoration).border as Border;
      expect(selectedBorder.top.color, p.blue);
      expect(selectedBorder.top.width, 1.7);
      final future = find.byKey(const ValueKey('month-heatmap-2026-11-03'));
      final tap = tester.widget<GestureDetector>(
        find.ancestor(of: future, matching: find.byType(GestureDetector)).first,
      );
      expect(tap.onTap, isNull);
      await tester.tap(find.byTooltip('关闭热力图'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.byType(FocusHeatmapDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('小屏六周月历完整可见，模式切换和日期居中', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: focusTheme(Brightness.light),
        home: Scaffold(
          body: FocusHeatmapDialog(
            selected: beijingCalendar(2026, 3, 31),
            now: beijingCalendar(2026, 11, 2),
            days: const {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('month-heatmap-2026-03-31')),
      findsOneWidget,
    );
    final frame = tester.getRect(
      find.byKey(const ValueKey('focus-records-dialog-frame')),
    );
    for (final key in [
      'heatmap-month',
      'focus-records-view-mode',
      'month-focus-summary',
    ]) {
      expect(
        tester.getCenter(find.byKey(ValueKey(key))).dx,
        closeTo(frame.center.dx, .1),
      );
    }
    final grid = tester.getRect(
      find.byKey(const ValueKey('month-calendar-scroll')),
    );
    final lastDay = tester.getRect(
      find.byKey(const ValueKey('month-heatmap-2026-03-31')),
    );
    expect(lastDay.bottom, lessThanOrEqualTo(grid.bottom + .1));
    expect(find.text('3月31日 · 暂无专注'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/calendar_picker.dart';
import 'package:shiguang_focus/ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('月历选中日期对比清晰，周一开头且闰日可选 $brightness', (tester) async {
      DateTime? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: focusTheme(brightness),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('打开月历'),
                onPressed: () async {
                  result = await showFocusCalendar(
                    context,
                    firstDate: DateTime.utc(2024, 2, 28),
                    lastDate: DateTime.utc(2024, 3, 11),
                    initialDate: DateTime.utc(2024, 3, 10),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开月历'));
      await tester.pumpAndSettle();
      Finder day(int month, int day) => find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == '2024年$month月$day日',
      );
      void checkSelection(int month, int date) {
        final cell = day(month, date);
        expect(tester.widget<Semantics>(cell).properties.selected, isTrue);
        final text = tester.widget<Text>(
          find.descendant(of: cell, matching: find.text('$date')),
        );
        final tile = tester.widget<Material>(
          find.descendant(of: cell, matching: find.byType(Material)),
        );
        final fg = text.style!.color!.computeLuminance();
        final bg = tile.color!.computeLuminance();
        final contrast = fg > bg
            ? (fg + .05) / (bg + .05)
            : (bg + .05) / (fg + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
      }

      checkSelection(3, 10);
      expect(
        tester.getCenter(day(3, 4)).dx,
        tester.getCenter(find.text('一')).dx,
      );
      expect(tester.widget<Semantics>(day(3, 12)).properties.enabled, isFalse);
      final nextMonth = find.byWidgetPredicate(
        (widget) => widget is HeaderAction && widget.label == '下个月',
      );
      expect(tester.widget<HeaderAction>(nextMonth).onTap, isNull);
      await tester.tap(find.byTooltip('上个月'));
      await tester.pumpAndSettle();
      expect(find.text('2月'), findsOneWidget);
      await tester.tap(day(2, 29));
      await tester.pump();
      checkSelection(2, 29);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(result, DateTime.utc(2024, 2, 29));
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/calendar_picker.dart';
import 'package:shiguang_focus/ui.dart';

void main() {
  testWidgets('月历周一开头，可翻到闰月，日期范围外不可选择', (tester) async {
    DateTime? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: focusTheme(Brightness.light),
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
          widget is Semantics && widget.properties.label == '2024年$month月$day日',
    );
    expect(tester.getCenter(day(3, 4)).dx, tester.getCenter(find.text('一')).dx);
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
    expect(tester.widget<Semantics>(day(2, 29)).properties.selected, isTrue);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(result, DateTime.utc(2024, 2, 29));
  });
}

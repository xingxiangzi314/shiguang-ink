import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/ui.dart';
import 'package:shiguang_focus/wheel_time_picker.dart';

Future<ValueNotifier<TimeOfDay?>> launchPicker(
  WidgetTester tester, {
  TimeOfDay initial = const TimeOfDay(hour: 12, minute: 51),
  Size size = const Size(412, 915),
  bool dark = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final result = ValueNotifier<TimeOfDay?>(null);
  addTearDown(result.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: focusTheme(dark ? Brightness.dark : Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            child: const Text('Open'),
            onPressed: () async {
              result.value = await showFocusTimePicker(
                context,
                initialTime: initial,
                title: '调整结束时刻',
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return result;
}

FixedExtentScrollController wheelController(WidgetTester tester, String key) =>
    tester.widget<ListWheelScrollView>(find.byKey(ValueKey(key))).controller
        as FixedExtentScrollController;

void main() {
  for (final value in [
    const TimeOfDay(hour: 0, minute: 0),
    const TimeOfDay(hour: 23, minute: 59),
  ]) {
    testWidgets(
      '24 hour boundary ${value.hour}:${value.minute} confirms exactly',
      (tester) async {
        final result = await launchPicker(tester, initial: value);
        expect(find.text('24 小时制'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('confirm-wheel-time')));
        await tester.pumpAndSettle();
        expect(result.value, value);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Dragging one wheel changes only that part and confirmation reads the selected row',
    (tester) async {
      final result = await launchPicker(tester);
      final hours = wheelController(tester, 'time-wheel-hour');
      final minutes = wheelController(tester, 'time-wheel-minute');
      await tester.timedDrag(
        find.byKey(const ValueKey('time-wheel-hour')),
        const Offset(0, -94),
        const Duration(milliseconds: 800),
      );
      await tester.pumpAndSettle();
      expect(hours.selectedItem % 24, isNot(12));
      expect(minutes.selectedItem % 60, 51);
      final expected = TimeOfDay(
        hour: hours.selectedItem % 24,
        minute: minutes.selectedItem % 60,
      );
      await tester.tap(find.byKey(const ValueKey('confirm-wheel-time')));
      await tester.pumpAndSettle();
      expect(result.value, expected);
    },
  );

  testWidgets('Cancelling discards a changed wheel value', (tester) async {
    final result = await launchPicker(tester);
    wheelController(tester, 'time-wheel-minute').jumpToItem(135);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cancel-wheel-time')));
    await tester.pumpAndSettle();
    expect(result.value, isNull);
    expect(find.byType(WheelTimePickerDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 568), const Size(568, 320)]) {
    testWidgets(
      'Dark picker fits $size with larger text and can reach confirm',
      (tester) async {
        final result = await launchPicker(
          tester,
          size: size,
          dark: true,
          textScale: 1.5,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('confirm-wheel-time')),
        );
        await tester.tap(find.byKey(const ValueKey('confirm-wheel-time')));
        await tester.pumpAndSettle();
        expect(result.value, const TimeOfDay(hour: 12, minute: 51));
        expect(tester.takeException(), isNull);
      },
    );
  }
}

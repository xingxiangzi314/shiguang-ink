import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/calendar_picker.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';

import 'test_gateway.dart';

void main() {
  testWidgets('备份二次确认只在用户点击恢复后同意', (tester) async {
    final gateway = TestGateway();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AndroidGateway.channel, (call) async {
      if (call.method == 'command') return gateway.command('snapshot', {});
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(AndroidGateway.channel, null),
    );
    await tester.pumpWidget(
      const ShiguangApp(initialPage: 4, startPolling: false),
    );
    await tester.pumpAndSettle();
    const codec = StandardMethodCodec();
    for (final shouldRestore in [false, true]) {
      final response = Completer<ByteData?>();
      unawaited(
        messenger.handlePlatformMessage(
          AndroidGateway.channel.name,
          codec.encodeMethodCall(const MethodCall('confirmRestore', [2, 3])),
          response.complete,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('确认恢复备份？'), findsOneWidget);
      final cancel = find.widgetWithText(FilledButton, '取消');
      final confirm = find.widgetWithText(FilledButton, '恢复');
      final left = tester.getRect(cancel);
      final right = tester.getRect(confirm);
      expect(left.size, right.size);
      expect(
        (left.center.dx + right.center.dx) / 2,
        closeTo(tester.getCenter(find.byType(AlertDialog)).dx, .01),
      );
      expect(response.isCompleted, isFalse);
      await tester.tap(shouldRestore ? confirm : cancel);
      await tester.pumpAndSettle();
      expect(codec.decodeEnvelope((await response.future)!), shouldRestore);
    }
  });

  testWidgets('输入日期需通过范围校验后才能应用', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showFocusCalendar(
                  context,
                  initialDate: DateTime(2026, 12, 13),
                  firstDate: DateTime(2026, 12),
                  lastDate: DateTime(2026, 12, 31),
                );
              },
              child: const Text('打开日历'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开日历'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026年'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final input = find.descendant(of: dialog, matching: find.byType(TextField));
    final done = find.descendant(of: dialog, matching: find.text('确定'));
    await tester.enterText(input, '01/01/2027');
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    await tester.enterText(input, '12/10/2026');
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    await tester.ensureVisible(find.text('确定'));
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(picked?.year, 2026);
    expect(picked?.month, 12);
    expect(picked?.day, 10);
  });
}

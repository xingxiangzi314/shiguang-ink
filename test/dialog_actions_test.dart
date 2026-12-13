import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/calendar_picker.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';

import 'test_gateway.dart';

Color labelColor(WidgetTester tester, String label) {
  final text = find.text(label);
  return tester.widget<Text>(text).style?.color ??
      DefaultTextStyle.of(tester.element(text)).style.color!;
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('删除记录入口与确认使用风险色，编辑和取消保留原色 dark=$dark', (tester) async {
      tester.view.physicalSize = const Size(384, 853);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final gateway = TestGateway();
      gateway.data['settings']['theme'] = dark ? 'dark' : 'light';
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
      final row = find.byKey(const ValueKey('focus-record-manual-1'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      final colors = AppColors(dark);
      expect(labelColor(tester, '删除记录'), colors.dangerInk);
      expect(labelColor(tester, '编辑记录'), colors.ink);
      for (final (fg, bg) in [
        (colors.dangerInk, colors.well),
        (colors.dangerInk, colors.card),
        (colors.dangerOnInk, colors.ink),
      ]) {
        expect(fg.r, greaterThan(fg.g));
        expect(fg.r, greaterThan(fg.b));
        final a = fg.computeLuminance() + .05, b = bg.computeLuminance() + .05;
        expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
      }
      await tester.tap(find.text('删除记录'));
      await tester.pumpAndSettle();
      expect(labelColor(tester, '删除记录'), colors.dangerInk);
      expect(labelColor(tester, '取消'), colors.ink);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(controller.state.sessions, hasLength(1));
    });
  }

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
      expect(
        labelColor(tester, '恢复'),
        AppColors.of(tester.element(confirm)).dangerInk,
      );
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

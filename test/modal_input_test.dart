import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';

import 'ctdp_gateway.dart';
import 'test_gateway.dart';

const frame = Duration(milliseconds: 16);

Future<void> launch(WidgetTester tester, TestGateway gateway, int page) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(384, 853);
  addTearDown(tester.view.reset);
  final c = FocusController(gateway);
  addTearDown(c.dispose);
  await tester.pumpWidget(
    ShiguangApp(controller: c, initialPage: page, startPolling: false),
  );
  await tester.pumpAndSettle();
}

Future<void> openReservation(WidgetTester tester) async {
  await launch(tester, CtdpTestGateway('idle'), 4);
  await tester.tap(find.text('CTDP 链式专注'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('预约启动窗口'));
  await tester.pump();
  await tester.pump(frame);
}

void main() {
  testWidgets('预约窗口展开后才聚焦，键盘每帧只调整一次位置，背景尺寸不变', (tester) async {
    await openReservation(tester);
    final input = find.byKey(const ValueKey('ctdp-minutes-input'));
    final node = tester.widget<TextField>(input).focusNode!;
    expect(node.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpAndSettle();
    expect(node.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    final page = find.byKey(const ValueKey('ctdp-page-0'));
    final body = tester.getRect(page);
    final y = tester.getCenter(input).dy;
    for (final height in [24.0, 80.0, 173.0, 244.0, 310.0, 246.0, 140.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pump(frame);
      expect(tester.getCenter(input).dy, closeTo(y - height / 2, 0.5));
      expect(tester.getRect(page), body);
      expect(
        tester
            .getBottomLeft(find.byKey(const ValueKey('ctdp-save-minutes')))
            .dy,
        lessThanOrEqualTo(853 - height),
      );
    }
    await tester.pumpAndSettle();
    expect(tester.getCenter(input).dy, closeTo(y, 0.5));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(input, findsNothing);
  });

  testWidgets('预约弹窗入场时返回不会再唤起键盘', (tester) async {
    await openReservation(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('任务抽屉随键盘抬升，保留待办页和导航栏位置', (tester) async {
    await launch(tester, TestGateway(), 1);
    final dock = find.byKey(const ValueKey('focus-bottom-navigation'));
    final dockRect = tester.getRect(dock);
    await tester.tap(find.byTooltip('添加学习任务'));
    await tester.pumpAndSettle();
    final title = find.text('新建学习任务');
    final field = find.byType(TextFormField).first;
    await tester.enterText(field, '数学');
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(title).dy;
    final original = tester.widget(field);
    for (final height in [16.0, 48.0, 95.0, 172.0, 230.0, 120.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pump(frame);
      expect(tester.getRect(dock), dockRect);
      expect(tester.getTopLeft(title).dy, closeTo(top - height, 0.5));
      expect(tester.widget(field), same(original));
    }
    expect(tester.widget<TextFormField>(field).controller!.text, '数学');
    await tester.pumpAndSettle();
  });
}

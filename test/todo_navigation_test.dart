import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/tasks.dart';
import 'app_test.dart' show launch;
import 'test_gateway.dart';
import 'ctdp_gateway.dart';
import 'package:shiguang_focus/ctdp_ui.dart';

void main() {
  testWidgets('开启协议后优先显示 CTDP 卡片', (tester) async {
    await launch(tester, CtdpTestGateway('idle'));
    expect(
      tester.getBottomLeft(find.byType(CtdpCard)).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('today-focus'))).dy),
    );
  });
  testWidgets('按住底栏时钟时图标放大，松手后还原', (tester) async {
    final c = await launch(tester, TestGateway());
    final icon = find.byKey(const ValueKey('dock-icon-专注'));
    final gesture = await tester.startGesture(tester.getCenter(icon));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.getRect(icon).width, greaterThan(40));
    expect(c.state.active, isNull);
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(c.state.active?.running, isTrue);
    expect(tester.getRect(icon).width, 32);
  });
  testWidgets('待办独立显示今日目标进度，计时中也不重复显示时钟', (tester) async {
    await launch(tester, TestGateway());
    expect(find.text('今日专注'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.byType(ClockDigits), findsNothing);
    await tester.tap(find.byTooltip('开始数学'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('暂停数学'), findsOneWidget);
    expect(find.byType(ClockDigits), findsNothing);
    expect(find.text('今日专注'), findsOneWidget);
  });
  testWidgets('右滑完成、展开恢复，左滑删除需确认', (tester) async {
    final g = TestGateway();
    await launch(tester, g);
    final math = find.byKey(const ValueKey('swipe-math'));
    await tester.drag(math, const Offset(260, 0));
    await tester.pumpAndSettle();
    expect(math, findsNothing);
    await tester.tap(find.text('已完成 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('恢复数学'));
    await tester.pumpAndSettle();
    for (final button in ['取消', '删除任务']) {
      await tester.drag(math, const Offset(-260, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(math, button == '取消' ? findsOneWidget : findsNothing);
    }
    expect(g.calls.where((v) => v == 'deleteTask'), hasLength(1));
  });
  testWidgets('长按抓手排序', (tester) async {
    final c = await launch(tester, TestGateway());
    final handle = find.byType(ReorderableDelayedDragStartListener).first;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(c.state.tasks.first.id, 'read');
  });
  testWidgets('再次点击待办回到顶部', (tester) async {
    final g = TestGateway();
    final tasks = g.data['tasks'] as List;
    for (var i = 0; i < 20; i++) {
      tasks.add({...tasks.first as Map, 'id': 'item$i', 'title': '任务$i'});
    }
    await launch(tester, g);
    await tester.drag(
      find.byKey(const PageStorageKey('todo-scroll')),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('today-focus')).hitTestable(),
      findsNothing,
    );
    await tester.tap(find.byTooltip('待办'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('today-focus')).hitTestable(),
      findsOneWidget,
    );
  });
  testWidgets('长按专注启停并保留进度环', (tester) async {
    final c = await launch(tester, TestGateway());
    for (final running in [true, false, true]) {
      await tester.longPress(find.byTooltip('专注'));
      await tester.pumpAndSettle();
      expect(c.state.active?.running, running);
      expect(find.byKey(const ValueKey('dock-focus-progress')), findsOneWidget);
    }
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/tasks.dart';
import 'app_test.dart' show launch;
import 'test_gateway.dart';
import 'ctdp_gateway.dart';
import 'package:shiguang_focus/ctdp_ui.dart';

void main() {
  testWidgets('窄屏待办逐秒显示本轮计时，暂停后保留时间', (tester) async {
    final g = TestGateway();
    final c = await launch(tester, g, size: const Size(320, 740));
    expect(find.textContaining('累计 0秒'), findsNothing);
    await c.command('start', {'id': 'math'});
    await tester.pumpAndSettle();
    expect(find.text('剩余 25:00'), findsOneWidget);
    g.data['elapsedMs'] = 1250;
    await c.poll();
    await tester.pump();
    expect(find.text('剩余 24:59'), findsOneWidget);
    await c.command('pause');
    await tester.pumpAndSettle();
    expect(find.text('已暂停 24:59'), findsOneWidget);
    await c.command('resume');
    await tester.pumpAndSettle();
    expect(find.text('剩余 24:59'), findsOneWidget);
    await c.command('finish');
    await c.command('start', {'id': 'read'});
    await tester.pumpAndSettle();
    g.data['elapsedMs'] = 3601000;
    await c.poll();
    await tester.pump();
    expect(find.text('已用 01:00:01'), findsOneWidget);
  });
  testWidgets('链式专注任务同时显示本轮和历史累计，禁用滑动', (tester) async {
    final g = CtdpTestGateway('active');
    g.data['elapsedMs'] = 1452000;
    await launch(tester, g);
    final task = find.byKey(const ValueKey('swipe-learn'));
    expect(tester.widget<Dismissible>(task).direction, DismissDirection.none);
    expect(
      find.descendant(of: task, matching: find.text('剩余 20:48  ·  累计 9小时')),
      findsOneWidget,
    );
  });
  testWidgets('左右轻滑时底色贴合整段圆弧，图标固定，松手回弹', (tester) async {
    final g = TestGateway();
    await launch(tester, g);
    final task = find.byKey(const ValueKey('swipe-math'));
    final card = find.byKey(const ValueKey('swipe-card-math'));
    final action = find.byKey(const ValueKey('swipe-action-math'));
    final original = tester.getRect(card);
    for (final sign in [1.0, -1.0]) {
      final drag = await tester.startGesture(tester.getCenter(task));
      await drag.moveBy(Offset(sign * 24, 0));
      await tester.pump();
      final icon = sign > 0
          ? Icons.check_rounded
          : Icons.delete_outline_rounded;
      var offset = 0.0;
      for (final distance in [40.0, 68.0]) {
        await drag.moveBy(Offset(sign * (distance - offset), 0));
        offset = distance;
        await tester.pump();
        final panel = tester.getRect(action);
        final row = tester.getRect(card);
        expect(
          sign > 0 ? panel.left : panel.right,
          sign > 0 ? original.left : original.right,
        );
        expect(
          sign > 0 ? panel.right - row.left : row.right - panel.left,
          greaterThanOrEqualTo(22),
        );
        expect(panel.width, lessThan(original.width - 21));
        expect(
          sign > 0 ? row.right : row.left,
          closeTo(sign > 0 ? original.right : original.left, .01),
        );
        expect(original.width - row.width, closeTo(distance, .01));
        final style =
            tester.widget<DecoratedBox>(card).decoration as BoxDecoration;
        final corners = style.borderRadius!.resolve(TextDirection.ltr);
        expect(
          sign > 0 ? corners.topLeft : corners.topRight,
          Radius.elliptical(22, row.height / 2),
        );
        expect(
          sign > 0 ? corners.bottomLeft : corners.bottomRight,
          Radius.elliptical(22, row.height / 2),
        );
        final glyph = find.descendant(of: action, matching: find.byIcon(icon));
        expect(
          tester.getCenter(glyph).dx,
          closeTo(sign > 0 ? original.left + 34 : original.right - 34, .01),
        );
      }
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(card), original);
      expect(action, findsNothing);
    }
    expect(g.calls, isNot(contains('doneTask')));
    expect(g.calls, isNot(contains('deleteTask')));
  });
  testWidgets('窄屏滑动中途反向切换操作，长滑不会挤压任务按钮', (tester) async {
    await launch(tester, TestGateway(), size: const Size(320, 740));
    final task = find.byKey(const ValueKey('swipe-math'));
    final card = find.byKey(const ValueKey('swipe-card-math'));
    final action = find.byKey(const ValueKey('swipe-action-math'));
    final drag = await tester.startGesture(tester.getCenter(task));
    await drag.moveBy(const Offset(24, 0));
    await drag.moveBy(const Offset(68, 0));
    await tester.pump();
    final width = tester.getSize(card).width;
    expect(
      find.descendant(of: action, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    await drag.moveBy(const Offset(-240, 0));
    await tester.pump();
    expect(tester.getSize(card).width, width);
    expect(
      find.descendant(
        of: action,
        matching: find.byIcon(Icons.delete_outline_rounded),
      ),
      findsOneWidget,
    );
    await drag.moveBy(const Offset(172, 0));
    await drag.up();
    await tester.pumpAndSettle();
    expect(action, findsNothing);
  });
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

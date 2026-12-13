import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/tasks.dart';
import 'focus_goal_test.dart' show launchGoals;
import 'test_gateway.dart';

void main() {
  for (final exploring in [false, true]) {
    testWidgets('横屏计时与系统栏同步，触摸探索 $exploring', (tester) async {
      tester.view.physicalSize = const Size(853, 384);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 43);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final g = TestGateway();
      final calls = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AndroidGateway.channel, (call) async {
        switch (call.method) {
          case 'touchExploration':
            return exploring;
          case 'immersive':
            calls.add(call.arguments as bool);
            return true;
          case 'poll':
            return g.poll();
          case 'command':
            return g.command(call.arguments['name'], {});
          default:
            return null;
        }
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(AndroidGateway.channel, null),
      );
      await tester.pumpWidget(const ShiguangApp(initialPage: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('开始专注'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('暂停专注').hitTestable(), findsOneWidget);
      expect(find.text('结束并保存').hitTestable(), findsOneWidget);
      expect(find.byTooltip('进入沉浸模式'), findsNothing);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      if (exploring) {
        expect(calls, isEmpty);
        await tester.tapAt(
          tester.getTopLeft(find.byType(FocusScreen)) + const Offset(8, 180),
        );
      }
      await tester.pumpAndSettle();
      expect(calls, [true]);
      expect(find.byTooltip('待办').hitTestable(), findsNothing);
      await tester.tap(find.byKey(const ValueKey('desk-clock')));
      await tester.pumpAndSettle();
      expect(calls, [true, false]);
      await tester.tap(find.byTooltip('暂停专注'));
      await tester.pumpAndSettle();
      expect(g.data['active']['running'], isFalse);
      expect(find.byTooltip('退出沉浸模式'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('旧备份和未知样式回退到雨云', () {
    expect(
      FocusSettings.fromJson({'goal': 120, 'theme': 'light'}).dial,
      DialStyle.rain,
    );
    expect(
      FocusSettings.fromJson({
        'goal': 120,
        'theme': 'light',
        'dial': 'other',
      }).oled,
      isFalse,
    );
  });
  testWidgets('滚动停稳后应用表盘，点击渐隐项不会切换', (tester) async {
    final gateway = TestGateway();
    final c = await launchGoals(tester, gateway, page: 2);
    await tester.tap(find.byTooltip('时钟样式'));
    await tester.pumpAndSettle();
    final wheel = find.byKey(const ValueKey('dial-style-wheel'));
    expect(tester.getSize(wheel).width, lessThan(140));
    final initial = c.state.settings.dial;
    await tester.tap(find.text('翻页时钟').hitTestable());
    await tester.pumpAndSettle();
    expect(c.state.settings.dial, initial);
    final gesture = await tester.startGesture(tester.getCenter(wheel));
    await gesture.moveBy(const Offset(0, -50));
    await tester.pump(const Duration(milliseconds: 120));
    expect(c.state.settings.dial, initial);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(c.state.settings.dial, DialStyle.flip);
    expect(gateway.calls.where((name) => name == 'setting'), hasLength(1));
    expect(wheel, findsOneWidget);
  });

  testWidgets('计时页任务下拉只负责选择任务', (tester) async {
    final gateway = TestGateway();
    final c = await launchGoals(tester, gateway, page: 2);
    await tester.tap(find.widgetWithText(OutlinedButton, '数学'));
    await tester.pumpAndSettle();
    expect(find.text('编辑当前任务'), findsNothing);
    await tester.tap(find.text('阅读'));
    await tester.pumpAndSettle();
    expect(c.state.selectedTaskId, 'read');
  });

  testWidgets('计时 3 秒进入纯黑，轻触唤回，暂停不会自动隐藏', (tester) async {
    final g = TestGateway();
    g.data['settings']['oled'] = true;
    final c = await launchGoals(tester, g, page: 2);
    final desk = find.byKey(const ValueKey('desk-clock'));
    await tester.tap(find.byTooltip('时钟样式'));
    await tester.pumpAndSettle();
    for (var i = DialStyle.rain.index; i < DialStyle.minimal.index; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(c.state.settings.dial, DialStyle.minimal);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('开始专注'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(desk, findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(desk, findsOneWidget);
    expect(
      tester
          .widget<Material>(
            find.descendant(of: desk, matching: find.byType(Material)).first,
          )
          .color,
      Colors.black,
    );
    expect(find.byTooltip('暂停专注').hitTestable(), findsNothing);
    expect(
      find.descendant(of: desk, matching: find.byType(Text)),
      findsOneWidget,
    );
    await tester.tap(desk);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('暂停专注'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(desk, findsNothing);
    expect(c.state.active!.running, isFalse);
  });
  testWidgets('全部表盘支持横竖屏、跨小时和长时间数字偏移', (tester) async {
    final g = TestGateway();
    final c = await launchGoals(tester, g, page: 2);
    await c.command('start', {'id': 'read'});
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));
    final desk = find.byKey(const ValueKey('desk-clock'));
    for (final style in DialStyle.values) {
      await c.command('setting', {'key': 'dial', 'value': style.name});
      for (final size in [const Size(320, 640), const Size(740, 320)]) {
        tester.view.physicalSize = size;
        g.data['elapsedMs'] = 3599000;
        await c.reload();
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        final dial = find.descendant(
          of: desk,
          matching: find.byType(FocusDial),
        );
        final start = tester.getCenter(dial);
        g.data['elapsedMs'] = 3600000;
        await c.reload();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(seconds: 3));
        final delta = (tester.getCenter(dial) - start).distance;
        expect(delta, inExclusiveRange(0, 15));
        expect(tester.takeException(), isNull);
      }
    }
    await c.command('finish');
    await tester.pumpAndSettle();
    expect(desk, findsNothing);
  });
}

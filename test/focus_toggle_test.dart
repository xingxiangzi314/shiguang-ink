import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/focus_toggle.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/tasks.dart';
import 'package:shiguang_focus/ui.dart';

import 'test_gateway.dart';

double iconProgress(WidgetTester tester) {
  final button = find.byType(FocusToggleButton);
  final icon = tester.widget<RoundedPlayIcon>(
    find.descendant(of: button, matching: find.byType(RoundedPlayIcon)),
  );
  final shape = tester
      .widgetList<Material>(
        find.descendant(of: button, matching: find.byType(Material)),
      )
      .map((widget) => widget.shape)
      .whereType<FocusToggleShape>()
      .single;
  // The monochrome button stays circular while its play/pause glyph morphs.
  expect(shape.progress, 0);
  return icon.progress;
}

FocusPetalPainter backdrop(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((widget) => widget.painter)
    .whereType<FocusPetalPainter>()
    .single;

void main() {
  Future<void> show(
    WidgetTester tester, {
    required bool running,
    bool reduced = false,
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Center(
          child: FocusPetalStage(
            running: running,
            child: FocusToggleButton(
              running: running,
              label: running ? '暂停专注' : '开始专注',
              onTap: onTap,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('初始状态正确，静止后不持续运行动画', (tester) async {
    await show(tester, running: true);
    expect(iconProgress(tester), 1);
    expect(tester.getSize(find.byType(FocusToggleButton)), const Size(58, 58));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await show(tester, running: false);
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('启停连续变形，快速反向从当前进度衔接，尺寸不变', (tester) async {
    await show(tester, running: false);
    final before = tester.getRect(find.byType(FocusToggleButton));
    await show(tester, running: true);
    await tester.pump(const Duration(milliseconds: 60));
    final middle = iconProgress(tester);
    expect(middle, greaterThan(0));
    expect(middle, lessThan(1));
    await show(tester, running: false);
    expect(iconProgress(tester), middle);
    await tester.pump(const Duration(milliseconds: 80));
    expect(iconProgress(tester), lessThan(middle));
    await show(tester, running: true);
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 1);
    expect(tester.getRect(find.byType(FocusToggleButton)), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('播放和暂停图标切换后轻弹一次，随后恢复原尺寸', (tester) async {
    await show(tester, running: false);
    final button = find.byType(FocusToggleButton);
    final face = find.descendant(
      of: button,
      matching: find.byType(DecoratedBox),
    );
    final restingRect = tester.getRect(face);
    for (final running in [true, false]) {
      await show(tester, running: running);
      await tester.pump(const Duration(milliseconds: 150));
      expect(iconProgress(tester), running ? 1 : 0);
      final rebound = tester.getRect(face);
      expect(rebound.center, restingRect.center);
      expect(rebound.width, greaterThan(restingRect.width * 1.02));
      expect(rebound.width, lessThan(restingRect.width * 1.04));
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.getRect(face).width, lessThan(rebound.width));
      await tester.pumpAndSettle();
      expect(tester.getRect(face), restingRect);
    }
  });

  testWidgets('实际点击启停时，裁剪与按钮轮廓逐帧一致且没有圆形水波纹', (tester) async {
    var running = false;
    void toggleRunning() => running = !running;
    await show(tester, running: running, onTap: toggleRunning);
    final button = find.byType(FocusToggleButton);
    final fill = find.descendant(
      of: button,
      matching: find.byType(DecoratedBox),
    );
    final clip = find.descendant(of: button, matching: find.byType(ClipPath));
    final ink = tester.widget<InkWell>(
      find.descendant(of: button, matching: find.byType(InkWell)),
    );
    expect(ink.splashFactory, NoSplash.splashFactory);
    expect(ink.highlightColor, Colors.transparent);
    expect(ink.hoverColor, Colors.transparent);

    for (final target in [true, false]) {
      await tester.tap(button);
      expect(running, target);
      await show(tester, running: running, onTap: toggleRunning);
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        final decoration =
            tester.widget<DecoratedBox>(fill).decoration as ShapeDecoration;
        expect(decoration.shadows, isNull);
        final clipper = tester.widget<ClipPath>(clip).clipper!;
        expect((clipper as ShapeBorderClipper).shape, same(decoration.shape));
      }
    }
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 0);
  });

  testWidgets('减少动态效果时直接同步状态，也可中途关闭动画', (tester) async {
    await show(tester, running: false);
    await show(tester, running: true);
    await tester.pump(const Duration(milliseconds: 90));
    await show(tester, running: true, reduced: true);
    expect(iconProgress(tester), 1);
    expect(backdrop(tester).progress, 1);
    await show(tester, running: false, reduced: true);
    expect(iconProgress(tester), 0);
    expect(backdrop(tester).progress, 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('灰色花瓣与按钮同步且反向旋转，中途反向保持衔接', (tester) async {
    await show(tester, running: false);
    await show(tester, running: true);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      final shape = tester
          .widgetList<Material>(find.byType(Material))
          .map((widget) => widget.shape)
          .whereType<FocusToggleShape>()
          .single;
      final gray = backdrop(tester);
      expect(
        gray.progress.clamp(0.0, 1.0),
        closeTo(iconProgress(tester), .000001),
      );
      expect(gray.rotation, lessThan(0));
      expect(shape.rotation, greaterThan(0));
      expect(gray.rotation + shape.rotation, closeTo(0, .000001));
    }
    final middle = backdrop(tester).progress;
    await show(tester, running: false);
    expect(backdrop(tester).progress, closeTo(middle, .000001));
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      backdrop(tester).progress.clamp(0.0, 1.0),
      closeTo(iconProgress(tester), .000001),
    );
    await tester.pumpAndSettle();
    expect(backdrop(tester).progress, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('点击只提交操作，确认状态前不自行变形，禁用时不可点击', (tester) async {
    var calls = 0;
    await show(tester, running: false, onTap: () => calls++);
    await tester.tap(find.byType(FocusToggleButton));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(iconProgress(tester), 0);
    await show(tester, running: false);
    await tester.tap(find.byType(FocusToggleButton));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('专注页与沉浸页同步，失败不误显示运行，外部结束恢复圆形', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = TestGateway();
    final controller = FocusController(gateway);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ShiguangApp(controller: controller, startPolling: false, initialPage: 2),
    );
    await tester.pumpAndSettle();
    gateway.fail = true;
    Future<void> begin() async {
      await tester.tap(find.byType(FocusToggleButton));
      await tester.pumpAndSettle();
    }

    await begin();
    expect(
      tester.widget<FocusToggleButton>(find.byType(FocusToggleButton)).running,
      isFalse,
    );
    expect(iconProgress(tester), 0);
    gateway.fail = false;
    await begin();
    expect(iconProgress(tester), 1);
    await tester.pumpWidget(
      MaterialApp(home: FocusScreen(controller: controller)),
    );
    await tester.pumpAndSettle();
    final button = find.byType(FocusToggleButton);
    final immersiveCenter = tester.getCenter(button);
    expect(tester.widget<FocusToggleButton>(button).size, 60);
    expect(find.byTooltip('切换数字时钟'), findsOneWidget);
    expect(find.byTooltip('关闭完成提醒'), findsOneWidget);
    expect(iconProgress(tester), 1);
    await tester.tap(find.byType(FocusToggleButton));
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 0);
    await controller.command('resume');
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 1);
    await controller.command('finish');
    await tester.pumpAndSettle();
    expect(iconProgress(tester), 0);
    expect(tester.getCenter(button).dx, immersiveCenter.dx);
    expect(tester.widget<FocusToggleButton>(button).size, 78);
    expect(find.text('结束并保存').hitTestable(), findsNothing);
    await begin();
    expect(iconProgress(tester), 1);
    expect(tester.getCenter(button), immersiveCenter);
    expect(gateway.calls.where((name) => name == 'pause').length, 1);
    expect(tester.takeException(), isNull);
  });
}

// Render animation frames from the same widgets and routes as the Android app.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';

import '../test/ctdp_gateway.dart';
import '../test/test_gateway.dart';

void main() {
  testWidgets('Capture the main app motion with demonstration data', (
    tester,
  ) async {
    const path = String.fromEnvironment('PREVIEW_DIR');
    const font = String.fromEnvironment('PREVIEW_FONT');
    const icons = String.fromEnvironment('PREVIEW_ICONS');
    if (path.isEmpty) throw StateError('Pass PREVIEW_DIR');
    final oldShadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = oldShadows);
    await tester.runAsync(() async {
      await Directory(path).create(recursive: true);
      for (final entry in {
        'Roboto': font,
        'Ahem': font,
        'MaterialIcons': icons,
      }.entries) {
        final bytes = await File(entry.value).readAsBytes();
        await (FontLoader(
          entry.key,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    const key = ValueKey('app-motion-preview');

    Future<FocusController> mount(TestGateway gateway) async {
      final c = FocusController(gateway);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ShiguangApp(
            key: ObjectKey(c),
            controller: c,
            startPolling: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> frame(String name, int index) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final number = index.toString().padLeft(2, '0');
        await File(
          '$path/$name-$number.png',
        ).writeAsBytes(data!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull, reason: name);
    }

    Future<void> capture(
      String name,
      Future<void> Function() action, {
      int count = 14,
    }) async {
      await frame(name, 0);
      await action();
      await tester.pump();
      for (var index = 1; index <= count; index++) {
        await tester.pump(const Duration(milliseconds: 20));
        await frame(name, index);
      }
      await tester.pumpAndSettle();
      await frame(name, count + 1);
    }

    final gateway = TestGateway();
    final now = beijingNow();
    for (final (offset, taskId, minutes) in [
      (0, 'math', 85),
      (0, 'read', 46),
      (2, 'math', 184),
      (4, 'read', 66),
      (7, 'math', 275),
    ]) {
      final date = now.subtract(Duration(days: offset));
      final end = beijingEpoch(
        beijingCalendar(date.year, date.month, date.day, 12),
      );
      await gateway.command('addSession', {
        'taskId': taskId,
        'startAt': end - minutes * 60000,
        'endAt': end,
        'goal': '完成练习与复盘',
      });
    }
    final c = await mount(gateway);
    await capture('start', () async {
      expect(await c.command('start', {'goal': '完成今日练习'}), isTrue);
    });
    await capture('pause', () async => c.command('pause'));
    await capture('to-stats', () => tester.tap(find.text('统计数据').last));
    await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
    await tester.pumpAndSettle();
    await capture('heatmap-trend', () => tester.tap(find.text('趋势图')));
    await capture('trend-heatmap', () => tester.tap(find.text('热力图')));
    await tester.tap(find.byTooltip('关闭热力图'));
    await tester.pumpAndSettle();
    await capture('to-settings', () => tester.tap(find.text('设置').last));
    await capture(
      'theme',
      () async => c.command('setting', {'key': 'theme', 'value': 'dark'}),
    );
    final toggle = find.text('完成提醒');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await capture('preference', () => tester.tap(toggle));

    await mount(CtdpTestGateway('precedents'));
    final details = find.byKey(const ValueKey('ctdp-details'));
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    final precedents = find.byKey(const ValueKey('ctdp-precedents-entry'));
    await tester.ensureVisible(precedents);
    await tester.pumpAndSettle();
    await capture('ctdp-precedents', () => tester.tap(precedents));
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    final history = find.byKey(const ValueKey('ctdp-history-entry'));
    await tester.ensureVisible(history);
    await tester.pumpAndSettle();
    await capture('ctdp-history', () => tester.tap(history));
    await tester.pumpWidget(const SizedBox());
    debugDisableShadows = oldShadows;
  });
}

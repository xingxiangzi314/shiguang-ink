import 'package:shiguang_focus/models.dart';
// Explicit preview tool, not bundled in the application. All records below are demonstration data.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/ui.dart';
import 'package:shiguang_focus/wheel_time_picker.dart';
import '../test/ctdp_gateway.dart';
import '../test/record_navigation.dart';
import '../test/test_gateway.dart';

void main() {
  testWidgets('Render Flutter preview with demonstration records', (
    tester,
  ) async {
    const output = String.fromEnvironment('PREVIEW_DIR');
    const fontPath = String.fromEnvironment('PREVIEW_FONT');
    const iconPath = String.fromEnvironment('PREVIEW_ICONS');
    debugDisableShadows = false;
    if (output.isEmpty)
      throw StateError(
        'Pass PREVIEW_DIR and optionally PREVIEW_FONT with --dart-define.',
      );
    await tester.runAsync(() => Directory(output).create(recursive: true));
    if (fontPath.isNotEmpty) {
      await tester.runAsync(() async {
        final bytes = await File(fontPath).readAsBytes();
        await (FontLoader(
          'Roboto',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        await (FontLoader(
          'Ahem',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
    }
    if (iconPath.isNotEmpty) {
      await tester.runAsync(() async {
        final bytes = await File(iconPath).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
    }
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    final gateway = TestGateway();
    final now = beijingNow();
    final sessions = gateway.data['sessions'] as List;
    (gateway.data['tasks'] as List).add({
      'id': 'english',
      'title': '英语练习',
      'color': '#31aa91',
      'icon': 'language',
      'mode': 'down',
      'minutes': 30,
      'done': false,
    });
    var sequence = 0;
    for (var day = 0; day < 38; day++) {
      if (day % 6 == 4) continue;
      for (var task = 0; task < 3; task++) {
        final start = beijingEpoch(
          beijingCalendar(now.year, now.month, now.day - day, 8 + task * 2),
        );
        final multiplier = day > 0 && day % 5 == 0
            ? 3
            : day > 0 && day % 7 == 0
            ? 2
            : 1;
        final duration = (25 + (day * 7 + task * 13) % 50) * multiplier * 60000;
        sessions.add({
          'id': 'demo-${sequence++}',
          'taskId': ['math', 'read', 'english'][task],
          'title': ['数学', '阅读', '英语练习'][task],
          'color': ['#087dff', '#ed9b45', '#31aa91'][task],
          'mode': 'down',
          'startAt': start,
          'endAt': start + duration,
          'durationMs': duration,
          'segments': [
            {'start': start, 'end': start + duration},
          ],
        });
      }
    }
    gateway.data['active'] = {
      'taskId': 'math',
      'title': '数学',
      'goal': '整理第三章错题并完成两道变式题',
      'color': '#087dff',
      'icon': 'book',
      'mode': 'down',
      'targetMs': 1500000,
      'running': true,
    };
    gateway.data['elapsedMs'] = 487000;
    final controller = FocusController(gateway);
    const boundary = Key('preview-canvas');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ShiguangApp(controller: controller, startPolling: false),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final render = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    await capture('todo');
    await tester.tap(find.byTooltip('沉浸时钟'));
    await tester.pumpAndSettle();
    await capture('immersive-clock');
    await tester.tap(find.byTooltip('退出沉浸模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
    await capture('stats');
    await tester.tap(find.byTooltip('选择统计日期'));
    await tester.pumpAndSettle();
    await capture('calendar');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await showStatsRecords(tester);
    await capture('records');
    await showStatsRecords(tester, period: FocusPeriod.month);
    await capture('records-month');
    await showStatsRecords(tester, period: FocusPeriod.day);
    gateway.data['ctdp'] = protocolFixture('history')['ctdp'];
    await controller.reload();
    await tester.pumpAndSettle();
    await showCtdpHistory(tester);
    await capture('records-ctdp');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await showStatsRecords(tester);
    gateway.data.remove('ctdp');
    await controller.reload();
    await tester.pumpAndSettle();
    await capture('record-add-entry');
    await tester.tap(find.byKey(const ValueKey('add-focus-record')));
    await tester.pumpAndSettle();
    await capture('record-add');
    await tester.tap(find.byKey(const ValueKey('record-end-time')));
    await tester.pumpAndSettle();
    await capture('record-add-clock');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭记录补记'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('focus-record-demo-2')),
    );
    await tester.tap(find.byKey(const ValueKey('focus-record-demo-2')));
    await tester.pumpAndSettle();
    await capture('record-detail');
    await tester.tap(find.text('编辑记录'));
    await tester.pumpAndSettle();
    await capture('record-editor');
    await tester.tap(find.byKey(const ValueKey('record-end-time')));
    await tester.pumpAndSettle();
    expect(find.byType(WheelTimePickerDialog), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);
    await capture('record-clock-picker');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('record-task-selector')));
    await tester.pumpAndSettle();
    await capture('record-task-picker');
    await tester.tap(find.byKey(const ValueKey('record-task-option-read')));
    await tester.pumpAndSettle();
    await capture('record-editor-taskchanged');
    await tester.tap(find.byTooltip('关闭记录编辑'));
    await tester.pumpAndSettle();
    await controller.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('选择统计日期'));
    await tester.pumpAndSettle();
    await capture('calendar-dark');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await showStatsRecords(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('focus-record-demo-2')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('focus-record-demo-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑记录'));
    await tester.pumpAndSettle();
    await capture('record-editor-dark');
    await tester.tap(find.byTooltip('关闭记录编辑'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('add-focus-record')));
    await tester.tap(find.byKey(const ValueKey('add-focus-record')));
    await tester.pumpAndSettle();
    await capture('record-add-dark');
    await tester.tap(find.byKey(const ValueKey('record-end-time')));
    await tester.pumpAndSettle();
    await capture('record-wheel-dark');
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    await capture('record-wheel-small');
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭记录补记'));
    await tester.pumpAndSettle();
    await controller.command('setting', {'key': 'theme', 'value': 'light'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const PageStorageKey('stats-scroll')),
      const Offset(0, 900),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
    await tester.pumpAndSettle();
    await capture('month-heatmap-current');
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    await capture('month-heatmap-light');
    await tester.tap(find.byTooltip('关闭热力图'));
    await tester.pumpAndSettle();
    await controller.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    await capture('month-heatmap-dark');
    await tester.tap(find.byTooltip('关闭热力图'));
    await tester.pumpAndSettle();
    await controller.command('setting', {'key': 'theme', 'value': 'light'});
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    await capture('month-heatmap-compact');
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭热力图'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    final chart = tester.getRect(
      find.byKey(const ValueKey('distribution-donut')),
    );
    for (final id in ['math', 'read', 'english']) {
      final row = tester.getRect(find.byKey(ValueKey('distribution-task-$id')));
      expect(row.top, greaterThanOrEqualTo(chart.top - .01));
      expect(row.bottom, lessThanOrEqualTo(chart.bottom + .01));
    }
    await capture('stats-compact');
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpAndSettle();
    await tester.tap(find.text('周').first);
    await tester.pumpAndSettle();
    await capture('stats-week');
    await tester.tap(find.text('日').first);
    await tester.pumpAndSettle();
    gateway.data['sessions'] = [];
    await controller.reload();
    await tester.pumpAndSettle();
    await capture('stats-empty');
    gateway.data['sessions'] = sessions;
    await controller.reload();
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -270),
    );
    await tester.pumpAndSettle();
    await capture('heatmap');
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await capture('settings');
    await controller.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pump();
    await capture('theme-00');
    for (var frame = 1; frame <= 14; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
      await capture('theme-${frame.toString().padLeft(2, '0')}');
    }
    await tester.pumpAndSettle();
    await capture('settings-dark');
    await controller.command('setting', {'key': 'theme', 'value': 'light'});
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('触感强度'));
    await tester.tap(find.text('触感强度'));
    await tester.pumpAndSettle();
    await capture('haptic-strength');
    Navigator.of(tester.element(find.byType(Slider))).pop();
    await tester.pumpAndSettle();
    final header = tester.getRect(find.byType(PageHeader));
    final settingsView = find.byKey(const PageStorageKey('settings-scroll'));
    final settingsScroll = find
        .descendant(of: settingsView, matching: find.byType(Scrollable))
        .first;
    tester.state<ScrollableState>(settingsScroll).position.jumpTo(72);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(PageHeader)), header);
    await capture('settings-scroll');
    await controller.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    await capture('settings-scroll-dark');
    await tester.tap(find.text('待办').last);
    await tester.pumpAndSettle();
    await capture('dark');
    const dockKey = ValueKey('focus-bottom-navigation');
    Future<void> recordDockTap(String label, String prefix) async {
      final target = find.descendant(
        of: find.byKey(dockKey),
        matching: find.text(label),
      );
      await capture('$prefix-00');
      await tester.tap(target);
      await tester.pump();
      for (var frame = 1; frame <= 22; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        await capture('$prefix-${frame.toString().padLeft(2, '0')}');
      }
      await tester.pumpAndSettle();
      await capture('$prefix-rest');
    }

    await controller.command('setting', {'key': 'theme', 'value': 'light'});
    await tester.pumpAndSettle();
    await recordDockTap('待办', 'dock-tap');
    await recordDockTap('设置', 'dock-settings');
    await recordDockTap('待办', 'dock-todo');
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
    tester.view.resetViewPadding();
    debugDisableShadows = true;
  });
}

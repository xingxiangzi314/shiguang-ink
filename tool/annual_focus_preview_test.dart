// Explicit preview-only fixture. These demonstration records never enter the app.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import '../test/test_gateway.dart';

void main() {
  testWidgets(
    'Render annual heatmap and monthly trend using demonstration data',
    (tester) async {
      const output = String.fromEnvironment('PREVIEW_DIR');
      const fontPath = String.fromEnvironment('PREVIEW_FONT');
      const iconPath = String.fromEnvironment('PREVIEW_ICONS');
      if (output.isEmpty) throw StateError('PREVIEW_DIR is required');
      final previousShadows = debugDisableShadows;
      addTearDown(() => debugDisableShadows = previousShadows);
      debugDisableShadows = false;
      await tester.runAsync(() async {
        final bytes = await File(fontPath).readAsBytes();
        for (final name in ['Roboto', 'Ahem']) {
          await (FontLoader(
            name,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        }
        final icons = await File(iconPath).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons)))).load();
      });
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
      final gateway = TestGateway();
      final sessions = gateway.data['sessions'] as List;
      var sequence = 0;
      for (final entry in {
        7: 20 * 60 + 54,
        8: 84 * 60 + 35,
        9: 131 * 60 + 22,
        10: 109 * 60 + 24,
        11: 18 * 60 + 40,
      }.entries) {
        var remaining = entry.value, day = 1;
        while (remaining > 0) {
          final minutes = math.min(remaining, 360);
          final start = beijingEpoch(
            beijingCalendar(2026, entry.key, day++, 8),
          );
          final mathTask = sequence.isEven;
          sessions.add({
            'id': 'annual-demo-${sequence++}',
            'taskId': mathTask ? 'math' : 'read',
            'title': mathTask ? '数学' : '阅读',
            'color': mathTask ? '#087dff' : '#ed9b45',
            'mode': 'up',
            'startAt': start,
            'endAt': start + minutes * 60000,
            'durationMs': minutes * 60000,
            'segments': [
              {'start': start, 'end': start + minutes * 60000},
            ],
          });
          remaining -= minutes;
        }
      }
      for (var i = 0; i < 2; i++) {
        final start = beijingEpoch(beijingCalendar(2026, 11, 7, 8 + i * 2));
        final duration = (45 + i * 5) * 60000;
        sessions.add({
          'id': 'today-demo-$i',
          'taskId': i == 0 ? 'math' : 'read',
          'title': i == 0 ? '数学' : '阅读',
          'color': i == 0 ? '#087dff' : '#ed9b45',
          'mode': 'up',
          'startAt': start,
          'endAt': start + duration,
          'durationMs': duration,
          'segments': [
            {'start': start, 'end': start + duration},
          ],
        });
      }
      final c = FocusController(gateway);
      const canvasKey = ValueKey('annual-preview-canvas');
      await tester.pumpWidget(
        RepaintBoundary(
          key: canvasKey,
          child: ShiguangApp(
            controller: c,
            startPolling: false,
            initialPage: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String name) async {
        final render = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(canvasKey),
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

      await capture('annual-heatmap');
      await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
      await tester.pumpAndSettle();
      final frame = find.byKey(const ValueKey('focus-records-dialog-frame'));
      final reference = tester.getRect(frame);
      expect(reference.height, 448);
      await capture('dialog-heatmap');
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      expect(tester.getRect(frame), reference);
      Future<void> revealSeptember() async {
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('annual-trend-scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        scrollable.position.jumpTo(480);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('annual-trend-month-9')));
        await tester.pumpAndSettle();
      }

      await revealSeptember();
      await capture('dialog-trend');
      await tester.tap(find.text('热力图'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('上个月'));
      await tester.pumpAndSettle();
      expect(tester.getRect(frame), reference);
      await capture('dialog-five-week');
      await tester.tap(find.byTooltip('关闭热力图'));
      await tester.pumpAndSettle();
      await c.command('setting', {'key': 'theme', 'value': 'dark'});
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('view-focus-heatmap')));
      await tester.pumpAndSettle();
      await capture('dialog-heatmap-dark');
      await tester.tap(find.text('趋势图'));
      await tester.pumpAndSettle();
      await revealSeptember();
      await capture('dialog-trend-dark');
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      expect(tester.getRect(frame).height, 448);
      await capture('dialog-small');
      tester.view.physicalSize = const Size(320, 480);
      await tester.pumpAndSettle();
      expect(tester.getRect(frame).height, lessThanOrEqualTo(448));
      await capture('dialog-short-screen');
      await tester.tap(find.byTooltip('关闭热力图'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      debugDisableShadows = previousShadows;
    },
  );
}

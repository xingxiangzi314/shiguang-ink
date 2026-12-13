// Explicit preview of actual Flutter frames; demonstration data never ships.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/focus_toggle.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/tasks.dart';

import '../test/test_gateway.dart';

void main() {
  testWidgets('Render real start and pause animation frames', (tester) async {
    const output = String.fromEnvironment('PREVIEW_DIR');
    const fontPath = String.fromEnvironment('PREVIEW_FONT');
    const iconPath = String.fromEnvironment('PREVIEW_ICONS');
    const immersive = bool.fromEnvironment('PREVIEW_IMMERSIVE');
    const theme = String.fromEnvironment(
      'PREVIEW_THEME',
      defaultValue: 'light',
    );
    if (output.isEmpty) throw StateError('Pass PREVIEW_DIR');
    final previousDisableShadows = debugDisableShadows;
    debugDisableShadows = false;
    await tester.runAsync(() async {
      await Directory(output).create(recursive: true);
      for (final entry in {
        'Roboto': fontPath,
        'MaterialIcons': iconPath,
      }.entries) {
        if (entry.value.isEmpty) continue;
        final bytes = await File(entry.value).readAsBytes();
        await (FontLoader(
          entry.key,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    final gateway = TestGateway();
    (gateway.data['settings'] as Map<String, dynamic>)['theme'] = theme;
    final controller = FocusController(gateway);
    const boundary = Key('motion-canvas');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ShiguangApp(controller: controller, startPolling: false),
      ),
    );
    await tester.pumpAndSettle();
    if (immersive) {
      await tester.tap(find.byTooltip('沉浸时钟'));
      await tester.pumpAndSettle();
    }
    final toggle = find.byType(FocusToggleButton);
    final button = tester.getRect(toggle);
    for (final entry in {
      if (!immersive) 'crop': tester.getRect(find.byType(ClockCard)),
      'button-crop': button,
    }.entries) {
      final rect = entry.value;
      await tester.runAsync(
        () => File('$output/${entry.key}.json').writeAsString(
          jsonEncode({
            'left': rect.left,
            'top': rect.top,
            'right': rect.right,
            'bottom': rect.bottom,
          }),
        ),
      );
    }
    var frame = 0;
    Future<void> capture() async {
      expect(tester.getRect(toggle), button);
      final render = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/${(frame++).toString().padLeft(3, '0')}.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    await capture();
    for (final running in [true, false]) {
      final press = await tester.startGesture(tester.getCenter(toggle));
      await tester.pump(const Duration(milliseconds: 80));
      await press.up();
      await tester.pump();
      expect(tester.widget<FocusToggleButton>(toggle).running, running);
      await capture();
      for (var index = 0; index < 24; index++) {
        await tester.pump(const Duration(milliseconds: 20));
        await capture();
      }
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
    debugDisableShadows = previousDisableShadows;
  });
}

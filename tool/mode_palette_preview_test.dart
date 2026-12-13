// Render real UI frames, including an intentionally delayed native save.
import 'dart:async';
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
import '../test/regression_gateway.dart';

void main() {
  testWidgets('Render mode-save stability and live task palette', (
    tester,
  ) async {
    const output = String.fromEnvironment('PREVIEW_DIR');
    const fontPath = String.fromEnvironment('PREVIEW_FONT');
    const iconPath = String.fromEnvironment('PREVIEW_ICONS');
    if (output.isEmpty) throw StateError('PREVIEW_DIR required');
    final oldShadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = oldShadows);
    await tester.runAsync(() async {
      await Directory(output).create(recursive: true);
      final bytes = await File(fontPath).readAsBytes();
      for (final font in ['Roboto', 'Ahem']) {
        await (FontLoader(
          font,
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
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    const canvasKey = ValueKey('regression-preview-canvas');

    Future<void> capture(String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvasKey),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull, reason: name);
    }

    for (final dark in [false, true]) {
      final gateway = DelayedProtocolGateway();
      (gateway.data['settings'] as Json)['theme'] = dark ? 'dark' : 'light';
      final c = FocusController(gateway);
      await tester.pumpWidget(
        RepaintBoundary(
          key: canvasKey,
          child: ShiguangApp(
            key: ValueKey('mode-$dark'),
            controller: c,
            startPolling: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ctdp-details')));
      await tester.pumpAndSettle();
      final suffix = dark ? '-dark' : '';
      var frame = 0;
      await capture('mode$suffix-${frame++}');
      for (final mode in ['up', 'down']) {
        final reply = protocolFixture('empty');
        (reply['ctdp'] as Json)['focusMode'] = mode;
        gateway.responses['ctdpConfigure'] = reply;
        gateway.saving = Completer<void>();
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('ctdp-focus-mode')),
            matching: find.text(mode == 'up' ? '正计时' : '倒计时'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await capture('mode$suffix-${frame++}');
        expect(c.busy, isTrue);
        gateway.saving!.complete();
        await tester.pump();
        for (var transition = 0; transition < 3; transition++) {
          await tester.pump(const Duration(milliseconds: 60));
          await capture('mode$suffix-${frame++}');
        }
        await tester.pumpAndSettle();
        await capture('mode$suffix-${frame++}');
      }
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }

    final c = FocusController(PaletteGateway());
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvasKey,
        child: ShiguangApp(
          key: const ValueKey('palette'),
          controller: c,
          startPolling: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('tasks-before');
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
    await capture('pie-before');
    for (final entry in {'math': '#8b70e8', 'read': '#31aa91'}.entries) {
      final t = c.state.tasks.firstWhere((task) => task.id == entry.key);
      await c.command('saveTask', {
        'id': t.id,
        'title': t.title,
        'mode': t.mode,
        'minutes': t.minutes,
        'icon': t.icon,
        'color': entry.value,
      });
    }
    await tester.pumpAndSettle();
    await capture('pie-after');
    await tester.tap(find.text('待办').last);
    await tester.pumpAndSettle();
    await capture('tasks-after');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    debugDisableShadows = oldShadows;
  });
}

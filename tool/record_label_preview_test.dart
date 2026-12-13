import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/record_editor.dart';
import '../test/ctdp_gateway.dart';

void main() {
  testWidgets('Preview independent record goal label', (tester) async {
    const output = String.fromEnvironment('PREVIEW_DIR');
    const font = String.fromEnvironment('PREVIEW_FONT');
    const icons = String.fromEnvironment('PREVIEW_ICONS');
    final shadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = shadows);
    await tester.runAsync(() async {
      await Directory(output).create(recursive: true);
      final bytes = ByteData.sublistView(await File(font).readAsBytes());
      for (final name in ['Roboto', 'Ahem']) {
        await (FontLoader(name)..addFont(Future.value(bytes))).load();
      }
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(await File(icons).readAsBytes())),
          ))
          .load();
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    const canvas = ValueKey('record-label-preview');
    for (final scene in ['filled', 'focused', 'empty']) {
      final c = FocusController(CtdpTestGateway('task-result-partial'));
      await tester.pumpWidget(
        RepaintBoundary(
          key: canvas,
          child: ShiguangApp(
            key: ValueKey(scene),
            controller: c,
            startPolling: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      if (scene == 'empty') {
        addFocusRecord(context, c);
      } else {
        editFocusRecord(context, c, c.state.sessions.single);
      }
      await tester.pumpAndSettle();
      if (scene == 'focused') {
        await tester.enterText(
          find.byKey(const ValueKey('record-goal-input')),
          '背完 Unit 6 的前 20 个单词，并完成听写与错词整理',
        );
        await tester.pumpAndSettle();
      }
      final label = find.text('任务目标（选填）');
      final field = find.byKey(const ValueKey('record-goal-input'));
      expect(
        tester.getBottomLeft(label).dy + 7,
        lessThanOrEqualTo(tester.getTopLeft(field).dy),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvas),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/$scene.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
      if (scene == 'focused') {
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(label).dy + 7,
          lessThanOrEqualTo(tester.getTopLeft(field).dy),
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('save-focus-record')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('save-focus-record')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
      }
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
    debugDisableShadows = shadows;
  });
}

// Actual Flutter rendering over snapshots emitted by production Java tests.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import '../test/ctdp_gateway.dart';
import '../test/record_navigation.dart';

void main() {
  testWidgets(
    'Render CTDP promises, judgments, precedents and archived proof',
    (tester) async {
      const output = String.fromEnvironment('PREVIEW_DIR');
      const fontPath = String.fromEnvironment('PREVIEW_FONT');
      const iconPath = String.fromEnvironment('PREVIEW_ICONS');
      const followUpFixtures = String.fromEnvironment(
        'TASK_FOLLOW_UP_FIXTURES',
      );
      if (output.isEmpty) throw StateError('PREVIEW_DIR is required');
      final previousShadows = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = previousShadows);
      await tester.runAsync(() async {
        await Directory(output).create(recursive: true);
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
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 32, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      const canvasKey = ValueKey('ctdp-preview-canvas');
      for (final scene in [
        if (followUpFixtures.isNotEmpty) ...[
          (
            name: 'follow-up-records',
            fixture: 'task-continuation-open',
            action: 'records-follow-up',
            dark: false,
          ),
          (
            name: 'follow-up-start',
            fixture: 'task-continuation-open',
            action: 'history-follow-up-start',
            dark: false,
          ),
          (
            name: 'follow-up-history',
            fixture: 'task-continuation-closed',
            action: 'history-follow-up',
            dark: false,
          ),
        ],
        (
          name: 'task-result-small',
          fixture: 'task-result-pending',
          action: 'review-partial',
          dark: false,
        ),
        (
          name: 'all-edit-chains',
          fixture: 'all-edit-base',
          action: 'test-chains',
          dark: false,
        ),
        (
          name: 'all-edit-node-menu',
          fixture: 'all-edit-base',
          action: 'all-node-menu',
          dark: false,
        ),
        (
          name: 'all-edit-node-editor',
          fixture: 'all-edit-base',
          action: 'all-node-edit',
          dark: false,
        ),
        (
          name: 'all-edit-archive-editor',
          fixture: 'all-edit-base',
          action: 'all-archive-edit',
          dark: false,
        ),
        (
          name: 'minimum-before',
          fixture: 'minimum-before',
          action: 'rules',
          dark: false,
        ),
        (
          name: 'minimum-after',
          fixture: 'minimum-after',
          action: 'rules',
          dark: false,
        ),
        (
          name: 'minimum-edit',
          fixture: 'minimum-after',
          action: 'rules',
          dark: false,
        ),
        (
          name: 'minimum-history',
          fixture: 'minimum-after',
          action: 'history',
          dark: false,
        ),
        (
          name: 'task-result-form',
          fixture: 'task-result-pending',
          action: 'review-partial',
          dark: false,
        ),
        (
          name: 'task-result-form-dark',
          fixture: 'task-result-pending',
          action: 'review-partial',
          dark: true,
        ),
        (
          name: 'task-result-history',
          fixture: 'task-result-partial',
          action: 'history-status',
          dark: false,
        ),
        (
          name: 'task-result-labels',
          fixture: 'task-result-partial',
          action: 'records-status',
          dark: false,
        ),
        (
          name: 'task-result-record',
          fixture: 'task-result-partial',
          action: 'records-detail',
          dark: false,
        ),
        (
          name: 'timeline-edit-light',
          fixture: 'test-timeline',
          action: 'timeline-edit',
          dark: false,
        ),
        (
          name: 'timeline-dark',
          fixture: 'test-timeline',
          action: 'timeline',
          dark: true,
        ),
        (
          name: 'timeline-menu-dark',
          fixture: 'test-timeline',
          action: 'timeline-menu',
          dark: true,
        ),
        (
          name: 'timeline-delete-dark',
          fixture: 'test-timeline',
          action: 'timeline-delete',
          dark: true,
        ),
        (
          name: 'shared-pause',
          fixture: 'shared-pause',
          action: 'review',
          dark: false,
        ),
        (
          name: 'shared-finish',
          fixture: 'shared-finish',
          action: 'review',
          dark: false,
        ),
        (
          name: 'test-unlock',
          fixture: 'test-tools',
          action: 'test-unlock',
          dark: false,
        ),
        (
          name: 'test-rules',
          fixture: 'test-tools',
          action: 'test-rules',
          dark: false,
        ),
        (
          name: 'test-chains',
          fixture: 'test-tools',
          action: 'test-chains',
          dark: false,
        ),
        (
          name: 'test-rule-edit',
          fixture: 'test-tools',
          action: 'test-rule-edit',
          dark: false,
        ),
        (
          name: 'test-chain-edit',
          fixture: 'test-tools',
          action: 'test-chain-edit',
          dark: false,
        ),
        (
          name: 'test-delete',
          fixture: 'test-tools',
          action: 'test-delete',
          dark: false,
        ),
        (
          name: 'test-dark',
          fixture: 'test-tools',
          action: 'test-chains',
          dark: true,
        ),
        (
          name: 'undo-pause',
          fixture: 'undo-pause',
          action: 'review',
          dark: false,
        ),
        (
          name: 'undo-finish',
          fixture: 'undo-finish',
          action: 'review',
          dark: false,
        ),
        (
          name: 'undo-resumed',
          fixture: 'undo-resumed',
          action: 'none',
          dark: false,
        ),
        (
          name: 'undo-dark',
          fixture: 'undo-pause',
          action: 'review',
          dark: true,
        ),
        (
          name: 'pause-approved',
          fixture: 'precedents',
          action: 'none',
          dark: false,
        ),
        (
          name: 'pause-resumed',
          fixture: 'resumed',
          action: 'none',
          dark: false,
        ),
        (
          name: 'rules-up',
          fixture: 'optional-up',
          action: 'rules',
          dark: false,
        ),
        (
          name: 'rules-dark',
          fixture: 'optional-up',
          action: 'rules',
          dark: true,
        ),
        (
          name: 'direct-up',
          fixture: 'optional-up',
          action: 'none',
          dark: false,
        ),
        (name: 'active-up', fixture: 'active-up', action: 'none', dark: false),
        (
          name: 'history-events',
          fixture: 'history-events',
          action: 'history',
          dark: false,
        ),
        (
          name: 'history-empty',
          fixture: 'empty',
          action: 'history',
          dark: false,
        ),
        (
          name: 'history-dark',
          fixture: 'history',
          action: 'history',
          dark: true,
        ),
        (
          name: 'scope-focused',
          fixture: 'interruption',
          action: 'review-keyboard',
          dark: false,
        ),
        (name: 'idle', fixture: 'idle', action: 'none', dark: false),
        (
          name: 'reservation',
          fixture: 'reservation',
          action: 'none',
          dark: false,
        ),
        (
          name: 'promise',
          fixture: 'reservation',
          action: 'promise',
          dark: false,
        ),
        (
          name: 'interruption',
          fixture: 'interruption',
          action: 'review',
          dark: false,
        ),
        (
          name: 'completion',
          fixture: 'completion',
          action: 'review',
          dark: false,
        ),
        (name: 'rules', fixture: 'idle', action: 'rules', dark: false),
        (
          name: 'precedents',
          fixture: 'precedents',
          action: 'precedents',
          dark: false,
        ),
        (name: 'history', fixture: 'history', action: 'history', dark: false),
        (name: 'records', fixture: 'confirmed', action: 'records', dark: false),
        (
          name: 'reservation-dark',
          fixture: 'reservation',
          action: 'none',
          dark: true,
        ),
        (
          name: 'interruption-dark',
          fixture: 'interruption',
          action: 'review',
          dark: true,
        ),
        (
          name: 'promise-dark',
          fixture: 'reservation',
          action: 'promise',
          dark: true,
        ),
      ]) {
        tester.view.physicalSize = scene.name == 'task-result-small'
            ? const Size(360, 720)
            : const Size(412, 915);
        final isFollowUp = scene.fixture.startsWith('task-continuation-');
        final g = CtdpTestGateway(isFollowUp ? 'idle' : scene.fixture);
        if (isFollowUp) {
          g.data =
              jsonDecode(
                    File(
                      '$followUpFixtures/${scene.fixture}.json',
                    ).readAsStringSync(),
                  )
                  as Json;
        }
        if (scene.action.endsWith('-status')) g.includeCompletedTaskResult();
        (g.data['settings'] as Json)['theme'] = scene.dark ? 'dark' : 'light';
        final c = FocusController(g);
        await tester.pumpWidget(
          RepaintBoundary(
            key: canvasKey,
            child: ShiguangApp(
              key: ValueKey(scene.name),
              controller: c,
              startPolling: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (scene.action.startsWith('timeline')) {
          await showCtdpHistory(tester);
          await tester.tap(find.byKey(const ValueKey('ctdp-history-main')));
          await tester.pumpAndSettle();
          final id = c.state.ctdp.events.last['id'];
          final menu = find.byKey(ValueKey('timeline-menu-$id'));
          await tester.ensureVisible(menu);
          await tester.pumpAndSettle();
          if (scene.action != 'timeline') {
            await tester.tap(menu);
            await tester.pumpAndSettle();
            if (scene.action == 'timeline-edit' ||
                scene.action == 'timeline-delete') {
              await tester.tap(
                find.text(scene.action == 'timeline-edit' ? '编辑记录' : '删除记录'),
              );
              await tester.pumpAndSettle();
            }
          }
        }
        if (scene.action == 'test-unlock') {
          await tester.tap(find.text('设置').last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('使用帮助与关于'));
          await tester.tap(find.text('使用帮助与关于'));
          await tester.pumpAndSettle();
          for (var i = 0; i < 7; i++) {
            await tester.tap(find.byKey(const ValueKey('about-version')));
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.pumpAndSettle();
        } else if (scene.action.startsWith('test-')) {
          await tester.tap(find.byKey(const ValueKey('ctdp-details')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('ctdp-test-tools')));
          await tester.pumpAndSettle();
          if (scene.action == 'test-chains' ||
              scene.action == 'test-chain-edit') {
            await tester.tap(find.text('链条').first);
            await tester.pumpAndSettle();
          }
          if (scene.action == 'test-rule-edit') {
            final id = c.state.ctdp.precedents.first['id'];
            await tester.tap(find.byKey(ValueKey('test-edit-rule-$id')));
            await tester.pumpAndSettle();
          }
          if (scene.action == 'test-chain-edit') {
            await tester.tap(
              find.byKey(ValueKey('test-edit-chain-${c.state.ctdp.auxId}')),
            );
            await tester.pumpAndSettle();
          }
          if (scene.action == 'test-delete') {
            final id = c.state.ctdp.precedents.first['id'];
            await tester.tap(find.byKey(ValueKey('test-delete-rule-$id')));
            await tester.pumpAndSettle();
          }
        }
        if (scene.action == 'promise') {
          await tester.ensureVisible(
            find.byKey(const ValueKey('ctdp-start-reserved')),
          );
          await tester.tap(find.byKey(const ValueKey('ctdp-start-reserved')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('focus-goal-input')),
            '整理第三章错题并完成复盘',
          );
          await tester.pumpAndSettle();
        }
        if (scene.action.startsWith('review')) {
          await tester.ensureVisible(find.byKey(const ValueKey('ctdp-review')));
          await tester.tap(find.byKey(const ValueKey('ctdp-review')));
          await tester.pumpAndSettle();
          if (scene.action == 'review-partial') {
            await tester.tap(find.text('未完成'));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byKey(const ValueKey('ctdp-completed-work')),
              '背完 Unit 6 的前 20 个单词',
            );
            await tester.enterText(
              find.byKey(const ValueKey('ctdp-incomplete-reason')),
              '生词比预期多，复习和默写用时较长',
            );
            await tester.pumpAndSettle();
          }
          if (scene.fixture.startsWith('shared-')) {
            await tester.tap(find.text('必要来电'));
            await tester.pumpAndSettle();
          }
          if (scene.fixture.startsWith('undo-')) {
            await tester.enterText(
              find.byKey(const ValueKey('ctdp-precedent-label')),
              '临时有事',
            );
            await tester.pumpAndSettle();
          }
          if (scene.fixture == 'interruption') {
            await tester.enterText(
              find.byKey(const ValueKey('ctdp-precedent-label')),
              '必要来电',
            );
            await tester.enterText(
              find.byKey(const ValueKey('ctdp-precedent-scope')),
              '仅限必须即时接听的工作或家人来电，处理后继续本轮',
            );
            await tester.pumpAndSettle();
            if (scene.action == 'review-keyboard') {
              tester.view.viewInsets = const FakeViewPadding(bottom: 290);
              await tester.pumpAndSettle();
              await tester.ensureVisible(
                find.byKey(const ValueKey('ctdp-precedent-scope')),
              );
              await tester.pumpAndSettle();
            }
          }
        }
        if (scene.action.startsWith('history')) {
          await showCtdpHistory(tester);
          if (scene.action == 'history-follow-up-start') {
            final id = c.state.sessions.last.id;
            final disclosure = find.byKey(ValueKey('timeline-task-result-$id'));
            await tester.ensureVisible(disclosure);
            await tester.tap(disclosure);
            await tester.pumpAndSettle();
            final action = find.byKey(ValueKey('continue-task-$id'));
            await tester.ensureVisible(action);
            await tester.tap(action);
            await tester.pumpAndSettle();
          }
        }
        if (['rules', 'precedents'].contains(scene.action)) {
          await tester.ensureVisible(
            find.byKey(const ValueKey('ctdp-details')),
          );
          await tester.tap(find.byKey(const ValueKey('ctdp-details')));
          await tester.pumpAndSettle();
          if (scene.action != 'rules') {
            final entry = find.byKey(const ValueKey('ctdp-precedents-entry'));
            await tester.ensureVisible(entry);
            await tester.pumpAndSettle();
            await tester.tap(entry);
            await tester.pumpAndSettle();
          }
        }
        if (scene.action.startsWith('records')) {
          final record = c.state.sessions.last;
          final year = beijingTime(record.startAt).year;
          c.openStatisticsDate('$year-01-01');
          await tester.pumpAndSettle();
          await showStatsRecords(tester, period: FocusPeriod.year);
          await tester.ensureVisible(
            find.byKey(ValueKey('focus-record-${record.id}')),
          );
          await tester.pumpAndSettle();
          if (scene.action == 'records-detail') {
            await tester.tap(find.byKey(ValueKey('focus-record-${record.id}')));
            await tester.pumpAndSettle();
          }
        }
        if (isFollowUp) {
          expect(find.byKey(const ValueKey('task-branch-0')), findsOneWidget);
          if (scene.action == 'history-follow-up') {
            expect(find.text('继续任务'), findsNothing);
          }
        }
        if (scene.name == 'minimum-edit') {
          await tester.ensureVisible(find.text('最少专注时间'));
          await tester.tap(find.text('最少专注时间'));
          await tester.pumpAndSettle();
        }
        if (scene.action.startsWith('all-')) {
          await showCtdpHistory(tester);
          final item = scene.action == 'all-archive-edit'
              ? c.state.ctdp.history.first
              : c.state.ctdp.nodes.firstWhere((n) => n['kind'] == 'main');
          final menu = find.byKey(ValueKey('timeline-menu-${item['id']}'));
          await tester.ensureVisible(menu);
          await tester.pumpAndSettle();
          await tester.tap(menu);
          await tester.pumpAndSettle();
          if (scene.action != 'all-node-menu') {
            await tester.tap(
              find.text(scene.action == 'all-archive-edit' ? '调整链条' : '编辑节点'),
            );
            await tester.pumpAndSettle();
          }
        }
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(canvasKey),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '$output/${scene.name}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        expect(tester.takeException(), isNull, reason: scene.name);
        await tester.pumpWidget(const SizedBox());
        tester.view.resetViewInsets();
        c.dispose();
      }
      debugDisableShadows = previousShadows;
    },
  );
}

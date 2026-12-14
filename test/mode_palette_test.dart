import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/stats_page.dart';
import 'package:shiguang_focus/ui.dart';

import 'ctdp_gateway.dart';
import 'ctdp_test.dart' show mountProtocol;
import 'regression_gateway.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'Saving timer mode keeps rule layout and colors stable; dark=$dark',
      (tester) async {
        final g = DelayedProtocolGateway();
        final c = await mountProtocol(tester, g, dark: dark);
        await tester.tap(find.byKey(const ValueKey('ctdp-details')));
        await tester.pumpAndSettle();
        final mode = find.byKey(const ValueKey('ctdp-focus-mode'));
        final initialPosition = tester.getTopLeft(mode);
        final page = tester.element(find.byKey(const ValueKey('ctdp-page-0')));
        for (final next in ['up', 'down']) {
          final reply = protocolFixture('empty');
          (reply['ctdp'] as Json)['focusMode'] = next;
          g.responses['ctdpConfigure'] = reply;
          g.saving = Completer<void>();
          await tester.tap(find.text(next == 'up' ? '正计时' : '倒计时'));
          await tester.pump();
          expect(c.busy, isTrue);
          // A save blocks input without pretending there is an active commitment.
          expect(find.text('本轮专注、预约或待判定处理完成后，才能修改模式与规则。'), findsNothing);
          expect(tester.getTopLeft(mode), initialPosition);
          expect(
            tester.element(find.byKey(const ValueKey('ctdp-page-0'))),
            same(page),
          );
          final selected = tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, next == 'up' ? '倒计时' : '正计时'),
          );
          expect(selected.onPressed, isNotNull);
          expect(
            selected.style!.backgroundColor!.resolve({}),
            AppColors(dark).ink,
          );
          expect(
            tester
                .widget<Switch>(find.byKey(const ValueKey('ctdp-enabled')))
                .onChanged,
            isNotNull,
          );
          expect(
            tester
                .widget<Switch>(
                  find.byKey(const ValueKey('ctdp-reservation-enabled')),
                )
                .onChanged,
            isNotNull,
          );
          final calls = g.configureRequests;
          await tester.tap(find.text(next == 'up' ? '正计时' : '倒计时'));
          await tester.pump(const Duration(milliseconds: 300));
          expect(g.configureRequests, calls);
          expect(tester.getTopLeft(mode), initialPosition);
          g.saving!.complete();
          await tester.pumpAndSettle();
          expect(c.state.ctdp.focusMode, next);
          expect(c.busy, isFalse);
          expect(tester.getTopLeft(mode), initialPosition);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'A failed timer-mode save retains the selection and restores input',
    (tester) async {
      final g = DelayedProtocolGateway()..rejectSave = true;
      final c = await mountProtocol(tester, g);
      await tester.tap(find.byKey(const ValueKey('ctdp-details')));
      await tester.pumpAndSettle();
      final mode = find.byKey(const ValueKey('ctdp-focus-mode'));
      final before = tester.getTopLeft(mode);
      g.saving = Completer<void>();
      await tester.tap(find.text('正计时'));
      await tester.pump();
      expect(tester.getTopLeft(mode), before);
      g.saving!.complete();
      await tester.pumpAndSettle();
      expect(c.state.ctdp.focusMode, 'down');
      expect(c.busy, isFalse);
      expect(tester.getTopLeft(mode), before);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '正计时'))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Task palette invalidates cached distribution even when sessions are unchanged',
    () async {
      final c = FocusController(PaletteGateway());
      addTearDown(c.dispose);
      await c.initialize(polling: false);
      final sessions = c.state.sessions;
      final range = PeriodRange.of(FocusPeriod.day, beijingNow());
      final before = c.statistics;
      expect(before.distribution(range).first.color, '#087dff');
      c.state = FocusState(
        sessions: sessions,
        tasks: [
          for (final task in c.state.tasks)
            FocusTask(
              id: task.id,
              title: task.title,
              color: '#31aa91',
              icon: task.icon,
              mode: task.mode,
              minutes: task.minutes,
            ),
        ],
      );
      expect(c.state.sessions, same(sessions));
      expect(c.statistics, isNot(same(before)));
      expect(
        c.statistics.distribution(range).map((d) => d.color),
        everyElement('#31aa91'),
      );
      expect(c.state.sessions.first.color, '#087dff');
      expect(c.statistics.total, before.total);
    },
  );

  testWidgets(
    'Task colors update in chart data while the legend keeps its monochrome palette',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = FocusController(PaletteGateway());
      addTearDown(c.dispose);
      await tester.pumpWidget(
        ShiguangApp(controller: c, startPolling: false, initialPage: 3),
      );
      await tester.pumpAndSettle();
      final chartState = tester.state(find.byType(StatsPage));
      expect(
        tester
            .widget<DistributionChart>(find.byType(DistributionChart))
            .items
            .first
            .color,
        '#087dff',
      );
      for (final color in ['#8b70e8', '#31aa91']) {
        final task = c.state.tasks.firstWhere((t) => t.id == 'math');
        await c.command('saveTask', {
          'id': task.id,
          'title': task.title,
          'mode': task.mode,
          'minutes': task.minutes,
          'icon': task.icon,
          'color': color,
        });
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(StatsPage)), same(chartState));
        expect(
          tester
              .widget<DistributionChart>(find.byType(DistributionChart))
              .items
              .first
              .color,
          color,
        );
        final legend = find.descendant(
          of: find.byKey(const ValueKey('distribution-task-math')),
          matching: find.byType(DecoratedBox),
        );
        expect(
          tester
              .widgetList<DecoratedBox>(legend)
              .any(
                (c) =>
                    (c.decoration is BoxDecoration) &&
                    (c.decoration as BoxDecoration).color ==
                        AppColors.of(
                          tester.element(find.byType(StatsPage)),
                        ).ink,
              ),
          isTrue,
        );
        expect(c.state.sessions.first.color, '#087dff');
        await tester.tap(find.byTooltip('待办'));
        await tester.pumpAndSettle();
        expect(find.text('数学'), findsWidgets);
        expect(c.state.tasks.firstWhere((t) => t.id == 'math').color, color);
        await tester.tap(find.byTooltip('统计数据'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DistributionChart>(find.byType(DistributionChart))
              .items
              .first
              .color,
          color,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
}

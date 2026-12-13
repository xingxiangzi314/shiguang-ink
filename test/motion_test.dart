import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/heatmap_dialog.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/settings_page.dart';
import 'package:shiguang_focus/stats_page.dart';
import 'package:shiguang_focus/tasks.dart';

import 'test_gateway.dart';

void main() {
  Finder glyph(String label) => find.byKey(ValueKey('dock-icon-$label'));
  final navigation = find.byTooltip('统计数据').last;

  Future<FocusController> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = FocusController(TestGateway());
    addTearDown(c.dispose);
    await tester.pumpWidget(ShiguangApp(controller: c, startPolling: false));
    await tester.pumpAndSettle();
    return c;
  }

  double opacity(WidgetTester tester, Type page) => tester
      .widget<Opacity>(
        find
            .ancestor(of: find.byType(page), matching: find.byType(Opacity))
            .first,
      )
      .opacity;

  testWidgets('切页保留完整底层，连点从当前可见进度衔接', (tester) async {
    final c = await mount(tester);
    await c.command('start', {'goal': '完成本轮练习'});
    await tester.pumpAndSettle();
    final todo = tester.state(find.byType(TodoPage));
    await tester.tap(navigation);
    await tester.pump();
    expect(opacity(tester, TodoPage), 1);
    await tester.pump(const Duration(milliseconds: 40));
    final first = opacity(tester, StatsPage);
    final stats = tester.state(find.byType(StatsPage));
    expect(first, inExclusiveRange(0, 1));
    await tester.tap(find.byTooltip('设置').last);
    await tester.pump();
    expect(opacity(tester, StatsPage), closeTo(first, .00001));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byTooltip('待办').last);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TodoPage)), same(todo));
    expect(find.byType(SettingsPage), findsNothing);
    expect(
      tester.state(find.byType(StatsPage, skipOffstage: false)),
      same(stats),
    );
    expect(c.state.active?.running, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('专注背景与页面同步渐变，快速反向切换不跳色 dark=$dark', (tester) async {
      final c = await mount(tester);
      if (dark) {
        await c.command('setting', {'key': 'theme', 'value': 'dark'});
        await tester.pumpAndSettle();
      }
      Color backdrop() => tester
          .widget<ColoredBox>(find.byKey(const ValueKey('home-backdrop')))
          .color;
      final base = dark ? const Color(0xff101010) : const Color(0xfff2f2f2);
      final focus = dark ? const Color(0xff202020) : Colors.white;
      expect(backdrop(), base);
      await tester.tap(find.byTooltip('专注'));
      await tester.pump();
      expect(backdrop(), base);
      await tester.pump(const Duration(milliseconds: 60));
      final mid = backdrop();
      expect(mid, Color.lerp(base, focus, opacity(tester, FocusScreen)));
      expect(mid.r, inExclusiveRange(base.r, focus.r));
      await tester.tap(find.byTooltip('待办'));
      await tester.pump();
      expect(backdrop(), mid);
      await tester.pumpAndSettle();
      expect(backdrop(), base);
      await tester.tap(find.byTooltip('专注'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(backdrop(), focus);
      await tester.tap(navigation);
      await tester.pump();
      expect(backdrop(), focus);
      await tester.pumpAndSettle();
      expect(backdrop(), base);
    });
  }

  testWidgets('系统在切换中关闭动画时立即完成，新切换也立即完成', (tester) async {
    await mount(tester);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.tap(navigation);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(opacity(tester, StatsPage), lessThan(1));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
    expect(opacity(tester, StatsPage), 1);
    expect(find.byType(TodoPage), findsNothing);
    await tester.tap(find.byTooltip('设置').last);
    await tester.pump();
    expect(opacity(tester, SettingsPage), 1);
    expect(find.byType(StatsPage), findsNothing);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
    expect(tester.getRect(glyph('设置')).width, 26);
    await tester.pump(const Duration(milliseconds: 96));
    expect(tester.getRect(glyph('设置')).width, 26);
  });

  testWidgets('设置列表不被底栏遮挡，快速点击当前页也有按压反馈', (tester) async {
    await mount(tester);
    tester.view.physicalSize = const Size(412, 650);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpAndSettle();
    final dock = find.byKey(const ValueKey('focus-bottom-navigation'));
    final settings = find.descendant(of: dock, matching: find.byTooltip('设置'));
    expect(tester.getSize(dock).height, 58);
    expect(tester.getRect(dock).bottom, 650 - 24 - 6);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final view = find.byKey(const PageStorageKey('settings-scroll'));
    expect(
      tester.getRect(view).bottom,
      lessThanOrEqualTo(tester.getRect(dock).top),
    );
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: view, matching: find.byType(Scrollable)).first,
    );
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('关于软件')).bottom,
      lessThan(tester.getRect(dock).top),
    );

    final resting = tester.getRect(glyph('设置'));
    await tester.tap(settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final pressed = tester.getRect(glyph('设置'));
    expect(pressed.width, greaterThan(resting.width));
    expect(pressed.center.dy, lessThan(resting.center.dy));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.getRect(glyph('设置')), resting);
  });

  testWidgets('五个入口只切换线框和实心图标，点击区域不随弹跳位移', (tester) async {
    await mount(tester);
    final dock = find.byKey(const ValueKey('focus-bottom-navigation'));
    final bounds = tester.getRect(dock);
    expect(find.byKey(const ValueKey('focus-dock-indicator')), findsNothing);
    for (final entry in {
      '计划': Icons.book_rounded,
      '专注': Icons.watch_later_rounded,
      '设置': Icons.settings_rounded,
      '统计数据': Icons.pie_chart_rounded,
      '待办': Icons.assignment_rounded,
    }.entries) {
      final target = find.byTooltip(entry.key);
      final area = tester.getRect(target);
      final icon = glyph(entry.key);
      final start = tester.getRect(icon);
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 98));
      expect(tester.getRect(icon).width, closeTo(start.width * 1.15, .01));
      expect(tester.getRect(icon).center.dy, closeTo(start.center.dy - 2, .01));
      expect(tester.getRect(target), area);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: icon, matching: find.byIcon(entry.value)),
        findsOneWidget,
      );
      expect(tester.getRect(icon), start);
      expect(tester.getRect(dock), bounds);
    }
  });

  testWidgets('连续切换从当前帧衔接，跨栏不点亮中间图标', (tester) async {
    await mount(tester);
    await tester.tap(find.byTooltip('设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    final settings = glyph('设置');
    final frame = tester.getRect(settings);
    expect(find.byIcon(Icons.watch_later_rounded), findsNothing);
    expect(
      find.descendant(of: settings, matching: find.byType(Icon)),
      findsNWidgets(2),
    );
    await tester.tap(find.byTooltip('计划'));
    await tester.pump();
    expect(tester.getRect(settings), frame);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    expect(find.byIcon(Icons.book_rounded), findsOneWidget);
  });

  testWidgets('热力图和趋势图快速反向切换时外框固定', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusHeatmapDialog(
            days: const {'2026-11-07': 60000},
            selected: beijingCalendar(2026, 11, 7),
            now: beijingCalendar(2026, 11, 18),
          ),
        ),
      ),
    );
    final dialog = find.byKey(const ValueKey('focus-records-dialog-frame'));
    final bounds = tester.getRect(dialog);
    for (final tab in ['趋势图', '热力图', '趋势图', '热力图']) {
      await tester.tap(find.text(tab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getRect(dialog), bounds);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dialog-trend-pane')), findsNothing);
    expect(
      find.byKey(const ValueKey('focus-records-month-view')),
      findsOneWidget,
    );
  });
}

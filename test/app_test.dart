import 'package:shiguang_focus/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/settings_page.dart';
import 'package:shiguang_focus/statistics.dart';
import 'package:shiguang_focus/stats_page.dart';
import 'package:shiguang_focus/tasks.dart';
import 'package:shiguang_focus/ui.dart';
import 'test_gateway.dart';
import 'haptic_mock.dart';

Future<FocusController> launch(
  WidgetTester tester,
  TestGateway gateway, {
  Size size = const Size(412, 915),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final c = FocusController(gateway);
  await tester.pumpWidget(ShiguangApp(controller: c, startPolling: false));
  await tester.pumpAndSettle();
  addTearDown(c.dispose);
  return c;
}

void main() {
  testWidgets('读取失败时可导出、选取备份，也能重试回到首页', (tester) async {
    final gateway = TestGateway()..fail = true;
    final c = await launch(tester, gateway);
    expect(c.loaded, isFalse);
    await tester.tap(find.text('导出原始数据'));
    await tester.tap(find.text('从备份恢复'));
    expect(gateway.exports, ['json']);
    expect(gateway.calls, contains('import'));
    gateway.fail = false;
    await tester.tap(find.text('重新读取本机数据'));
    await tester.pumpAndSettle();
    expect(c.loaded, isTrue);
    expect(find.text('重新读取本机数据'), findsNothing);
  });

  testWidgets('设置使用原生开关，点击滑块或整行只保存一次', (tester) async {
    final gateway = TestGateway();
    final c = await launch(tester, gateway);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('屏幕常亮'), findsNothing);
    await tester.tap(find.text('计时与反馈'));
    await tester.pumpAndSettle();
    expect(find.text('完成提醒'), findsOneWidget);
    expect(find.text('OLED 纯黑模式'), findsOneWidget);
    final name = find.text('屏幕常亮');
    final row = find.ancestor(of: name, matching: find.byType(InkWell)).first;
    final control = find.descendant(of: row, matching: find.byType(Switch));
    final style = SwitchTheme.of(tester.element(control));
    expect(style.trackColor!.resolve({}), const Color(0xffe4e4e7));
    expect(
      style.trackColor!.resolve({WidgetState.selected}),
      const AppColors(false).done,
    );
    expect(style.thumbColor!.resolve({}), Colors.white);
    expect(tester.widget<Switch>(control).value, isFalse);
    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(c.state.settings.keepAwake, isTrue);
    expect(gateway.calls.where((name) => name == 'setting'), hasLength(1));
    await tester.tap(name);
    await tester.pumpAndSettle();
    expect(c.state.settings.keepAwake, isFalse);
    expect(gateway.calls.where((name) => name == 'setting'), hasLength(2));
    await c.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    final dark = SwitchTheme.of(tester.element(control));
    final colors = const AppColors(true);
    expect(dark.trackColor!.resolve({}), colors.well);
    expect(dark.thumbColor!.resolve({}), colors.muted);
    expect(dark.trackOutlineColor!.resolve({}), isNot(Colors.transparent));
    expect(dark.trackColor!.resolve({WidgetState.selected}), colors.done);
    expect(dark.thumbColor!.resolve({WidgetState.selected}), Colors.white);
  });

  testWidgets('每日目标按小时编辑并保留原分钟精度', (tester) async {
    final gateway = TestGateway();
    (gateway.data['settings'] as Map)['goal'] = 25;
    final c = await launch(tester, gateway);
    await tester.tap(find.byTooltip('设置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('每日专注目标'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存目标'));
    await tester.pumpAndSettle();
    expect(c.state.settings.goal, 25);
    await tester.tap(find.text('每日专注目标'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '1.5');
    await tester.tap(find.text('保存目标'));
    await tester.pumpAndSettle();
    expect(c.state.settings.goal, 90);
    expect(find.text('1.5 小时'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('触感开关独立保存，移除强度调节', (tester) async {
    final gateway = TestGateway();
    final c = await launch(tester, gateway);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('计时与反馈'));
    await tester.pumpAndSettle();
    expect(find.text('触感强度'), findsNothing);
    final label = find.text('触感反馈');
    await tester.ensureVisible(label);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(c.state.settings.hapticsEnabled, isFalse);
    await c.reload();
    expect(c.state.settings.hapticsEnabled, isFalse);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(c.state.settings.hapticsEnabled, isTrue);
  });
  for (final populated in [false, true]) {
    testWidgets('统计三卡同屏、周期居中：${populated ? "有记录" : "无记录"}', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
      addTearDown(tester.view.resetPadding);
      final gateway = TestGateway();
      if (populated) {
        final now = beijingNow();
        final start = beijingEpoch(
          beijingCalendar(now.year, now.month, now.day),
        );
        (gateway.data['sessions'] as List).add({
          'id': 'layout-record',
          'taskId': 'math',
          'title': '数学',
          'color': '#087dff',
          'mode': 'down',
          'startAt': start,
          'endAt': start + 1500000,
          'durationMs': 1500000,
          'segments': [
            {'start': start, 'end': start + 1500000},
          ],
        });
      }
      await launch(tester, gateway, size: const Size(360, 800));
      await tester.tap(find.byTooltip('统计数据').last);
      await tester.pumpAndSettle();
      final viewport = tester.getRect(
        find.byKey(const PageStorageKey('stats-scroll')),
      );
      for (final key in [
        'statistics-cumulative',
        'statistics-distribution',
        'statistics-heatmap',
      ]) {
        final card = tester.getRect(find.byKey(ValueKey(key)));
        expect(card.top, greaterThanOrEqualTo(viewport.top));
        expect(card.bottom, lessThanOrEqualTo(viewport.bottom));
      }
      final distribution = tester.getRect(
        find.byKey(const ValueKey('statistics-distribution')),
      );
      final periods = tester.getRect(
        find.byKey(const ValueKey('statistics-periods')),
      );
      expect(periods.center.dx, closeTo(distribution.center.dx, .01));
      final donut = tester.getRect(
        find.byKey(const ValueKey('distribution-donut')),
      );
      expect(donut.top - periods.bottom, closeTo(10, .01));
      expect(distribution.bottom - donut.bottom, closeTo(10, .01));
      expect(donut.height, closeTo(104, .01));
      expect(find.byKey(const ValueKey('statistics-overview')), findsNothing);
      final title = tester.getRect(find.text('专注时长分布'));
      final date = tester.getRect(
        find.byKey(const ValueKey('statistics-date')),
      );
      expect(date.left, greaterThan(title.right));
      expect(date.center.dy, closeTo(title.center.dy, 1));
      expect(find.byTooltip('回到当前日期'), findsNothing);
      expect(find.text('可左右滑动查看全年，点击日期查看当天记录。'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('统计日期可翻页，计时记录和补记入口位于热力图下方', (tester) async {
    await launch(tester, TestGateway());
    await tester.tap(find.byTooltip('统计数据').last);
    await tester.pumpAndSettle();
    final date = find.byKey(const ValueKey('statistics-date'));
    final now = beijingNow();
    expect(
      find.descendant(
        of: date,
        matching: find.text('${now.year}.${now.month}.${now.day}'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('上一周期'));
    await tester.pumpAndSettle();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    expect(
      find.descendant(
        of: date,
        matching: find.text(
          '${yesterday.year}.${yesterday.month}.${yesterday.day}',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('下一周期'));
    await tester.pumpAndSettle();
    for (final period in ['周', '月', '年', '日']) {
      await tester.tap(find.text(period).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.tap(
      find.descendant(of: date, matching: find.byType(Text)).first,
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('上个月'), findsOneWidget);
    final yesterdayCell = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == dateText(yesterday, year: true),
    );
    if (yesterday.month != now.month) {
      await tester.tap(find.byTooltip('上个月'));
      await tester.pumpAndSettle();
    }
    await tester.tap(yesterdayCell);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: date,
        matching: find.text(
          '${yesterday.year}.${yesterday.month}.${yesterday.day}',
        ),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('链条统计'), findsNothing);
    final dock = find.byKey(const ValueKey('focus-bottom-navigation'));
    for (final label in ['计划', '待办', '专注', '统计数据', '设置']) {
      expect(
        find.descendant(of: dock, matching: find.byTooltip(label)),
        findsOneWidget,
      );
    }
    final heading = find.byKey(const ValueKey('focus-records-heading'));
    final heatmap = find.byKey(const ValueKey('statistics-heatmap'));
    expect(
      tester.getTopLeft(heading).dy,
      greaterThan(tester.getBottomLeft(heatmap).dy),
    );
    final add = find.byKey(const ValueKey('add-focus-record'));
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    expect(add.hitTestable(), findsOneWidget);
    expect(find.byTooltip('筛选计时记录'), findsNothing);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final endDate = find.byKey(const ValueKey('record-end-date'));
    expect(
      find.descendant(
        of: endDate,
        matching: find.text(dayKey(yesterday).replaceAll('-', '.')),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('计时记录和饼图使用同一个统计周期和有效时长', (tester) async {
    final g = TestGateway();
    final base = beijingCalendar(beijingNow().year - 1, 7, 15);
    final day = beijingCalendar(base.year, 7, base.day + 3 - base.weekday);
    void addRecord(String id, DateTime date) {
      final start = beijingEpoch(date), end = start + 120000;
      (g.data['sessions'] as List).add({
        'id': id,
        'taskId': 'math',
        'title': '数学',
        'color': '#087dff',
        'mode': 'up',
        'startAt': start,
        'endAt': end,
        'durationMs': end - start,
        'segments': [
          {'start': start, 'end': end},
        ],
      });
    }

    addRecord('day', beijingCalendar(day.year, 7, day.day - 1, 23, 59));
    addRecord('week', beijingCalendar(day.year, 7, day.day - 2, 12));
    addRecord('month', beijingCalendar(day.year, 7, 1, 12));
    addRecord('year', beijingCalendar(day.year, 6, 1, 12));
    addRecord('outside', beijingCalendar(day.year - 1, 7, 1, 12));
    final c = await launch(tester, g);
    c.openStatisticsDate(dayKey(day));
    await tester.pumpAndSettle();

    final records = ['day', 'week', 'month', 'year', 'outside'];
    final periods = find.byKey(const ValueKey('statistics-periods'));
    final dayRow = find.byKey(const ValueKey('focus-record-day'));
    expect(
      find.descendant(of: dayRow, matching: find.text('1 分钟')),
      findsOneWidget,
    );
    for (final period in FocusPeriod.values) {
      await tester.tap(
        find.descendant(of: periods, matching: find.text(period.label)),
      );
      await tester.pumpAndSettle();
      for (final (index, id) in records.indexed) {
        expect(
          find.byKey(ValueKey('focus-record-$id')),
          index <= period.index ? findsOneWidget : findsNothing,
        );
      }
      final chart = tester.widget<DistributionChart>(
        find.byType(DistributionChart),
      );
      expect(
        chart.total,
        period == FocusPeriod.day ? 60000 : 120000 * (period.index + 1),
      );
    }

    await tester.tap(find.byTooltip('上一周期'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('focus-record-outside')), findsOneWidget);
    expect(dayRow, findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('三个页面上滑时标题固定，内容在标题下方裁切', (tester) async {
    await launch(tester, TestGateway(), size: const Size(360, 600));
    final title = find.byType(PageHeader);
    final today = beijingNow();
    final date = find.descendant(
      of: title,
      matching: find.textContaining(
        '${dateText(today)} 星期${'一二三四五六日'[today.weekday - 1]}',
      ),
    );
    expect(date, findsOneWidget);
    final dateLabel = tester.widget<Text>(date);
    final weekday = (dateLabel.textSpan as TextSpan).children!.single;
    expect(dateLabel.style!.fontSize, 21);
    expect(weekday.style!.fontSize, 12);
    expect(find.descendant(of: title, matching: find.text('拾光')), findsNothing);
    final todoHeader = tester.getRect(title);
    for (final page in ['待办', '统计数据', '设置']) {
      await tester.tap(find.byTooltip(page).last);
      await tester.pumpAndSettle();
      final before = tester.getRect(title);
      expect(before, todoHeader);
      final view = page == '待办'
          ? find.byType(CustomScrollView).first
          : find.byType(SingleChildScrollView).first;
      final scrollable = find
          .descendant(of: view, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      final viewportBefore = tester.getRect(view);
      await tester.drag(view, const Offset(0, -400));
      await tester.pumpAndSettle();
      if (position.maxScrollExtent > 0) expect(position.pixels, greaterThan(0));
      final collapsed = tester.getRect(title);
      expect(collapsed.top, before.top);
      expect(collapsed.height, lessThanOrEqualTo(before.height));
      expect(tester.getRect(view).top, greaterThanOrEqualTo(collapsed.bottom));
      expect(tester.getRect(view).bottom, viewportBefore.bottom);
      expect(
        page == '待办'
            ? tester.widget<CustomScrollView>(view).clipBehavior
            : tester.widget<SingleChildScrollView>(view).clipBehavior,
        Clip.hardEdge,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byKey(const ValueKey('page-scroll-edge')), findsNothing);
      position.jumpTo(position.minScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getRect(view), viewportBefore);
      expect(tester.getRect(title), before);
      expect(tester.takeException(), isNull);
    }
  });
  for (final size in [
    const Size(320, 640),
    const Size(412, 915),
    const Size(768, 1024),
  ]) {
    testWidgets('三个主页面在 ${size.width.toInt()} 宽度没有布局溢出', (tester) async {
      await launch(tester, TestGateway(), size: size);
      expect(find.byType(TodoPage), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('today-focus'))).height,
        lessThanOrEqualTo(size.height * .32),
      );
      expect(find.byType(SelectableText), findsNothing);
      await tester.tap(find.byTooltip('统计数据').last);
      await tester.pumpAndSettle();
      expect(find.text('累计专注'), findsOneWidget);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -1600),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('计时记录'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-focus-record')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('设置').last);
      await tester.pumpAndSettle();
      expect(find.text('专注偏好'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('切页有过渡，快速切换到最后页面，同页不重复触感', (tester) async {
    final pulses = captureHaptics();
    final g = TestGateway();
    await launch(tester, g);
    await tester.tap(find.byTooltip('统计数据'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final opacity = tester
        .widgetList<Opacity>(find.byType(Opacity))
        .map((w) => w.opacity);
    expect(opacity.any((v) => v > 0 && v < 1), isTrue);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    final count = pulses.length;
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(pulses.length, count);
    expect(find.text('专注偏好'), findsOneWidget);
    await tester.tap(find.byTooltip('统计数据'));
    await tester.pumpAndSettle();
    expect(find.byType(StatsPage), findsOneWidget);
  });
  testWidgets('普通目标开关默认关闭，设置后即时控制下轮弹窗', (tester) async {
    final g = TestGateway();
    final c = await launch(tester, g);
    final option = find.text('普通计时填写目标');
    final todo = find.byTooltip('待办').last;
    final settings = find.byTooltip('设置').last;
    final start = find.byTooltip('开始数学');
    final goal = find.byKey(const ValueKey('focus-goal-input'));
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(c.state.settings.promptFocusGoal, isFalse);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(c.state.settings.promptFocusGoal, isTrue);
    await tester.tap(todo);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(goal, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cancel-focus-goal')));
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    await tester.tap(todo);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(goal, findsNothing);
    expect(c.state.active!.running, isTrue);
  });
  testWidgets('从界面开始、暂停并结束十秒内专注，确认和结果明确', (tester) async {
    final g = TestGateway();
    final c = await launch(tester, g);
    await tester.tap(find.byTooltip('专注'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    expect(c.state.active!.running, isTrue);
    await tester.tap(find.byTooltip('暂停专注').first);
    await tester.pumpAndSettle();
    expect(c.state.active!.running, isFalse);
    await tester.tap(find.text('结束并保存').first);
    await tester.pumpAndSettle();
    expect(find.text('结束这次专注？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '结束'));
    await tester.pumpAndSettle();
    expect(c.state.active, isNull);
    expect(find.text('有效专注不超过 10 秒，本次未计入统计'), findsOneWidget);
  });
  testWidgets('新建任务校验空名称和零分钟，合法输入保存到本机', (tester) async {
    final g = TestGateway();
    await launch(tester, g);
    await tester.longPress(find.text('数学').last);
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditor), findsOneWidget);
    expect(find.text('编辑当前任务'), findsOneWidget);
    expect(find.text('保存修改'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('添加学习任务'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('新建学习任务'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, '创建任务');
    final fields = find.byType(TextFormField);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('请输入任务名称'), findsOneWidget);
    await tester.enterText(fields.first, '英语听力');
    expect(find.text('25'), findsOneWidget);
    await tester.enterText(fields.last, '0');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('请输入 1–720 分钟'), findsOneWidget);
    expect(g.calls.where((n) => n == 'saveTask'), isEmpty);
    await tester.enterText(fields.last, '45');
    final toggle = find.descendant(
      of: find.byType(TaskEditor),
      matching: find.byType(Switch),
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(fields, findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('45'), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect((g.data['tasks'] as List).last['minutes'], 45);
    expect(g.calls.where((n) => n == 'saveTask').length, 1);
    expect((g.data['tasks'] as List).last['title'], '英语听力');
    expect(find.byType(TaskEditor), findsNothing);
  });
  testWidgets('深色界面和系统减少动画设置均生效', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final g = TestGateway();
    (g.data['settings'] as Map)['theme'] = 'dark';
    await launch(tester, g);
    await tester.tap(find.byTooltip('统计数据').last);
    await tester.pump();
    final context = tester.element(find.byType(StatsPage));
    expect(Theme.of(context).brightness, Brightness.dark);
    final opacity = tester
        .widgetList<Opacity>(find.byType(Opacity))
        .map((w) => w.opacity);
    expect(opacity.every((v) => v == 0 || v == 1), isTrue);
    expect(tester.takeException(), isNull);
  });
  testWidgets('有记录时累计专注、饼图和热力图依次显示', (tester) async {
    final g = TestGateway(), now = beijingNow();
    final start = beijingEpoch(
      beijingCalendar(now.year, now.month, now.day, 10),
    );
    (g.data['sessions'] as List).add({
      'id': 'one',
      'taskId': 'math',
      'title': '数学',
      'color': '#087dff',
      'mode': 'down',
      'startAt': start,
      'endAt': start + 1500000,
      'durationMs': 1500000,
      'segments': [
        {'start': start, 'end': start + 1500000},
      ],
    });
    await launch(tester, g, size: const Size(320, 720));
    await tester.tap(find.byTooltip('统计数据').last);
    await tester.pumpAndSettle();
    expect(find.text('专注趋势'), findsNothing);
    expect(
      tester.getTopLeft(find.text('累计专注')).dy,
      lessThan(tester.getTopLeft(find.text('专注时长分布')).dy),
    );
    expect(
      tester.getTopLeft(find.text('专注时长分布')).dy,
      lessThan(tester.getTopLeft(find.byType(Heatmap)).dy),
    );
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -850),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DistributionChart), findsOneWidget);
    expect(find.byType(Heatmap), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'owl_clock.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'ctdp_test_tools.dart';
import 'ctdp_ui.dart';
import 'models.dart';
import 'ui.dart';

class SettingsPage extends StatefulWidget {
  final FocusController controller;
  final VoidCallback onContinued;
  const SettingsPage({
    super.key,
    required this.controller,
    required this.onContinued,
  });
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _cardRadius = 20.0;
  static const _themes = {
    'system': (label: '跟随系统', icon: Icons.brightness_auto_outlined),
    'light': (label: '明亮', icon: Icons.light_mode_outlined),
    'dark': (label: '深色', icon: Icons.dark_mode_outlined),
  };
  FocusController get controller => widget.controller;
  bool _themePending = false;
  @override
  Widget build(BuildContext context) {
    final settings = controller.state.settings;
    return PageLayout(
      storageKey: const PageStorageKey('settings-scroll'),
      header: const PageHeader(title: '设置'),
      children: [
        settingsGroupLabel(context, '专注偏好'),
        Surface(
          radius: _cardRadius,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 1),
          child: Column(
            children: [
              _row(
                context,
                Icons.flag_outlined,
                '每日专注目标',
                '用于待办页的今日进度',
                value: '${goalHoursText(settings.goal)} 小时',
                onTap: () => _goal(context),
              ),
              _row(
                context,
                Icons.edit_note_rounded,
                '普通计时填写目标',
                '开启后，开始前显示目标输入框',
                toggled: settings.promptFocusGoal,
                onTap: () => controller.command('setting', {
                  'key': 'promptFocusGoal',
                  'value': !settings.promptFocusGoal,
                }),
              ),
              _row(
                context,
                Icons.dark_mode_outlined,
                '外观主题',
                '明亮、深色，或跟随系统',
                value: _themes[settings.theme]?.label,
                onTap: () => _theme(context),
              ),
              _row(
                context,
                Icons.tune_rounded,
                '计时与反馈',
                '屏幕显示、完成提醒与触感反馈',
                border: false,
                onTap: () => Navigator.push(
                  context,
                  CupertinoPageRoute<void>(
                    builder: (_) => _TimerPreferences(controller: controller),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        settingsGroupLabel(context, '专注协议'),
        Surface(
          radius: _cardRadius,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 1),
          child: _row(
            context,
            Icons.link_rounded,
            'CTDP 链式专注',
            '预约启动、承诺与判例',
            value: controller.state.ctdp.enabled ? '已开启' : '未开启',
            border: false,
            onTap: () => openProtocol(
              context,
              controller,
              onContinued: widget.onContinued,
            ),
          ),
        ),
        const SizedBox(height: 20),
        settingsGroupLabel(context, '数据与备份'),
        Surface(
          radius: _cardRadius,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 1),
          child: Column(
            children: [
              _row(
                context,
                Icons.download_rounded,
                '导出备份',
                '保存任务、已完成记录与偏好设置',
                onTap: () => controller.export('json'),
              ),
              _row(
                context,
                Icons.upload_rounded,
                '恢复备份',
                '从拾光 JSON 备份恢复本机数据',
                danger: true,
                onTap: () => _restore(context),
              ),
              _row(
                context,
                Icons.description_outlined,
                '导出专注记录',
                'CSV 格式，方便用表格查看与分析',
                border: false,
                onTap: () => controller.export('csv'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Surface(
          radius: _cardRadius,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 1),
          child: _row(
            context,
            Icons.info_outline_rounded,
            '关于软件',
            '隐私、使用帮助与数据管理',
            border: false,
            onTap: () => Navigator.push(
              context,
              CupertinoPageRoute<void>(
                builder: (_) => _AboutPage(controller: controller),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    String title,
    String copy, {
    String? value,
    bool? toggled,
    bool border = true,
    bool danger = false,
    required VoidCallback onTap,
  }) => settingsRow(
    context,
    icon,
    title,
    copy,
    compact: true,
    value: value,
    toggled: toggled,
    border: border,
    danger: danger,
    onTap: controller.busy ? null : onTap,
  );

  Future<void> _goal(BuildContext context) => showInputSheet<void>(
    context: context,
    builder: (_) => GoalEditor(controller: controller),
  );
  Widget _themeCard(BuildContext context, String mode) {
    final p = AppColors.of(context);
    final option = _themes[mode]!;
    final selected = controller.state.settings.theme == mode;
    return Material(
      key: ValueKey('theme-option-$mode'),
      color: selected ? p.ink : p.well,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: selected,
        selectedColor: p.card,
        textColor: p.ink,
        iconColor: p.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        minLeadingWidth: 20,
        horizontalTitleGap: 12,
        leading: Icon(option.icon, size: 20),
        title: Text(option.label),
        titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        trailing: selected ? const Icon(Icons.check_rounded, size: 21) : null,
        onTap: () {
          if (ModalRoute.isCurrentOf(context) == true) {
            Navigator.pop(context, mode);
          }
        },
      ),
    );
  }

  Future<void> _theme(BuildContext context) async {
    if (_themePending || controller.busy) return;
    _themePending = true;
    try {
      final navigator = Navigator.of(context);
      final route = ModalBottomSheetRoute<String>(
        isScrollControlled: false,
        capturedThemes: InheritedTheme.capture(
          from: context,
          to: navigator.context,
        ),
        sheetAnimationStyle: focusModalStyle(context).copyWith(
          reverseDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 120),
        ),
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                const SectionTitle('外观主题', spacing: 6),
                for (final mode in _themes.keys) _themeCard(ctx, mode),
              ],
            ),
          ),
        ),
      );
      final value = await navigator.push(route);
      // Start the theme fade after the outgoing sheet leaves the overlay.
      await route.completed;
      if (context.mounted &&
          value != null &&
          value != controller.state.settings.theme)
        await controller.command('setting', {'key': 'theme', 'value': value});
    } finally {
      _themePending = false;
    }
  }

  Future<void> _restore(BuildContext context) async {
    if (controller.state.active != null) {
      controller.message('请先结束当前专注，再恢复备份');
      return;
    }
    if (await confirmAction(
      context,
      title: '恢复备份',
      copy: '恢复将替换当前设备上的任务、专注记录和设置。建议先导出一份现有备份。',
      confirm: '选择备份文件',
    ))
      await controller.importBackup();
  }
}

const _appVersion = '2.4';

AppBar _settingsBar(BuildContext context, String title) {
  final colors = AppColors.of(context);
  return AppBar(
    backgroundColor: colors.background,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: true,
    leadingWidth: 72,
    leading: Center(
      child: HeaderAction(
        icon: Icons.chevron_left_rounded,
        label: '返回',
        onTap: () => Navigator.pop(context),
      ),
    ),
    title: Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: colors.ink,
      ),
    ),
  );
}

class _TimerPreferences extends StatelessWidget {
  const _TimerPreferences({required this.controller});
  final FocusController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _settingsBar(context, '计时与反馈'),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final s = controller.state.settings;
          Widget toggle(
            String key,
            bool value,
            IconData icon,
            String name,
            String detail, {
            bool last = false,
          }) => settingsRow(
            context,
            icon,
            name,
            detail,
            border: !last,
            toggled: value,
            onTap: controller.busy
                ? null
                : () => controller.command('setting', {
                    'key': key,
                    'value': !value,
                  }),
          );
          Widget group(List<Widget> rows) => Surface(
            radius: 20,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: rows),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              settingsGroupLabel(context, '屏幕显示'),
              group([
                toggle(
                  'oled',
                  s.oled,
                  Icons.brightness_2_outlined,
                  'OLED 纯黑模式',
                  '沉浸计时时使用纯黑背景',
                ),
                toggle(
                  'keepAwake',
                  s.keepAwake,
                  Icons.wb_sunny_outlined,
                  '屏幕常亮',
                  '仅在前台专注计时期间保持亮屏',
                  last: true,
                ),
              ]),
              const SizedBox(height: 20),
              settingsGroupLabel(context, '提醒与触感'),
              group([
                toggle(
                  'sound',
                  s.sound,
                  Icons.notifications_none_rounded,
                  '完成提醒',
                  '倒计时结束时响铃与振动',
                ),
                toggle(
                  'hapticsEnabled',
                  s.hapticsEnabled,
                  Icons.vibration_rounded,
                  '触感反馈',
                  '点按和选择时轻振',
                  last: true,
                ),
              ]),
            ],
          );
        },
      ),
    ),
  );
}

class _AboutPage extends StatelessWidget {
  const _AboutPage({required this.controller});
  final FocusController controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final gap = (MediaQuery.sizeOf(context).height * .07).clamp(24.0, 64.0);
    return Scaffold(
      appBar: _settingsBar(context, '关于软件'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, gap, 24, 32),
          child: Column(
            children: [
              const OwlClock(),
              const SizedBox(height: 14),
              const Text(
                '拾光极简',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              Tooltip(
                message: '长按复制版本信息',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: '拾光极简 $_appVersion'),
                    );
                    if (context.mounted) controller.message('版本信息已复制');
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 7,
                    ),
                    child: Text(
                      _appVersion,
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                  ),
                ),
              ),
              SizedBox(height: gap),
              Material(
                color: colors.card,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _item(
                      context,
                      '使用帮助',
                      () => showAbout(context, controller: controller),
                    ),
                    _item(context, '隐私与存储', () => _privacy(context)),
                    _item(
                      context,
                      '更新日志',
                      () => _info(context, '更新日志', [
                        '底部导航\n选中图标从线框变为实心，轻微上浮后回弹。快速切换时动作连续，点击范围保持不变。',
                        '触感反馈\n选择、保存和删除使用不同的短振。设置中保留独立开关，移除强度调节。双击年度趋势图的月份摘要，可让所选月份回到视野中央。',
                        '计划与专注\n按日、周、月设置时长目标，用待办组成长期项目。点时钟数字切换进度，轻触空白处显示控制按钮。',
                        '任务与标题栏\n从时钟的任务列表编辑当前任务。向上滚动时，标题栏随手势收起。',
                        '外观与设置\n新增猫头鹰图标，将使用帮助、隐私和数据管理集中到关于软件。',
                      ]),
                    ),
                    _item(
                      context,
                      '开源许可',
                      () => showLicensePage(
                        context: context,
                        applicationName: '拾光极简',
                        applicationVersion: _appVersion,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  backgroundColor: colors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  foregroundColor: colors.dangerInk,
                ),
                onPressed: () => _reset(context),
                child: const Text('清空全部数据'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, String title, VoidCallback onTap) =>
      ListTile(
        minTileHeight: 52,
        contentPadding: const EdgeInsets.only(left: 20, right: 14),
        title: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: AppColors.of(context).ink,
        ),
        onTap: onTap,
      );

  Future<void> _reset(BuildContext context) async {
    if (controller.state.active != null) {
      controller.message('请先结束当前专注，再清空数据');
      return;
    }
    if (await confirmAction(
      context,
      title: '清空全部数据？',
      copy: '本机任务、专注记录和偏好将被永久删除，无法撤销。请先导出备份。重置后会恢复三个初始示例任务。',
      confirm: '清空全部数据',
      danger: true,
    )) {
      if (await controller.command('reset')) controller.message('已重置全部数据');
    }
  }

  Future<void> _privacy(BuildContext context) => _info(context, '隐私与存储', [
    '拾光不申请网络权限，不收集或上传你的任务与学习记录。',
    '任务、偏好和专注记录保存在应用私有存储中。卸载或清除应用数据会移除这些信息，建议定期导出 JSON 备份。',
    '通知权限用于后台计时与完成提醒；导入导出通过系统文件选择器完成，不需要读取全部文件的权限。',
    '本机学习数据  ${(controller.state.dataBytes / 1024).toStringAsFixed(1)} KB\n计划 ${controller.state.plans.length} 个，待办 ${controller.state.tasks.length} 个，专注记录 ${controller.state.sessions.length} 条。\n按本机保存的 JSON 内容计算。',
  ]);
}

class GoalEditor extends StatefulWidget {
  final FocusController controller;
  const GoalEditor({super.key, required this.controller});
  @override
  State<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<GoalEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController goal;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    goal = TextEditingController(
      text: goalHoursText(widget.controller.state.settings.goal),
    );
  }

  @override
  void dispose() {
    goal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
    child: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('每日专注目标'),
            const Text('每日目标（小时）', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextFormField(
              controller: goal,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: const InputDecoration(
                suffixText: '小时',
                helperText: '支持小数，例如 1.5 小时',
              ),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                return n == null ||
                        !n.isFinite ||
                        n <= 0 ||
                        n > 24 ||
                        (n * 60).round() < 5
                    ? '请输入 0.0833–24 小时'
                    : null;
              },
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      setState(() => saving = true);
                      final ok = await widget.controller.command('setting', {
                        'key': 'goal',
                        'value': (double.parse(goal.text) * 60).round(),
                      });
                      if (!context.mounted) return;
                      if (ok)
                        Navigator.pop(context);
                      else
                        setState(() => saving = false);
                    },
              child: const Text('保存目标'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showAbout(
  BuildContext context, {
  FocusController? controller,
}) => _info(context, '使用帮助', [
  '计划与待办\n时长目标自动汇总关联待办在本周期内已保存的专注记录。长期项目和待办共用完成状态。点击计划可编辑或删除。',
  '沉浸计时\n点击底栏中间的时钟进入专注页。点雨云或数字切换显示，点音符开关完成提醒，点空白处显示底栏与结束按钮。正计时进度按本轮时长与每日目标的比例显示。',
  '后台与锁屏\n开始计时后会显示常驻通知，可以暂停、继续或结束。允许通知以接收完成提醒。系统限制后台运行时，请在手机设置中允许拾光后台活动。',
  '计时与统计\n新计时有效专注超过 10 秒才生成记录，暂停时间不累计。倒计时结束按设定时长保存，正计时单次最多记录 24 小时。跨日专注按实际区间分配，累计次数只计一次。日均为首次专注日至今的总时长除以自然日数，包含未专注日。',
  '触感反馈\n触感由拾光内的开关独立控制，开启时会立即尝试轻振一次，不会因系统触感关闭而主动跳过。系统全部禁振、勿扰、省电或厂商限制仍可能阻止反馈。完成提醒单独控制。',
  '热力图\n展示所选周期所在年份。颜色依次表示无专注、不足 1 小时、1 至不足 3 小时、3 至不足 6 小时、6 至不足 8 小时和 8 小时及以上。左右滑动查看，点击日期进入当日统计。',
  '数据与恢复\n直接覆盖升级会保留任务、记录和偏好。卸载前请导出备份。JSON 备份不包含正在进行的专注，恢复会替换本机数据。设备重启后，计时暂停在最近的检查点，关机时间不计入；检查点间隔约 30 秒。',
], testController: controller);
Future<void> _info(
  BuildContext context,
  String title,
  List<String> paragraphs, {
  FocusController? testController,
}) => showModalBottomSheet<void>(
  context: context,
  sheetAnimationStyle: focusModalStyle(context),
  isScrollControlled: true,
  useSafeArea: true,
  builder: (ctx) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * .8,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (testController == null)
              SectionTitle(title)
            else
              HiddenCtdpTestSwitch(title: title, controller: testController),
            for (final paragraph in paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(
                  paragraph,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.95,
                    color: AppColors.of(ctx).muted,
                  ),
                ),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('知道了'),
            ),
          ],
        ),
      ),
    ),
  ),
);

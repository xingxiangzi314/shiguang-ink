import 'package:flutter/material.dart';

import 'controller.dart';
import 'motion.dart';
import 'ctdp_models.dart';
import 'ctdp_test_editor.dart';
import 'ctdp_timeline.dart';
import 'models.dart';
import 'ui.dart';

Future<void> openCtdpTestTools(BuildContext context, FocusController c) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => CtdpTestToolsPage(controller: c)),
    );

class HiddenCtdpTestSwitch extends StatefulWidget {
  final String title;
  final FocusController controller;
  const HiddenCtdpTestSwitch({
    super.key,
    required this.title,
    required this.controller,
  });
  @override
  State<HiddenCtdpTestSwitch> createState() => _HiddenCtdpTestSwitchState();
}

class _HiddenCtdpTestSwitchState extends State<HiddenCtdpTestSwitch> {
  int taps = 0;
  DateTime? lastTap;
  bool unlocked = false;
  void tapVersion() {
    final now = DateTime.now();
    if (lastTap == null || now.difference(lastTap!).inMilliseconds > 2000)
      taps = 0;
    lastTap = now;
    if (++taps >= 7) setState(() => unlocked = true);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final c = widget.controller, p = AppColors.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const ValueKey('about-version'),
            onTap: tapVersion,
            behavior: HitTestBehavior.opaque,
            child: SectionTitle(widget.title),
          ),
          if (unlocked) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.well,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.science_outlined, size: 21, color: p.blue),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'CTDP 测试编辑',
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                      Switch(
                        key: const ValueKey('ctdp-test-mode'),
                        value: c.state.ctdp.testMode,
                        onChanged: c.busy
                            ? null
                            : (v) => c.command('ctdpTestMode', {'enabled': v}),
                      ),
                    ],
                  ),
                  Text(
                    '开启后可编辑或删除当前链、归档链、成功节点、日志和判例。',
                    style: TextStyle(fontSize: 11, color: p.muted, height: 1.7),
                  ),
                  if (c.state.ctdp.testMode)
                    TextButton(
                      key: const ValueKey('about-open-test-tools'),
                      onPressed: () => openCtdpTestTools(context, c),
                      child: Text(
                        '打开测试编辑',
                        style: TextStyle(fontSize: 12, color: p.blue),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class CtdpTestToolsPage extends StatefulWidget {
  final FocusController controller;
  const CtdpTestToolsPage({super.key, required this.controller});
  @override
  State<CtdpTestToolsPage> createState() => _CtdpTestToolsPageState();
}

class _CtdpTestToolsPageState extends State<CtdpTestToolsPage> {
  int tab = 0;
  FocusController get c => widget.controller;
  bool get locked =>
      c.busy || c.state.active != null || c.state.ctdp.hasObligation;
  String kindName(String kind) => kind == 'main' ? '专注链' : '预约链';
  static const actions = {
    'focusInterruption': '暂停／结束通用',
    'reservationMissed': '预约超时',
    'reservationCancel': '取消预约',
  };
  Future<void> edit(Json item, bool rule, {bool current = false}) async {
    if (locked) return;
    await showInputDialog<void>(
      context: context,
      builder: (_) => CtdpTestEditDialog(
        controller: c,
        item: item,
        rule: rule,
        current: current,
      ),
    );
  }

  Future<void> delete(Json item, bool rule) async {
    if (locked) return;
    if (await confirmAction(
      context,
      title: rule ? '删除这条判例？' : '删除这条链？',
      copy: rule
          ? '移除这条判例，已记录的学习时长保留。'
          : '移除这条链的节点、判例和链条标记，实际学习记录与时长保留。当前链删除后从 0 重新开始。',
      confirm: '删除',
      danger: true,
    )) {
      await c.command(rule ? 'ctdpTestDeleteRule' : 'ctdpTestDeleteChain', {
        'id': item['id'],
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final data = c.state.ctdp, p = AppColors.of(context);
      final chains = <Json>[
        {
          'id': data.mainId,
          'kind': 'main',
          'count': data.mainCount,
          'best': data.mainBest,
          'current': true,
        },
        {
          'id': data.auxId,
          'kind': 'aux',
          'count': data.auxCount,
          'best': data.auxBest,
          'current': true,
        },
        for (final h in data.history.reversed) {...h, 'current': false},
      ];
      return Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          maintainBottomViewPadding: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 20, 2),
                child: PageHeader(
                  title: '测试编辑',
                  leading: HeaderAction(
                    label: '返回',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  action: Switch(
                    key: const ValueKey('test-tools-switch'),
                    value: data.testMode,
                    onChanged: c.busy
                        ? null
                        : (v) async {
                            if (await c.command('ctdpTestMode', {
                                  'enabled': v,
                                }) &&
                                mounted &&
                                !v)
                              Navigator.pop(context);
                          },
                  ),
                ),
              ),
              if (!data.testMode)
                const Expanded(child: Center(child: Text('测试编辑已关闭')))
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ChoiceBar<int>(
                    values: const [0, 1, 2],
                    selected: tab,
                    label: (v) => const ['判例', '链条', '时间线'][v],
                    compact: true,
                    verticalPadding: 9,
                    onChanged: (v) => setState(() => tab = v),
                  ),
                ),
                const SizedBox(height: 12),
                ExpandedPane(
                  child: ListView(
                    key: ValueKey('ctdp-test-page-$tab'),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      Text(
                        locked ? '当前有计时或待处理事项，结束后可编辑。' : '测试修改会直接生效，学习时长保留。',
                        style: TextStyle(
                          color: p.muted,
                          fontSize: 12,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (tab == 2) ProtocolTimeline(data: data, controller: c),
                      if (tab == 0 && data.precedents.isEmpty)
                        const Surface(
                          child: EmptyHint('暂无判例', '正常专注中建立的判例会显示在这里。'),
                        ),
                      if (tab == 0)
                        for (final rule in data.precedents.reversed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Surface(
                              padding: const EdgeInsets.all(17),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          rule['label'] as String,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        key: ValueKey(
                                          'test-edit-rule-${rule['id']}',
                                        ),
                                        tooltip: '编辑判例',
                                        onPressed: locked
                                            ? null
                                            : () => edit(rule, true),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 19,
                                          color: p.blue,
                                        ),
                                      ),
                                      IconButton(
                                        key: ValueKey(
                                          'test-delete-rule-${rule['id']}',
                                        ),
                                        tooltip: '删除判例',
                                        onPressed: locked
                                            ? null
                                            : () => delete(rule, true),
                                        color: p.dangerInk,
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${kindName(rule['chainKind'] as String)} · ${actions[protocolRuleAction(rule['chainKind'] as String, rule['action'] as String)]} · ${rule['chainId'] == data.mainId || rule['chainId'] == data.auxId ? '当前链' : '归档链'}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: p.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 9),
                                  Text(
                                    rule['scope'] as String,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.8,
                                      color: p.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      if (tab == 1)
                        for (final chain in chains)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Surface(
                              padding: const EdgeInsets.all(17),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          kindName(chain['kind'] as String),
                                          style: const TextStyle(fontSize: 16),
                                        ),
                                      ),
                                      Text(
                                        chain['current'] == true
                                            ? '当前链'
                                            : '已归档',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: p.muted,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton(
                                        key: ValueKey(
                                          'test-edit-chain-${chain['id']}',
                                        ),
                                        tooltip: '调整链条',
                                        onPressed: locked
                                            ? null
                                            : () => edit(
                                                chain,
                                                false,
                                                current:
                                                    chain['current'] == true,
                                              ),
                                        icon: Icon(
                                          Icons.tune_rounded,
                                          size: 19,
                                          color: p.blue,
                                        ),
                                      ),
                                      IconButton(
                                        key: ValueKey(
                                          'test-delete-chain-${chain['id']}',
                                        ),
                                        tooltip: '删除链条',
                                        onPressed: locked
                                            ? null
                                            : () => delete(chain, false),
                                        color: p.dangerInk,
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '#${chain['count']}',
                                    style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    chain['current'] == true
                                        ? '历史最长 ${chain['best']}'
                                        : chain['reason'] as String? ?? '',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.muted,
                                      height: 1.7,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

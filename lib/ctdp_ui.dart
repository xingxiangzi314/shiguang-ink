import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'ctdp_history_page.dart';
import 'ctdp_test_tools.dart';
import 'ctdp_task_result.dart';
import 'models.dart';
import 'haptics.dart';
import 'ui.dart';

Text protocolButtonText(BuildContext context, String text, {Color? color}) =>
    Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: color ?? Colors.white,
      ),
    );

Future<void> showProtocolReview(BuildContext context, FocusController c) async {
  if (c.state.ctdp.pending == null) return;
  final canWithdraw = c.state.canWithdrawInterruption;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !canWithdraw,
    enableDrag: !canWithdraw,
    builder: (_) => ProtocolReviewSheet(controller: c),
  );
}

Future<void> openProtocol(
  BuildContext context,
  FocusController c, {
  VoidCallback? onContinued,
}) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => ProtocolPage(controller: c, onContinued: onContinued),
  ),
);

class CtdpCard extends StatelessWidget {
  final FocusController controller;
  final VoidCallback onStart;
  const CtdpCard({super.key, required this.controller, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final state = controller.state, c = state.ctdp, p = AppColors.of(context);
    final pending = c.pending, reservation = c.reservation;
    return Surface(
      key: const ValueKey('ctdp-summary'),
      padding: const EdgeInsets.fromLTRB(18, 5, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, size: 19, color: p.blue),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'CTDP · 链式专注',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                key: const ValueKey('ctdp-details'),
                onPressed: () => openProtocol(context, controller),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 30),
                ),
                child: Text(
                  '规则与历史 ›',
                  style: TextStyle(fontSize: 12, color: p.blue),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                child: _chain(context, '专注链', c.mainCount, c.mainBest, 'main'),
              ),
              if (!c.reservationEnabled &&
                  state.active == null &&
                  pending == null)
                Expanded(
                  child: Text(
                    '每轮 ${c.focusMinutes} 分钟 · ${c.focusMode == 'up' ? '正计时' : '倒计时'}\n直接开始，无需预约',
                    style: TextStyle(color: p.muted, fontSize: 11, height: 1.6),
                  ),
                ),
              if (c.reservationEnabled) ...[
                Container(width: 1, height: 32, color: p.line),
                const SizedBox(width: 20),
                Expanded(
                  child: _chain(context, '预约链', c.auxCount, c.auxBest, 'aux'),
                ),
              ],
            ],
          ),
          if (c.reservationEnabled || pending != null || state.active != null)
            const SizedBox(height: 13),
          if (pending != null) ...[
            Text(
              pending['type'] == 'completion'
                  ? '本轮时长已保存，确认约定后再入链。'
                  : state.canWithdrawInterruption
                  ? '还未确认中断，可以反悔并继续本轮。'
                  : '这次中断尚未判定，处理后才能继续。',
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
            const SizedBox(height: 11),
            FilledButton(
              key: const ValueKey('ctdp-review'),
              onPressed: controller.busy
                  ? null
                  : () => showProtocolReview(context, controller),
              child: protocolButtonText(
                context,
                pending['type'] == 'completion'
                    ? '确认本轮专注'
                    : state.canWithdrawInterruption
                    ? '处理本次中断'
                    : '处理待判定事项',
              ),
            ),
          ] else if (reservation != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: p.blueSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, color: p.blue, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '预约启动 · ${reservation['title']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: p.blue),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reservation['status'] == 'exceptionAllowed'
                              ? '已应用判例，开始后记预约节点'
                              : '${timeText(number(reservation['deadlineAt']))} 前开始，可提前启动',
                          style: TextStyle(fontSize: 10, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  if (reservation['status'] == 'waiting')
                    Text(
                      clockText(
                        state.reservationRemainingMs,
                        countdown: true,
                      ).substring(3),
                      key: const ValueKey('ctdp-reservation-clock'),
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w600,
                        color: p.blue,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    key: const ValueKey('ctdp-cancel-reservation'),
                    onPressed: controller.busy
                        ? null
                        : () async {
                            if (await controller.command(
                                  'ctdpCancelReservation',
                                ) &&
                                context.mounted)
                              await showProtocolReview(context, controller);
                          },
                    child: Text(
                      '取消预约',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const ValueKey('ctdp-start-reserved'),
                    onPressed: controller.busy ? null : onStart,
                    child: protocolButtonText(context, '现在开始'),
                  ),
                ),
              ],
            ),
          ] else if (state.active != null)
            Text(
              state.active!.running
                  ? '本轮约定 ${c.focusMinutes} 分钟 · 暂停或提前结束需判定'
                  : '已按判例允许暂停 · 点击时钟继续本轮',
              style: TextStyle(fontSize: 10, color: p.muted),
            )
          else if (c.reservationEnabled)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '每轮 ${c.focusMinutes} 分钟 · ${c.focusMode == 'up' ? '正计时' : '倒计时'}\n${c.reservationEnabled ? '预约 ${c.reservationMinutes} 分钟内启动' : '直接开始，无需预约'}',
                    style: TextStyle(fontSize: 10, color: p.muted, height: 1.7),
                  ),
                ),
                if (c.reservationEnabled)
                  FilledButton.tonalIcon(
                    key: const ValueKey('ctdp-reserve'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.blueSoft,
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: controller.busy || state.selected == null
                        ? null
                        : () => controller.command('ctdpReserve', {
                            'id': state.selected!.id,
                          }),
                    icon: Icon(Icons.schedule_rounded, size: 17, color: p.blue),
                    label: protocolButtonText(context, '预约开始', color: p.blue),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _chain(
    BuildContext context,
    String label,
    int count,
    int best,
    String kind,
  ) {
    final p = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '#$count',
              key: ValueKey('ctdp-$kind-count'),
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                height: 1.1,
                color: p.ink,
              ),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                '最长 $best',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: p.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class ProtocolReviewSheet extends StatefulWidget {
  final FocusController controller;
  const ProtocolReviewSheet({super.key, required this.controller});
  @override
  State<ProtocolReviewSheet> createState() => _ProtocolReviewSheetState();
}

class _ProtocolReviewSheetState extends State<ProtocolReviewSheet> {
  final label = TextEditingController(),
      scope = TextEditingController(),
      reason = TextEditingController(),
      completedWork = TextEditingController(),
      incompleteReason = TextEditingController();
  bool? taskCompleted;
  bool breaking = false;
  bool withdrawing = false, allowClose = false;
  String selected = '', error = '';
  @override
  void dispose() {
    label.dispose();
    scope.dispose();
    reason.dispose();
    completedWork.dispose();
    incompleteReason.dispose();
    super.dispose();
  }

  Future<void> submit(bool completion) async {
    final c = widget.controller;
    final pending = c.state.ctdp.pending;
    final reporting =
        completion ||
        (pending?['chainKind'] == 'main' &&
            (pending!.containsKey('recordId') ||
                breaking ||
                pending['action'] == 'finish'));
    if (reporting &&
        (taskCompleted == null ||
            (taskCompleted == false &&
                (completedWork.text.trim().isEmpty ||
                    incompleteReason.text.trim().isEmpty)))) {
      setState(
        () => error = taskCompleted == null ? '请选择预设任务是否完成' : '请填写实际完成内容和未完成原因',
      );
      return;
    }
    if (!completion &&
        (breaking
            ? reason.text.trim().isEmpty
            : selected.isEmpty &&
                  (label.text.trim().isEmpty || scope.text.trim().isEmpty))) {
      setState(() => error = breaking ? '请说明本次断链的原因' : '请填写判例名称与具体适用条件');
      return;
    }
    final ok = await c.command(
      completion ? 'ctdpConfirm' : 'ctdpResolve',
      completion
          ? taskReport
          : {
              if (reporting) ...taskReport,
              'decision': breaking ? 'break' : 'allow',
              if (breaking) 'reason': reason.text.trim(),
              if (!breaking && selected.isNotEmpty) 'precedentId': selected,
              if (!breaking && selected.isEmpty) 'label': label.text.trim(),
              if (!breaking && selected.isEmpty) 'scope': scope.text.trim(),
            },
    );
    if (!mounted) return;
    if (ok)
      Navigator.pop(context);
    else
      setState(() => error = '未能保存判定，请检查输入后重试');
  }

  Json get taskReport => {
    'taskCompleted': taskCompleted,
    if (taskCompleted == false) 'completedWork': completedWork.text.trim(),
    if (taskCompleted == false)
      'incompleteReason': incompleteReason.text.trim(),
  };

  Widget taskForm() => TaskResultForm(
    completed: taskCompleted,
    work: completedWork,
    reason: incompleteReason,
    enabled: !widget.controller.busy,
    onChanged: (v) => setState(() {
      taskCompleted = v;
      error = '';
    }),
  );

  Future<void> withdraw() async {
    final c = widget.controller;
    if (withdrawing || c.busy) return;
    setState(() => withdrawing = true);
    final ok = await c.command('ctdpWithdraw');
    if (!mounted) return;
    if (ok) {
      setState(() => allowClose = true);
      Navigator.pop(context);
    } else {
      setState(() {
        withdrawing = false;
        error = '未能恢复计时，请重试。当前判定尚未撤回。';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final c = widget.controller,
          data = c.state.ctdp,
          pending = data.pending,
          p = AppColors.of(context);
      if (pending == null) return const SizedBox(height: 1);
      final canWithdraw = c.state.canWithdrawInterruption;
      final completion = pending['type'] == 'completion',
          main = pending['chainKind'] == 'main';
      final matching = data.rules(
        main ? 'main' : 'aux',
        pending['action'] as String?,
      );
      final saveDecision = FilledButton(
        key: const ValueKey('ctdp-save-decision'),
        style: FilledButton.styleFrom(
          backgroundColor: breaking ? p.coral : null,
          minimumSize: canWithdraw ? const Size(0, 48) : null,
          padding: canWithdraw
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 12)
              : null,
        ),
        onPressed: c.busy ? null : () => submit(false),
        child: protocolButtonText(
          context,
          breaking
              ? '归档并结束本链'
              : selected.isEmpty
              ? '保存判例并允许'
              : '按此判例允许',
          color: breaking ? p.coralInk : null,
        ),
      );
      return PopScope<void>(
        canPop: !canWithdraw || allowClose,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && canWithdraw) withdraw();
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              20,
              24,
              MediaQuery.viewInsetsOf(context).bottom + 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.blueSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        completion
                            ? Icons.task_alt_rounded
                            : Icons.balance_rounded,
                        size: 22,
                        color: p.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        completion
                            ? '确认本轮专注'
                            : main
                            ? '本轮中断判定'
                            : '预约判定',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('ctdp-close-review'),
                      tooltip: canWithdraw ? '继续计时' : '稍后处理协议',
                      onPressed: c.busy
                          ? null
                          : canWithdraw
                          ? withdraw
                          : () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: p.muted, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  pending['goal'] as String? ?? '处理本次约定',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                if (completion) ...[
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: p.blueSoft,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '有效专注',
                                style: TextStyle(fontSize: 11, color: p.muted),
                              ),
                              const SizedBox(height: 6),
                              HoursMinutesText(
                                milliseconds: number(pending['durationMs']),
                                numberSize: 30,
                                alignment: Alignment.centerLeft,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '#${data.mainCount} → #${data.mainCount + 1}',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w600,
                            color: p.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 23),
                  taskForm(),
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error,
                        style: TextStyle(fontSize: 12, color: p.coralInk),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const ValueKey('ctdp-confirm-completion'),
                    onPressed: c.busy ? null : () => submit(true),
                    child: protocolButtonText(
                      context,
                      '确认守约并保存 · #${data.mainCount + 1}',
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    key: const ValueKey('ctdp-report-interruption'),
                    onPressed: c.busy
                        ? null
                        : () => c.command('ctdpInterrupt', {
                            'action': 'completion',
                          }),
                    child: Text(
                      '有中断，需要判定',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ),
                ] else ...[
                  if (main &&
                      (pending.containsKey('recordId') ||
                          breaking ||
                          pending['action'] == 'finish')) ...[
                    taskForm(),
                    const SizedBox(height: 20),
                  ],
                  if (!canWithdraw) ...[
                    Text(
                      main
                          ? '计时已暂停。选择已有判例，或明确这次情况以后如何处理。'
                          : '预约没有完成启动承诺，请按预约链的规则处理。',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.muted,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  ChoiceBar<bool>(
                    values: const [false, true],
                    selected: breaking,
                    label: (value) => value ? '认定断链' : '允许 · 下必为例',
                    compact: true,
                    onChanged: c.busy
                        ? null
                        : (value) => setState(() {
                            breaking = value;
                            error = '';
                          }),
                  ),
                  const SizedBox(height: 18),
                  if (breaking) ...[
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: p.coral,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        '${main ? '专注链' : '预约链'} #${main ? data.mainCount : data.auxCount} 将归档，当前计数从 0 开始。\n已学习的时长和历史记录保留。',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.coralInk,
                          height: 1.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('ctdp-break-reason'),
                      controller: reason,
                      enabled: !c.busy,
                      maxLength: 160,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: '断链原因'),
                    ),
                  ] else ...[
                    if (matching.isNotEmpty) ...[
                      Text(
                        '适用判例',
                        style: TextStyle(fontSize: 11, color: p.muted),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final item in matching)
                            ChoiceChip(
                              label: Text(
                                item['label'] as String,
                                style: const TextStyle(fontSize: 11),
                              ),
                              selected: selected == item['id'],
                              onSelected: c.busy
                                  ? null
                                  : (changed) {
                                      if (!changed) return;
                                      AppHaptics.selection();
                                      setState(
                                        () => selected = item['id'] as String,
                                      );
                                    },
                            ),
                          ChoiceChip(
                            label: const Text(
                              '新增判例',
                              style: TextStyle(fontSize: 11),
                            ),
                            selected: selected.isEmpty,
                            onSelected: c.busy
                                ? null
                                : (changed) {
                                    if (!changed) return;
                                    AppHaptics.selection();
                                    setState(() => selected = '');
                                  },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (selected.isEmpty) ...[
                      Text(
                        '判例名称',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('ctdp-precedent-label'),
                        controller: label,
                        enabled: !c.busy,
                        maxLength: 40,
                        decoration: const InputDecoration(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '具体适用条件',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('ctdp-precedent-scope'),
                        controller: scope,
                        enabled: !c.busy,
                        minLines: 2,
                        maxLines: 3,
                        maxLength: 160,
                        decoration: const InputDecoration(),
                      ),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: p.well,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          matching.firstWhere(
                                (r) => r['id'] == selected,
                              )['scope']
                              as String,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.6,
                            color: p.ink,
                          ),
                        ),
                      ),
                    Text(
                      '本链后续遇到相同条件，都按这个判例允许。',
                      style: TextStyle(
                        fontSize: 11,
                        color: p.blue,
                        height: 1.7,
                      ),
                    ),
                    if (pending['action'] == 'finish')
                      Text(
                        '允许提前结束会保留链条，未达约定时长不增加成功节点。',
                        style: TextStyle(
                          fontSize: 11,
                          color: p.muted,
                          height: 1.7,
                        ),
                      ),
                    if (pending['action'] == 'reservationMissed')
                      Text(
                        '允许后保留本次预约，正式开始后才增加预约节点。',
                        style: TextStyle(
                          fontSize: 11,
                          color: p.muted,
                          height: 1.7,
                        ),
                      ),
                  ],
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error,
                        style: TextStyle(fontSize: 12, color: p.coralInk),
                      ),
                    ),
                  const SizedBox(height: 18),
                  if (canWithdraw)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: FilledButton.tonal(
                              key: const ValueKey('ctdp-withdraw'),
                              onPressed: c.busy || withdrawing
                                  ? null
                                  : withdraw,
                              style: FilledButton.styleFrom(
                                backgroundColor: p.blueSoft,
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 12,
                                ),
                              ),
                              child: protocolButtonText(
                                context,
                                '继续计时',
                                color: p.blue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: saveDecision),
                        ],
                      ),
                    )
                  else
                    saveDecision,
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class ProtocolPage extends StatefulWidget {
  final FocusController controller;
  final bool showPrecedents;
  final VoidCallback? onContinued;
  const ProtocolPage({
    super.key,
    required this.controller,
    this.showPrecedents = false,
    this.onContinued,
  });
  @override
  State<ProtocolPage> createState() => _ProtocolPageState();
}

class _ProtocolPageState extends State<ProtocolPage> {
  FocusController get c => widget.controller;
  bool get commitmentLocked =>
      c.state.active != null || c.state.ctdp.hasObligation;
  bool get locked => c.busy || commitmentLocked;

  void _openPrecedents() {
    c.feedback();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProtocolPage(controller: c, showPrecedents: true),
      ),
    );
  }

  Future<void> _openHistory() async {
    c.feedback();
    final continued = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CtdpHistoryPage(controller: c)),
    );
    if (continued == true &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
      widget.onContinued?.call();
    }
  }

  Future<void> editMinutes(String key, String title, int value) async {
    final next = await showDialog<int>(
      context: context,
      builder: (_) => _ProtocolMinutesDialog(
        title: title,
        value: value,
        max: key == 'focusMinutes' ? 720 : 60,
      ),
    );
    if (mounted && next != null && next != value)
      await c.command('ctdpConfigure', {key: next});
  }

  Future<void> changeFocusMode(String mode) async {
    if (locked || mode == c.state.ctdp.focusMode) return;
    final data = c.state.ctdp;
    if ((data.mainCount > 0 || data.rules('main').isNotEmpty) &&
        !await confirmAction(
          context,
          title: '更改专注链计时方式？',
          copy: '当前专注链与判例将归档，新链从 0 开始。已有时长、节点和预约链保留。',
          confirm: '归档并更改',
        ))
      return;
    if (mounted && !locked)
      await c.command('ctdpConfigure', {'focusMode': mode});
  }

  Future<void> restart(String kind) async {
    if (await confirmAction(
      context,
      title: '另起${kind == 'main' ? '专注链' : '预约链'}？',
      copy: '当前链与判例将归档，新链从 0 开始且不继承判例。学习时长与历史保留。',
      confirm: '归档并另起',
      danger: true,
    )) {
      await c.command('ctdpRestart', {'kind': kind});
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final data = c.state.ctdp, p = AppColors.of(context);
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 20, 4),
                child: PageHeader(
                  title: widget.showPrecedents ? '判例' : 'CTDP 专注',
                  leading: HeaderAction(
                    label: '返回',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  action: widget.showPrecedents
                      ? null
                      : Text(
                          data.enabled ? '已开启' : '未开启',
                          style: TextStyle(
                            fontSize: 11,
                            color: data.enabled ? p.blue : p.muted,
                          ),
                        ),
                ),
              ),
              Expanded(
                child: ListView(
                  key: ValueKey(
                    widget.showPrecedents
                        ? 'ctdp-precedents-page'
                        : 'ctdp-page-0',
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    if (data.testMode)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextButton.icon(
                          key: const ValueKey('ctdp-test-tools'),
                          onPressed: () => openCtdpTestTools(context, c),
                          icon: Icon(
                            Icons.science_outlined,
                            size: 18,
                            color: p.blue,
                          ),
                          label: Text(
                            '测试编辑 · 判例与链条',
                            style: TextStyle(fontSize: 12, color: p.blue),
                          ),
                        ),
                      ),
                    if (!widget.showPrecedents) ...[
                      Surface(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: p.blueSoft,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: Icon(
                                    Icons.link_rounded,
                                    color: p.blue,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                const Expanded(
                                  child: Text(
                                    '链式时延协议',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Switch(
                                  key: const ValueKey('ctdp-enabled'),
                                  value: data.enabled,
                                  onChanged: commitmentLocked
                                      ? null
                                      : (value) => c.command('ctdpConfigure', {
                                          'enabled': value,
                                        }),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '每轮开始前约定目标，完成后确认入链。\n预约链可按需开启，判例在各自链内持续适用。',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.muted,
                                height: 1.8,
                              ),
                            ),
                            if (commitmentLocked)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  '本轮专注、预约或待判定处理完成后，才能修改模式与规则。',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: p.blue,
                                    height: 1.7,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 18),
                            const Text('专注链计时', style: TextStyle(fontSize: 13)),
                            const SizedBox(height: 10),
                            AbsorbPointer(
                              absorbing: locked,
                              child: Opacity(
                                opacity: commitmentLocked ? .45 : 1,
                                child: ChoiceBar<String>(
                                  enableFeedback: false,
                                  key: const ValueKey('ctdp-focus-mode'),
                                  values: const ['up', 'down'],
                                  selected: data.focusMode,
                                  label: (mode) => mode == 'up' ? '正计时' : '倒计时',
                                  compact: true,
                                  onChanged: commitmentLocked
                                      ? null
                                      : changeFocusMode,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              data.focusMode == 'up'
                                  ? '从 0 开始累积，达到约定时长后可结束并确认入链。'
                                  : '从约定时长倒数，到时保存记录并等待确认入链。',
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.6,
                                color: p.muted,
                              ),
                            ),
                            const SizedBox(height: 13),
                            _rule(
                              context,
                              '最少专注时间',
                              '${data.focusMinutes} 分钟',
                              locked
                                  ? null
                                  : () => editMinutes(
                                      'focusMinutes',
                                      '最少专注时间',
                                      data.focusMinutes,
                                    ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '修改后从下一轮生效，当前链条与判例保留。',
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.6,
                                color: p.muted,
                              ),
                            ),
                            Divider(height: 22, color: p.line),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '预约链',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        data.reservationEnabled
                                            ? '按约开始，积累独立的预约节点'
                                            : '已关闭，可直接开始专注',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: p.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  key: const ValueKey(
                                    'ctdp-reservation-enabled',
                                  ),
                                  value: data.reservationEnabled,
                                  onChanged: commitmentLocked
                                      ? null
                                      : (value) => c.command('ctdpConfigure', {
                                          'reservationEnabled': value,
                                        }),
                                ),
                              ],
                            ),
                            if (data.reservationEnabled) ...[
                              const SizedBox(height: 8),
                              _rule(
                                context,
                                '预约启动窗口',
                                '${data.reservationMinutes} 分钟',
                                locked
                                    ? null
                                    : () => editMinutes(
                                        'reservationMinutes',
                                        '预约启动窗口',
                                        data.reservationMinutes,
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Surface(
                        key: const ValueKey('ctdp-precedents-entry'),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        radius: 20,
                        child: settingsRow(
                          context,
                          Icons.balance_rounded,
                          '判例',
                          '查看专注链与预约链判例',
                          border: false,
                          onTap: c.busy ? null : _openPrecedents,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Surface(
                        key: const ValueKey('ctdp-history-entry'),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        radius: 20,
                        child: settingsRow(
                          context,
                          Icons.history_rounded,
                          'CTDP 历史',
                          '查看链条时间线与各轮任务进度',
                          border: false,
                          onTap: _openHistory,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Surface(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionTitle(
                              '当前约定',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              spacing: 12,
                            ),
                            _principle(
                              context,
                              Icons.flag_outlined,
                              '开始前声明本次目标',
                              '点击确认并开始，即进入本轮承诺。',
                            ),
                            _principle(
                              context,
                              Icons.verified_outlined,
                              '履约后确认，再增加节点',
                              '记录时长与判定成功分别保存。',
                            ),
                            _principle(
                              context,
                              Icons.balance_rounded,
                              '允许例外，就成为判例',
                              '相同条件在本条链内持续适用。',
                            ),
                            _principle(
                              context,
                              Icons.history_rounded,
                              '断链归档，学习时长保留',
                              '间隔几天未学习不会自动断链。',
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                        child: Text(
                          '暂停与提前结束共用判例。判例在本链内持续生效，另起新链时归档。',
                          style: TextStyle(
                            fontSize: 12,
                            color: p.muted,
                            height: 1.7,
                          ),
                        ),
                      ),
                      for (final kind in ['main', 'aux']) ...[
                        SectionTitle(
                          kind == 'main' ? '专注链判例' : '预约链判例',
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          spacing: 10,
                          trailing: TextButton(
                            key: ValueKey('ctdp-restart-$kind'),
                            onPressed: locked ? null : () => restart(kind),
                            child: Text(
                              '另起新链',
                              style: TextStyle(fontSize: 10, color: p.muted),
                            ),
                          ),
                        ),
                        if (data.rules(kind).isEmpty)
                          Surface(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              '尚无判例。发生中断时，再明确适用条件。',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.muted,
                                height: 1.7,
                              ),
                            ),
                          ),
                        for (final rule in data.rules(kind))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Surface(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.balance_rounded,
                                        size: 18,
                                        color: p.blue,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          rule['label'] as String,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _action(rule['action'] as String),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: p.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  Text(
                                    rule['scope'] as String,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.muted,
                                      height: 1.8,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '同类情况 · 本链持续允许',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: p.blue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _rule(
    BuildContext context,
    String label,
    String value,
    VoidCallback? onTap,
  ) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          Text(
            value,
            style: TextStyle(fontSize: 13, color: AppColors.of(context).muted),
          ),
          const SizedBox(width: 7),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppColors.of(context).muted,
          ),
        ],
      ),
    ),
  );
  Widget _principle(
    BuildContext context,
    IconData icon,
    String title,
    String detail,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.of(context).blue),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.of(context).muted,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  String _action(String action) =>
      {
        'focusInterruption': '暂停／结束通用',
        'pause': '暂停／结束通用',
        'finish': '暂停／结束通用',
        'completion': '暂停／结束通用',
        'reservationMissed': '预约超时',
        'reservationCancel': '取消预约',
      }[action] ??
      action;
}

class _ProtocolMinutesDialog extends StatefulWidget {
  final String title;
  final int value, max;
  const _ProtocolMinutesDialog({
    required this.title,
    required this.value,
    required this.max,
  });
  @override
  State<_ProtocolMinutesDialog> createState() => _ProtocolMinutesDialogState();
}

class _ProtocolMinutesDialogState extends State<_ProtocolMinutesDialog> {
  late final input = TextEditingController(text: '${widget.value}');
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(input.text);
    return AlertDialog(
      title: Text(widget.title, style: const TextStyle(fontSize: 18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('ctdp-minutes-input'),
            controller: input,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: const InputDecoration(suffixText: '分钟'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text(
            '修改已有链的时长约定，会归档该链并从 0 开始。',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.of(context).muted,
              height: 1.7,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          key: const ValueKey('ctdp-save-minutes'),
          onPressed: n != null && n >= 1 && n <= widget.max
              ? () => Navigator.pop(context, n)
              : null,
          child: const Text('保存约定'),
        ),
      ],
    );
  }
}

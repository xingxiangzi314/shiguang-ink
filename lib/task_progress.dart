import 'package:flutter/material.dart';

import 'controller.dart';
import 'ctdp_task_result.dart';
import 'models.dart';
import 'task_follow_up.dart';
import 'ui.dart';

Future<bool> continueFocusTask(
  BuildContext context,
  FocusController c,
  FocusSession record, {
  bool quickStart = false,
}) async {
  if (c.busy || c.goalPromptOpen) return false;
  if (!c.followUps.canContinue(record)) {
    c.message('请从任务的最新未完成记录续做');
    return false;
  }
  if (!c.state.ctdp.enabled) {
    c.message('请先开启 CTDP 专注');
    return false;
  }
  if (c.state.active != null || c.state.ctdp.pending != null) {
    c.message('请先结束当前专注或处理待判定事项');
    return false;
  }
  if (!c.state.tasks.any((task) => task.id == record.taskId && !task.done)) {
    c.message('原任务分类已完成或删除，无法续做');
    return false;
  }
  if (quickStart) {
    if (c.followUps.latestAvailable(c.state)?.id != record.id) return false;
    return c.command('start', {'continueFrom': record.id});
  }
  final result = record.taskResult!;
  c.goalPromptOpen = true;
  c.feedback();
  try {
    final confirmed = await confirmAction(
      context,
      title: '继续这项任务？',
      copy:
          '原目标：${record.taskThreadGoal ?? result['plannedGoal']}\n上轮完成：${result['completedWork']}',
      confirm: '开始续做',
      scrollable: true,
    );
    return confirmed &&
        context.mounted &&
        await c.command('start', {'continueFrom': record.id});
  } finally {
    c.goalPromptOpen = false;
  }
}

class ResumeTaskCard extends StatelessWidget {
  const ResumeTaskCard({
    super.key,
    required this.controller,
    required this.record,
    required this.onStarted,
  });
  final FocusController controller;
  final FocusSession record;
  final VoidCallback onStarted;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final progress = controller.followUps.progressFor(record.id)?.progress;
    final elapsed =
        progress?.rounds.fold<int>(0, (sum, r) => sum + r.durationMs) ??
        record.durationMs;
    final result = record.taskResult!;
    final title =
        progress?.goal ??
        record.taskThreadGoal ??
        result['plannedGoal'] as String? ??
        record.goalTitle;
    return Surface(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '继续上次任务',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ),
              Text(
                '累计 ${durationText(elapsed)}',
                style: TextStyle(fontSize: 11, color: p.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '上轮完成 · ${result['completedWork'] ?? record.goalTitle}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                key: const ValueKey('quick-resume-task'),
                tooltip: '开始续做',
                icon: RoundedPlayIcon(progress: 0, size: 22, color: p.card),
                onPressed: controller.busy
                    ? null
                    : () async {
                        final started = await continueFocusTask(
                          context,
                          controller,
                          record,
                          quickStart: true,
                        );
                        if (started) onStarted();
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TaskProgressLink extends StatelessWidget {
  const TaskProgressLink({super.key, required this.entry});

  final TaskProgressEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        foregroundColor: p.taskBranch,
        alignment: AlignmentDirectional.centerStart,
      ),
      onPressed: () => _showTaskProgress(context, entry.progress),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.account_tree_outlined, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              entry.progress.goal,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ),
          Text(' · 第 ${entry.number} 轮', style: const TextStyle(fontSize: 11)),
          const Icon(Icons.chevron_right_rounded, size: 15),
        ],
      ),
    );
  }
}

Future<void> _showTaskProgress(BuildContext context, TaskProgress progress) =>
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: focusModalStyle(context),
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .82,
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Surface(
            key: const ValueKey('task-progress'),
            padding: const EdgeInsets.all(18),
            radius: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionTitle('任务进度', fontSize: 13, spacing: 6),
                Text(
                  progress.goal,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    Text(
                      progress.completed ? '已完成' : '未完成',
                      style: TextStyle(
                        fontSize: 12,
                        color: progress.completed
                            ? AppColors.of(context).blueText
                            : AppColors.of(context).coralInk,
                      ),
                    ),
                    Text(
                      '· 共 ${progress.rounds.length} 轮',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.of(context).muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final (index, round) in progress.rounds.indexed)
                  _ProgressRound(
                    round: round,
                    index: index,
                    title: progress.roundTitle(index),
                    connect: index + 1 < progress.rounds.length,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

class _ProgressRound extends StatelessWidget {
  const _ProgressRound({
    required this.round,
    required this.index,
    required this.title,
    required this.connect,
  });

  final TaskRound round;
  final int index;
  final String title;
  final bool connect;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final completed = round.result['completed'] == true;
    final reason = round.result['incompleteReason'] as String? ?? '';
    final heading = Row(
      children: [
        Expanded(
          child: Text(
            '第 ${index + 1} 轮 · $title',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 6),
        TaskResultStatus(completed: completed),
      ],
    );
    final detail = Text(
      '${dateText(beijingTime(round.at))} · ${timeText(round.at)} · ${durationText(round.durationMs)}',
      style: TextStyle(fontSize: 11, color: p.muted),
    );
    const inset = EdgeInsets.only(left: 8);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 12,
            child: Column(
              children: [
                SizedBox(
                  height: 17,
                  child: index == 0
                      ? null
                      : Container(width: 1.5, color: p.taskBranch),
                ),
                Icon(Icons.circle, color: p.taskBranch, size: 8),
                if (connect)
                  Expanded(child: Container(width: 1.5, color: p.taskBranch)),
              ],
            ),
          ),
          Expanded(
            child: completed || reason.trim().isEmpty
                ? ListTile(
                    dense: true,
                    contentPadding: inset,
                    title: heading,
                    subtitle: detail,
                  )
                : ExpansionTile(
                    key: ValueKey('task-progress-reason-${round.id}'),
                    dense: true,
                    tilePadding: inset,
                    childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: heading,
                    subtitle: detail,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '未完成原因：$reason',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

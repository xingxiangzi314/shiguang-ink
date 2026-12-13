import 'package:flutter/material.dart';

import 'models.dart';
import 'ui.dart';

class TaskResultForm extends StatelessWidget {
  final bool? completed;
  final bool enabled;
  final TextEditingController work, reason;
  final ValueChanged<bool> onChanged;
  const TaskResultForm({
    super.key,
    required this.completed,
    required this.work,
    required this.reason,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    Widget field(
      String label,
      String key,
      TextEditingController controller,
      int max,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 8),
        TextField(
          key: ValueKey(key),
          controller: controller,
          enabled: enabled,
          maxLength: max,
          minLines: 2,
          maxLines: 3,
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('预设任务完成了吗？', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 12),
        ChoiceBar<int>(
          key: const ValueKey('ctdp-task-result'),
          values: const [1, 0],
          selected: completed == null
              ? -1
              : completed!
              ? 1
              : 0,
          label: (v) => v == 1 ? '已完成' : '未完成',
          compact: true,
          verticalPadding: 12,
          onChanged: enabled ? (v) => onChanged(v == 1) : null,
        ),
        if (completed == false) ...[
          field('实际完成内容／数量', 'ctdp-completed-work', work, 200),
          field('未完成原因', 'ctdp-incomplete-reason', reason, 240),
        ],
      ],
    );
  }
}

class TaskResultStatus extends StatelessWidget {
  const TaskResultStatus({
    super.key,
    required this.completed,
    this.fontSize = 11,
  });

  final bool completed;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Text(
      completed ? '完成' : '未完成',
      style: TextStyle(
        fontSize: fontSize,
        color: completed ? colors.blue : colors.coralInk,
      ),
    );
  }
}

class TaskResultSummary extends StatelessWidget {
  final Json result;
  final bool showStatus;
  final Widget? action;
  const TaskResultSummary({
    super.key,
    required this.result,
    this.showStatus = true,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context), completed = result['completed'] == true;
    final goal = result['plannedGoal'] as String? ?? '';
    final reason = result['incompleteReason'] as String? ?? '';
    final details = [
      if (goal.trim().isNotEmpty) '原目标：$goal',
      if (reason.trim().isNotEmpty) '未完成原因：$reason',
    ].join('\n');
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.well,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showStatus) TaskResultStatus(completed: completed),
          if (!completed && details.isNotEmpty) ...[
            if (showStatus) const SizedBox(height: 6),
            Text(
              details,
              style: TextStyle(fontSize: 11, height: 1.7, color: p.muted),
            ),
          ],
          if (action != null) action!,
        ],
      ),
    );
  }
}

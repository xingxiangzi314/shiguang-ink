import 'package:flutter/material.dart';

import 'models.dart';
import 'ctdp_models.dart';
import 'ui.dart';

class FocusGoalDialog extends StatefulWidget {
  final FocusTask task;
  final CtdpState? protocol;
  const FocusGoalDialog({super.key, required this.task, this.protocol});

  @override
  State<FocusGoalDialog> createState() => _FocusGoalDialogState();
}

class _FocusGoalDialogState extends State<FocusGoalDialog> {
  final input = TextEditingController();
  String get goal => input.text.trim();
  bool get canStart =>
      goal.length <= maxFocusGoalLength &&
      (widget.protocol == null || goal.isNotEmpty);

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    if (canStart) Navigator.pop(context, goal);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return AlertDialog(
      key: const ValueKey('focus-goal-dialog'),
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: p.blueSoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(Icons.flag_outlined, color: p.blue, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.protocol == null ? '本次专注目标（选填）' : '本轮专注承诺',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('这次专注，想完成什么？', style: TextStyle(fontSize: 13, color: p.muted)),
            const SizedBox(height: 14),
            Text(
              '任务分类 · ${widget.task.title}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('focus-goal-input'),
              controller: input,
              autofocus: widget.protocol != null,
              minLines: 2,
              maxLines: 3,
              maxLength: maxFocusGoalLength,
              textInputAction: TextInputAction.done,
              style: TextStyle(fontSize: 15, height: 1.5, color: p.ink),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => submit(),
            ),
            if (widget.protocol case final protocol?) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: p.blueSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${protocol.focusMode == 'up' ? '正计时' : '倒计时'} · 约定 ${protocol.focusMinutes} 分钟 · 候选节点 #${protocol.mainCount + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: p.blue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '按本链已有 ${protocol.rules('main').length} 条判例执行。完成后本人确认，再增加节点。',
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: TextButton(
                key: const ValueKey('cancel-focus-goal'),
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const ValueKey('confirm-focus-goal'),
                onPressed: canStart ? submit : null,
                child: Text(
                  widget.protocol == null ? '开始计时' : '确认并开始',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: canStart ? Colors.white : p.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

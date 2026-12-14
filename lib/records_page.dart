import 'package:flutter/material.dart';

import 'controller.dart';
import 'day_timeline.dart';
import 'ctdp_models.dart';
import 'ctdp_task_result.dart';
import 'ctdp_ui.dart';
import 'models.dart';
import 'record_editor.dart';
import 'statistics.dart';
import 'task_follow_up.dart';
import 'task_progress.dart';
import 'ui.dart';

class FocusRecordsSection extends StatefulWidget {
  const FocusRecordsSection({
    super.key,
    required this.controller,
    required this.range,
    required this.selectedDate,
    required this.onContinued,
  });

  final FocusController controller;
  final PeriodRange range;
  final DateTime selectedDate;
  final VoidCallback onContinued;

  @override
  State<FocusRecordsSection> createState() => _FocusRecordsSectionState();
}

class _FocusRecordsSectionState extends State<FocusRecordsSection> {
  int recordLimit = 10;
  FocusController get c => widget.controller;

  @override
  void didUpdateWidget(FocusRecordsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range.start != widget.range.start ||
        oldWidget.range.end != widget.range.end) {
      recordLimit = 10;
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = widget.range;
    final records = c.statistics.records(range);
    final visible = records.take(recordLimit).toList(growable: false);
    final followUps = c.followUps;
    final graph = TaskBranchLayout([
      for (final record in visible) followUps.branch(record.id),
    ]);
    final p = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 5),
          child: Row(
            key: const ValueKey('focus-records-heading'),
            children: [
              const Text(
                '计时记录',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${records.length} 条记录',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('open-day-timeline'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.view_timeline_outlined, size: 17),
                label: const Text('时间轴'),
                onPressed: () {
                  c.feedback();
                  final last = range.end.subtract(const Duration(days: 1));
                  final date = records.isEmpty
                      ? widget.selectedDate
                      : beijingTime(records.first.endAt - 1);
                  showDayTimeline(
                    context,
                    c.statistics,
                    date.isAfter(last) ? last : date,
                  );
                },
              ),
              const SizedBox(width: 4),
              HeaderAction(
                key: const ValueKey('add-focus-record'),
                icon: Icons.add_rounded,
                label: '补记专注记录',
                onTap: c.busy ? null : _addFocusRecord,
              ),
            ],
          ),
        ),
        Surface(
          key: const ValueKey('focus-records-card'),
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
          child: Column(
            children: [
              if (records.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 19),
                  child: Text(
                    '所选周期没有记录，点击加号可补记',
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ),
              for (final (i, record) in visible.indexed)
                graph.row(
                  i,
                  p.taskBranch,
                  Column(
                    children: [
                      if (i > 0) Divider(height: 1, color: p.line),
                      _record(context, record, range),
                    ],
                  ),
                ),
              if (records.length > recordLimit)
                TextButton(
                  onPressed: () => setState(() => recordLimit += 20),
                  child: const Text('查看更多记录'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addFocusRecord() async {
    c.feedback();
    if (await addFocusRecord(context, c, initialDate: widget.selectedDate) ==
            true &&
        mounted) {
      c.message('记录已补记，统计已同步');
    }
  }

  Widget _record(BuildContext context, FocusSession record, PeriodRange range) {
    final p = AppColors.of(context), d = beijingTime(record.startAt);
    final ms = overlap(
      record,
      beijingEpoch(range.start),
      beijingEpoch(range.end),
    );
    final metaStyle = TextStyle(color: p.muted, fontSize: 10);
    return InkWell(
      key: ValueKey('focus-record-${record.id}'),
      enableFeedback: false,
      onTap: () => _recordDetail(context, record),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                width: 5,
                height: 23,
                decoration: BoxDecoration(
                  color: p.ink,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              record.goalTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (record.taskResult case final result?) ...[
                            const SizedBox(width: 8),
                            TaskResultStatus(
                              completed: result['completed'] == true,
                              fontSize: 10,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                if (record.goalTitle != record.title) ...[
                                  Flexible(
                                    flex: 2,
                                    child: Text(
                                      record.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: metaStyle,
                                    ),
                                  ),
                                  Text(' · ', style: metaStyle),
                                ],
                                Flexible(
                                  flex: 5,
                                  child: Text(
                                    '${dateText(d)} ${timeText(record.startAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: metaStyle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth * .42,
                            ),
                            child: Text(
                              durationText(ms),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: metaStyle,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Icon(Icons.chevron_right_rounded, color: p.muted, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _recordDetail(BuildContext context, FocusSession record) async {
    if (record.protocol?['outcome'] == 'pending' &&
        c.state.ctdp.pending?['recordId'] == record.id) {
      await showProtocolReview(context, c);
      return;
    }
    final followUps = c.followUps;
    final canContinue = followUps.canContinue(record);
    final progress = followUps.progressFor(record.id);
    final targets =
        c.busy || c.state.active != null || c.state.ctdp.hasObligation
        ? const <FocusSession>[]
        : followUps.linkTargetsFor(record);
    final action = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: focusModalStyle(context),
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('专注记录'),
              Text(
                record.goalTitle,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '任务分类 · ${record.title}',
                style: TextStyle(fontSize: 12, color: AppColors.of(ctx).muted),
              ),
              if (progress != null)
                TaskProgressLink(
                  key: const ValueKey('record-task-progress'),
                  entry: progress,
                ),
              const SizedBox(height: 15),
              if (record.taskResult case final result?) ...[
                TaskResultSummary(result: result),
                const SizedBox(height: 12),
              ],
              if (record.protocol case final meta?) ...[
                Text(
                  protocolOutcomeLabel(meta),
                  style: TextStyle(fontSize: 12, color: AppColors.of(ctx).blue),
                ),
                const SizedBox(height: 6),
                Text(
                  '编辑时长或分类不会改变已判定的链条结果，变更会留在协议日志中。',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.of(ctx).muted,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                '${dateText(beijingTime(record.startAt), year: true)} ${timeText(record.startAt)}\n至 ${dateText(beijingTime(record.endAt), year: true)} ${timeText(record.endAt)}\n\n完整有效专注：${durationText(record.durationMs)}（${record.durationMs ~/ 1000} 秒）\n计时方式：${record.mode == 'up' ? '正计时' : '倒计时'}',
                style: const TextStyle(fontSize: 13, height: 1.9),
              ),
              const SizedBox(height: 25),
              if (canContinue) ...[
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'continue'),
                  icon: const RoundedPlayIcon(size: 18),
                  label: const Text('继续任务'),
                ),
                const SizedBox(height: 10),
              ],
              if (targets.isNotEmpty)
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'link'),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('关联到已有目标'),
                ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.of(ctx).blueSoft,
                        foregroundColor: AppColors.of(ctx).blue,
                      ),
                      onPressed: () => Navigator.pop(ctx, 'edit'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(
                        '编辑记录',
                        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.of(ctx).blue,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SoftButton(
                      label: '删除记录',
                      icon: Icons.delete_outline_rounded,
                      danger: true,
                      onTap: () => Navigator.pop(ctx, 'delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'continue') {
      await _continueTask(record);
      return;
    }
    if (action == 'link') {
      await _linkTaskRound(record, targets);
      return;
    }
    if (action == 'edit') {
      if (await editFocusRecord(context, c, record) == true)
        c.message('记录已更新，统计已同步');
      return;
    }
    if (await confirmAction(
      context,
      title: '删除这条专注记录？',
      copy: '删除后，累计时长与图表会同步更新，操作不能撤销。',
      confirm: '删除记录',
      danger: true,
    )) {
      if (await c.command('deleteSession', {'id': record.id}))
        c.message('记录已删除');
    }
  }

  Future<void> _linkTaskRound(
    FocusSession record,
    List<FocusSession> targets,
  ) async {
    final target = await showFocusDialog<FocusSession>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('关联到已有目标'),
        children: [
          for (final previous in targets)
            ListTile(
              key: ValueKey('link-task-target-${previous.id}'),
              title: Text(
                previous.taskThreadGoal ??
                    previous.taskResult!['plannedGoal'] as String,
              ),
              subtitle: Text(
                '${previous.title} · ${dateText(beijingTime(previous.endAt))} ${timeText(previous.endAt)}',
              ),
              onTap: () => Navigator.pop(ctx, previous),
            ),
        ],
      ),
    );
    if (target != null &&
        mounted &&
        await c.command('linkTaskRound', {
          'id': record.id,
          'previousId': target.id,
        }) &&
        mounted) {
      c.message('已关联到原目标');
    }
  }

  Future<void> _continueTask(FocusSession record) async {
    if (await continueFocusTask(context, c, record) && mounted) {
      widget.onContinued();
    }
  }
}

import 'package:flutter/material.dart';

import 'ctdp_models.dart';
import 'controller.dart';
import 'ctdp_event_editor.dart';
import 'ctdp_task_result.dart';
import 'ctdp_test_editor.dart';
import 'models.dart';
import 'task_follow_up.dart';
import 'task_progress.dart';
import 'haptics.dart';
import 'ui.dart';

enum TimelineChain {
  all('全部'),
  main('专注链'),
  aux('预约链');

  const TimelineChain(this.label);
  final String label;
}

/// Proofs, archived chains and operations share one date-grouped history.
/// Successful operations are represented by their immutable proof only once.
class ProtocolTimeline extends StatefulWidget {
  final CtdpState data;
  final TimelineChain? filter;
  final FocusController? controller;
  final TaskFollowUps? followUps;
  final ValueChanged<FocusSession>? onContinueTask;
  const ProtocolTimeline({
    super.key,
    required this.data,
    this.filter,
    this.controller,
    this.followUps,
    this.onContinueTask,
  });
  @override
  State<ProtocolTimeline> createState() => _ProtocolTimelineState();
}

class _ProtocolTimelineState extends State<ProtocolTimeline> {
  static const _timeColumnWidth = 46.0;
  static const _markerGap = 7.0;
  static const _markerSize = 8.0;

  TimelineChain _localFilter = TimelineChain.all;
  int limit = 30;
  late List<ProtocolJson> items = _collect();
  final expandedTaskResults = <String>{};

  @override
  void didUpdateWidget(ProtocolTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter) limit = 30;
    if (!identical(oldWidget.data, widget.data) ||
        !identical(oldWidget.followUps?.sessions, widget.followUps?.sessions)) {
      items = _collect();
    }
  }

  List<ProtocolJson> _collect() {
    final data = widget.data;
    final followUps = widget.followUps;
    final proofs = {for (final n in data.nodes) n['recordId']};
    final result = [
      for (final n in data.nodes)
        {...n, 'type': 'node', 'chainKind': n['kind']},
      for (final h in data.history)
        {...h, 'type': 'archive', 'chainKind': h['kind'], 'at': h['endedAt']},
      for (final e in data.events)
        if (!const ['success', 'startedOnTime', 'broken'].contains(e['kind']))
          {...e, 'type': 'event'},
      if (followUps != null)
        for (final record in followUps.sessions)
          if (record.taskResult != null &&
              !proofs.contains(record.id) &&
              (followUps.canContinue(record) ||
                  followUps.branch(record.id) != null))
            {
              'type': 'round',
              'chainKind': 'main',
              'recordId': record.id,
              'at': record.endAt,
              'goal': record.goalTitle,
              'durationMs': record.durationMs,
              'taskResult': record.taskResult,
            },
    ];
    result.sort((a, b) => number(b['at']).compareTo(number(a['at'])));
    return result;
  }

  String day(ProtocolJson item) =>
      dateText(beijingTime(number(item['at'])), year: true);

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final filter = widget.filter ?? _localFilter;
    final filtered = items
        .where(
          (e) => filter == TimelineChain.all || e['chainKind'] == filter.name,
        )
        .toList(growable: false);
    final visible = filtered.take(limit).toList(growable: false);
    final timeHeight = MediaQuery.textScalerOf(context).scale(10) * 1.4;
    final followUps = widget.followUps;
    final graph = TaskBranchLayout([
      for (final item in visible)
        item['type'] == 'node' || item['type'] == 'round'
            ? followUps?.branch(
                item['recordId'] as String? ?? '',
                storedId: item['taskThreadId'] as String?,
              )
            : null,
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.filter == null) ...[
          ChoiceBar<TimelineChain>(
            key: const ValueKey('ctdp-timeline-filter'),
            values: TimelineChain.values,
            selected: filter,
            label: (v) => v.label,
            compact: true,
            onChanged: (v) => setState(() {
              _localFilter = v;
              limit = 30;
            }),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.data.testMode && widget.controller != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              widget.controller!.state.active != null ||
                      widget.data.hasObligation
                  ? '当前有计时或待处理事项，结束后可编辑日志。'
                  : '测试编辑已开启 · 点击日志右侧的 ··· 修改或删除',
              style: TextStyle(fontSize: 11, color: p.muted, height: 1.6),
            ),
          ),
        Surface(
          key: const ValueKey('ctdp-timeline'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Row(
                    children: [
                      Icon(Icons.timeline_rounded, color: p.muted, size: 25),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          filter == TimelineChain.all
                              ? '从第一轮开始\n预约、判例与成功节点都会记录在这里。'
                              : '暂无${filter.label}记录',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.8,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, item) in visible.indexed)
                      graph.row(
                        i,
                        p.taskBranch,
                        _row(
                          context,
                          item,
                          i + 1 < visible.length &&
                              day(item) == day(visible[i + 1]),
                          timeHeight,
                        ),
                        marker: Offset(
                          _timeColumnWidth / 2,
                          timeHeight + _markerGap + _markerSize / 2,
                        ),
                        heading: i == 0 || day(item) != day(visible[i - 1])
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Text(
                                  day(item),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: p.muted,
                                  ),
                                ),
                              )
                            : null,
                      ),
                  ],
                ),
        ),
        if (filtered.length > limit)
          TextButton(
            key: const ValueKey('ctdp-timeline-more'),
            onPressed: () => setState(() => limit += 30),
            child: Text(
              '加载更多 · 还有 ${filtered.length - limit} 条',
              style: TextStyle(fontSize: 12, color: p.blue),
            ),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ProtocolJson item,
    bool connect,
    double timeHeight,
  ) {
    final p = AppColors.of(context);
    final archived = item['type'] == 'archive', node = item['type'] == 'node';
    final round = item['type'] == 'round';
    final followUps = widget.followUps;
    final record = followUps?.records[item['recordId']];
    final canContinue =
        (node || round) &&
        record != null &&
        followUps!.canContinue(record) &&
        widget.onContinueTask != null;
    final main = item['chainKind'] == 'main';
    final color = archived ? p.coralInk : p.blue;
    final type = archived
        ? '链条归档'
        : node
        ? '节点 #${item['index']}'
        : round
        ? '计时记录'
        : switch (item['kind']) {
            'reserved' => '发起预约',
            'precedentApplied' => '判例允许',
            'recordChanged' => '记录调整',
            'withdrawn' => '撤回操作',
            'testEdited' => '测试调整',
            'testDeleted' => '测试删除',
            _ => '链条变更',
          };
    final title = archived
        ? '${main ? '专注链' : '预约链'} #${item['count']} 已归档'
        : node || round
        ? item['goal'] as String? ?? ''
        : item['detail'] as String? ?? '';
    final detail = archived
        ? item['reason'] as String? ?? ''
        : (node && main) || round
        ? durationText(number(item['durationMs']))
        : '';
    final rawResult =
        item['taskResult'] ?? (node || round ? record?.taskResult : null);
    final result = rawResult is Map
        ? Map<String, dynamic>.from(rawResult)
        : null;
    final completed = result?['completed'] == true;
    final resultId = item['recordId'] as String? ?? item['id'] as String?;
    final progress = main && (node || round) && resultId != null
        ? followUps?.progressFor(resultId)
        : null;
    final reason = result?['incompleteReason'];
    final canExpand =
        resultId != null &&
        !completed &&
        (canContinue || (reason is String && reason.trim().isNotEmpty));
    final expanded = canExpand && expandedTaskResults.contains(resultId);
    final titleText = Text(
      title,
      style: TextStyle(fontSize: 13, height: 1.6, color: p.ink),
    );
    final heading = result == null
        ? titleText
        : Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(child: titleText),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TaskResultStatus(completed: completed),
                  if (canExpand) ...[
                    const SizedBox(width: 2),
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: p.coralInk,
                    ),
                  ],
                ],
              ),
            ],
          );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _timeColumnWidth,
            child: Column(
              children: [
                SizedBox(
                  height: timeHeight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: Text(
                      timeText(number(item['at'])),
                      style: TextStyle(fontSize: 10, color: p.muted),
                    ),
                  ),
                ),
                const SizedBox(height: _markerGap),
                Container(
                  key: node || round
                      ? ValueKey('ctdp-timeline-node-$resultId')
                      : null,
                  width: _markerSize,
                  height: _markerSize,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Container(
                    width: 1,
                    color: connect ? p.line : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${main ? '专注链' : '预约链'} · $type',
                    style: TextStyle(fontSize: 10, color: color),
                  ),
                  const SizedBox(height: 5),
                  if (canExpand)
                    Semantics(
                      key: ValueKey('timeline-task-result-$resultId'),
                      button: true,
                      expanded: expanded,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() {
                            AppHaptics.selection();
                            if (expanded) {
                              expandedTaskResults.remove(resultId);
                            } else {
                              expandedTaskResults.add(resultId);
                            }
                          }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: heading,
                          ),
                        ),
                      ),
                    )
                  else
                    heading,
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.6,
                        color: p.muted,
                      ),
                    ),
                  ],
                  if (expanded && result != null)
                    TaskResultSummary(
                      result: result,
                      showStatus: false,
                      action: canContinue
                          ? TextButton.icon(
                              key: ValueKey('continue-task-${record.id}'),
                              onPressed: () => widget.onContinueTask!(record),
                              icon: const RoundedPlayIcon(size: 16),
                              label: const Text('继续任务'),
                            )
                          : null,
                    ),
                  if (progress != null)
                    TaskProgressLink(
                      key: ValueKey('timeline-task-progress-$resultId'),
                      entry: progress,
                    ),
                ],
              ),
            ),
          ),
          if (!round && widget.data.testMode && widget.controller != null)
            Align(
              alignment: Alignment.topCenter,
              child: PopupMenuButton<String>(
                key: ValueKey('timeline-menu-${item['id']}'),
                tooltip: '编辑时间线记录',
                enabled:
                    !widget.controller!.busy &&
                    widget.controller!.state.active == null &&
                    !widget.data.hasObligation,
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_horiz_rounded, color: p.muted, size: 20),
                onSelected: (action) async {
                  if (archived) {
                    if (action == 'edit') {
                      await showInputDialog<void>(
                        context: context,
                        builder: (_) => CtdpTestEditDialog(
                          controller: widget.controller!,
                          item: item,
                          rule: false,
                          current: false,
                        ),
                      );
                    } else {
                      await deleteTestChain(context, widget.controller!, item);
                    }
                  } else if (action == 'edit') {
                    await openTimelineEventEditor(
                      context,
                      widget.controller!,
                      item,
                    );
                  } else {
                    await deleteTimelineEvent(
                      context,
                      widget.controller!,
                      item,
                    );
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(
                      archived
                          ? '调整链条'
                          : node
                          ? '编辑节点'
                          : '编辑记录',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      archived
                          ? '删除链条'
                          : node
                          ? '删除节点'
                          : '删除记录',
                      style: TextStyle(color: p.dangerInk),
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

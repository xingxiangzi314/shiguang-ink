import 'package:flutter/material.dart';

import 'calendar_picker.dart';
import 'controller.dart';
import 'models.dart';
import 'ui.dart';
import 'haptics.dart';
import 'wheel_time_picker.dart';

Future<bool?> editFocusRecord(
  BuildContext context,
  FocusController controller,
  FocusSession record,
) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => FocusRecordEditor(controller: controller, record: record),
);

Future<bool?> addFocusRecord(
  BuildContext context,
  FocusController controller, {
  DateTime? initialDate,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      FocusRecordEditor(controller: controller, initialDate: initialDate),
);

class FocusRecordEditor extends StatefulWidget {
  final FocusController controller;
  final FocusSession? record;
  final DateTime? initialDate;
  const FocusRecordEditor({
    super.key,
    required this.controller,
    this.record,
    this.initialDate,
  });
  @override
  State<FocusRecordEditor> createState() => _FocusRecordEditorState();
}

class _FocusRecordEditorState extends State<FocusRecordEditor> {
  bool get adding => widget.record == null;
  late final FocusSession record = widget.record ?? newDraft();
  late String taskId = record.taskId;
  late String goal = record.goal;
  late DateTime start = beijingTime(record.startAt);
  late DateTime end = beijingTime(record.endAt);

  FocusSession newDraft() {
    final state = widget.controller.state;
    final task =
        state.selected ?? (state.tasks.isEmpty ? null : state.tasks.first);
    final now = beijingNow();
    final date = widget.initialDate ?? now;
    final today = beijingCalendar(now.year, now.month, now.day);
    final selected = beijingCalendar(date.year, date.month, date.day);
    final end = selected.isBefore(today)
        ? beijingCalendar(date.year, date.month, date.day, 18)
        : beijingCalendar(now.year, now.month, now.day, now.hour, now.minute);
    final to = beijingEpoch(end), from = to - 30 * 60000;
    return FocusSession.fromJson({
      'id': '',
      'taskId': task?.id ?? '',
      'title': task?.title ?? '选择专注任务',
      'color': task?.color ?? '#087dff',
      'mode': task?.mode ?? 'up',
      'startAt': from,
      'endAt': to,
      'durationMs': to - from,
      'segments': [
        {'start': from, 'end': to},
      ],
    });
  }

  bool saving = false;
  String? error;
  bool get timeChanged =>
      adding ||
      beijingEpoch(start) != record.startAt ||
      beijingEpoch(end) != record.endAt;
  int get duration =>
      timeChanged ? beijingEpoch(end) - beijingEpoch(start) : record.durationMs;
  bool get paused =>
      !adding && record.endAt - record.startAt > record.durationMs + 2;
  FocusTask get originalTask {
    var icon = 'book';
    for (final task in widget.controller.state.tasks) {
      if (task.id == record.taskId) icon = task.icon;
    }
    return FocusTask(
      id: record.taskId,
      title: record.title,
      color: record.color,
      icon: icon,
      mode: record.mode,
      minutes: 25,
    );
  }

  FocusTask get selectedTask {
    if (taskId != record.taskId) {
      for (final task in widget.controller.state.tasks) {
        if (task.id == taskId) return task;
      }
    }
    return originalTask;
  }

  Future<void> pickTime(bool beginning) async {
    final current = beginning ? start : end;
    final time = await showFocusTimePicker(
      context,
      title: beginning ? '调整开始时刻' : '调整结束时刻',
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (!mounted || time == null) return;
    if (time.hour == current.hour && time.minute == current.minute) return;
    final next = beijingCalendar(
      current.year,
      current.month,
      current.day,
      time.hour,
      time.minute,
    );
    updateTime(beginning, next);
  }

  Future<void> pickDate(bool beginning) async {
    final current = beginning ? start : end;
    final now = beijingNow();
    final date = await showFocusCalendar(
      context,
      label: beginning ? '调整开始日期' : '调整结束日期',
      initialDate: current,
      firstDate: beijingCalendar(2000),
      lastDate: now,
    );
    if (!mounted || date == null) return;
    updateTime(
      beginning,
      beijingCalendar(
        date.year,
        date.month,
        date.day,
        current.hour,
        current.minute,
        current.second,
        current.millisecond,
      ),
    );
  }

  void updateTime(bool beginning, DateTime next) {
    setState(() {
      if (beginning) {
        start = next;
      } else {
        end = next;
      }
      error = null;
    });
  }

  Future<void> pickTask() async {
    final tasks = [...widget.controller.state.tasks];
    if (!adding && !tasks.any((task) => task.id == record.taskId))
      tasks.insert(0, originalTask);
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final p = AppColors.of(context);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .65,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle(
                    '选择专注任务',
                    fontSize: 18,
                    spacing: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  if (tasks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        '还没有学习任务，请先到待办页添加。',
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
                    ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: tasks.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: p.line),
                      itemBuilder: (context, index) {
                        final task = tasks[index];
                        return ListTile(
                          key: ValueKey('record-task-option-${task.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          leading: TaskBadge(
                            color: task.color,
                            icon: task.icon,
                            size: 38,
                          ),
                          title: Text(
                            task.title,
                            style: TextStyle(fontSize: 14, color: p.ink),
                          ),
                          subtitle: task.done
                              ? Text(
                                  '已完成',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: p.muted,
                                  ),
                                )
                              : null,
                          trailing: task.id == taskId
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: p.blue,
                                  size: 21,
                                )
                              : null,
                          onTap: () {
                            AppHaptics.selection();
                            Navigator.pop(context, task.id);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (mounted && choice != null)
      setState(() {
        taskId = choice;
        error = null;
      });
  }

  Future<void> save() async {
    final from = beijingEpoch(start), to = beijingEpoch(end);
    String? issue;
    if (goal.trim().length > maxFocusGoalLength) issue = focusGoalLengthError;
    if (taskId.isEmpty) issue = '请先到待办页添加学习任务';
    if (timeChanged) {
      if (to <= from) {
        issue = '结束时间必须晚于开始时间';
      } else if (to > DateTime.now().millisecondsSinceEpoch) {
        issue = '结束时间不能晚于当前时间';
      } else if (duration <= 10000 || duration > 86400000) {
        issue = '专注时长需超过 10 秒，且不超过 24 小时';
      }
    }
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final ok = await widget.controller
        .command(adding ? 'addSession' : 'editSession', {
          if (!adding) 'id': record.id,
          'taskId': taskId,
          'goal': goal.trim(),
          'startAt': from,
          'endAt': to,
        });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        saving = false;
        error = '保存未完成，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context), task = selectedTask;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          18,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: p.blueSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    adding ? Icons.add_rounded : Icons.edit_outlined,
                    size: 20,
                    color: p.blue,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    adding ? '补记专注记录' : '编辑专注记录',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: adding ? '关闭记录补记' : '关闭记录编辑',
                  onPressed: saving ? null : () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: p.muted, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('任务目标（选填）', style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 8),
            TextFormField(
              key: const ValueKey('record-goal-input'),
              initialValue: record.goal,
              enabled: !saving,
              minLines: 1,
              maxLines: 3,
              maxLength: maxFocusGoalLength,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(hintText: '写下这段专注完成的事'),
              onChanged: (value) => goal = value,
            ),
            const SizedBox(height: 16),
            Text('任务分类', style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 8),
            Material(
              color: p.well,
              borderRadius: BorderRadius.circular(19),
              child: InkWell(
                key: const ValueKey('record-task-selector'),
                onTap: saving ? null : pickTask,
                enableFeedback: false,
                borderRadius: BorderRadius.circular(19),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      TaskBadge(color: task.color, icon: task.icon, size: 36),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: p.ink,
                          ),
                        ),
                      ),
                      Icon(Icons.unfold_more_rounded, size: 20, color: p.muted),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('专注时间', style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
              decoration: BoxDecoration(
                color: p.well,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                children: [
                  Expanded(child: timeColumn(p, true)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: p.muted,
                    ),
                  ),
                  Expanded(child: timeColumn(p, false)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
              decoration: BoxDecoration(
                color: p.blueSoft,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                children: [
                  Icon(Icons.timelapse_rounded, size: 21, color: p.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '专注时长',
                      style: TextStyle(fontSize: 12, color: p.blue),
                    ),
                  ),
                  Flexible(
                    child: HoursMinutesText(
                      milliseconds: duration > 0 ? duration : 0,
                      numberSize: 25,
                      unitSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              adding
                  ? '忘记开启计时？补上这段专注，统计会同步更新。'
                  : paused
                  ? (timeChanged
                        ? '原记录含暂停，保存后将按新的完整时段计算时长。'
                        : '仅修改目标或任务分类会保留原记录的暂停时间。')
                  : '调整起止时间后，专注时长会同步计算。',
              style: TextStyle(fontSize: 11, color: p.muted, height: 1.6),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  error!,
                  style: TextStyle(fontSize: 12, color: p.coralInk),
                ),
              ),
            const SizedBox(height: 22),
            FilledButton(
              key: const ValueKey('save-focus-record'),
              onPressed: saving ? null : save,
              child: Text(
                saving ? '正在保存…' : (adding ? '保存记录' : '保存修改'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget timeColumn(AppColors p, bool beginning) {
    final date = beginning ? start : end;
    final time =
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: beginning ? '修改开始时刻' : '修改结束时刻',
          button: true,
          child: InkWell(
            key: ValueKey(beginning ? 'record-start-time' : 'record-end-time'),
            onTap: saving ? null : () => pickTime(beginning),
            enableFeedback: false,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 9, 6, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          beginning ? '开始时刻' : '结束时刻',
                          style: TextStyle(fontSize: 11, color: p.muted),
                        ),
                      ),
                      Icon(Icons.schedule_rounded, size: 16, color: p.blue),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      time,
                      style: TextStyle(
                        fontSize: 33,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          label: beginning ? '修改开始日期' : '修改结束日期',
          button: true,
          child: InkWell(
            key: ValueKey(beginning ? 'record-start-date' : 'record-end-date'),
            onTap: saving ? null : () => pickDate(beginning),
            enableFeedback: false,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}',
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(Icons.expand_more_rounded, size: 14, color: p.muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

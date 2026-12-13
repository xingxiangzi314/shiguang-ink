import 'package:flutter/material.dart';

import 'calendar_picker.dart';
import 'controller.dart';
import 'models.dart';
import 'ui.dart';
import 'wheel_time_picker.dart';

Future<void> openTimelineEventEditor(
  BuildContext context,
  FocusController controller,
  Json item,
) => showDialog<void>(
  context: context,
  builder: (_) => _TimelineEventEditor(controller: controller, item: item),
);

Future<void> deleteTimelineEvent(
  BuildContext context,
  FocusController controller,
  Json item,
) async {
  final node = item['type'] == 'node';
  if (await confirmAction(
    context,
    title: node ? '删除这个节点？' : '删除这条时间线记录？',
    copy: node
        ? '链条计数减 1，后续节点自动重新编号；实际学习记录与时长保留。'
        : '仅删除这条操作日志，专注时长、判例和链条节点保留。',
    confirm: node ? '删除节点' : '删除记录',
    danger: true,
  )) {
    await controller.command(
      node ? 'ctdpTestDeleteNode' : 'ctdpTestDeleteEvent',
      {'id': item['id']},
    );
  }
}

class _TimelineEventEditor extends StatefulWidget {
  final FocusController controller;
  final Json item;
  const _TimelineEventEditor({required this.controller, required this.item});
  @override
  State<_TimelineEventEditor> createState() => _TimelineEventEditorState();
}

class _TimelineEventEditorState extends State<_TimelineEventEditor> {
  bool get node => widget.item['type'] == 'node';
  late final detail = TextEditingController(
    text: widget.item[node ? 'goal' : 'detail'] as String? ?? '',
  );
  late DateTime at = beijingTime(number(widget.item['at']));
  bool saving = false;
  String? error;

  @override
  void dispose() {
    detail.dispose();
    super.dispose();
  }

  Future<void> date() async {
    final now = beijingNow();
    final picked = await showFocusCalendar(
      context,
      initialDate: at,
      firstDate: beijingCalendar(1970),
      lastDate: now,
      label: '调整记录日期',
    );
    if (picked != null && mounted) {
      setState(
        () => at = beijingCalendar(
          picked.year,
          picked.month,
          picked.day,
          at.hour,
          at.minute,
        ),
      );
    }
  }

  Future<void> time() async {
    final picked = await showFocusTimePicker(
      context,
      initialTime: TimeOfDay(hour: at.hour, minute: at.minute),
      title: '调整记录时刻',
    );
    if (picked != null && mounted) {
      setState(
        () => at = beijingCalendar(
          at.year,
          at.month,
          at.day,
          picked.hour,
          picked.minute,
        ),
      );
    }
  }

  Future<void> save() async {
    if (detail.text.trim().isEmpty ||
        beijingEpoch(at) > DateTime.now().millisecondsSinceEpoch) {
      setState(() => error = '请填写记录内容，时间不能晚于现在');
      return;
    }
    setState(() => saving = true);
    final ok = await widget.controller
        .command(node ? 'ctdpTestSaveNode' : 'ctdpTestSaveEvent', {
          'id': widget.item['id'],
          node ? 'goal' : 'detail': detail.text.trim(),
          'at': beijingEpoch(at),
        });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = '保存失败，请确认测试开关已开启且没有待处理事项';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final buttonText = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(fontSize: 13);
    return AlertDialog(
      title: Text(
        node ? '编辑成功节点' : '编辑时间线记录',
        style: const TextStyle(fontSize: 20),
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('记录时间', style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('timeline-edit-date'),
                      onPressed: saving ? null : date,
                      style: TextButton.styleFrom(
                        backgroundColor: p.well,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(
                        '${at.year}.${at.month.toString().padLeft(2, '0')}.${at.day.toString().padLeft(2, '0')}',
                        style: buttonText.copyWith(color: p.ink),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('timeline-edit-time'),
                      onPressed: saving ? null : time,
                      style: TextButton.styleFrom(
                        backgroundColor: p.blueSoft,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(
                        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                        style: buttonText.copyWith(color: p.blue),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                node ? '节点任务名称' : '记录内容',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('timeline-edit-detail'),
                controller: detail,
                enabled: !saving,
                minLines: 3,
                maxLines: 4,
                maxLength: node ? 200 : 240,
              ),
              const SizedBox(height: 4),
              Text(
                node
                    ? '节点名称同步到关联专注记录；仅调整时间线时刻，实际计时区间和学习时长保留。'
                    : '仅调整时间线显示，学习时长与链条进度保留。',
                style: TextStyle(fontSize: 11, color: p.muted, height: 1.7),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(fontSize: 12, color: p.coralInk),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text('取消', style: buttonText.copyWith(color: p.muted)),
        ),
        FilledButton(
          key: const ValueKey('timeline-edit-save'),
          onPressed: saving ? null : save,
          child: Text(
            saving ? '保存中…' : '保存修改',
            style: buttonText.copyWith(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'calendar_picker.dart';
import 'controller.dart';
import 'models.dart';
import 'statistics.dart';
import 'haptics.dart';
import 'ui.dart';

const _periods = [FocusPeriod.day, FocusPeriod.week, FocusPeriod.month];
const _titles = ['今日目标', '本周目标', '本月目标'];

class PlansPage extends StatelessWidget {
  const PlansPage({super.key, required this.controller});
  final FocusController controller;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final state = controller.state;
    final plans = state.plans;
    final today = dayStart(controller.statistics.now);
    final exams = plans.where((e) => e['kind'] == 'exam').toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date']));
    final projects = plans.where((e) => e['kind'] == 'project');
    void edit([Json? plan]) {
      if (controller.busy) return;
      controller.feedback();
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _PlanEditor(controller: controller, plan: plan),
      );
    }

    Widget group(String title, Iterable<Widget> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title, spacing: 10, fontSize: 16),
          Surface(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
            child: Column(children: rows.toList()),
          ),
        ],
      ),
    );
    Widget goals(FocusPeriod period) {
      final totals = controller.statistics.planTotals(period);
      return group(_titles[period.index], [
        for (final plan in plans.where((e) => e['kind'] == period.name))
          Builder(
            builder: (context) {
              final elapsed = (plan['taskIds'] as List).fold<int>(
                0,
                (sum, id) => sum + (totals[id] ?? 0),
              );
              final goal = number(plan['minutes']) * 60000;
              return _ProgressRow(
                title: plan['title'],
                progress: elapsed / goal,
                detail:
                    '${elapsed == 0 ? '0 分钟' : durationText(elapsed)} / ${durationText(goal)}',
                onTap: () => edit(plan),
              );
            },
          ),
      ]);
    }

    Widget examCard(Json exam) {
      final date = beijingParseDate(exam['date'])!;
      final days = date.difference(today).inDays;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Material(
          color: p.ink,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => edit(exam),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 23, 22, 23),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exam['title'],
                          style: TextStyle(
                            color: p.card,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          dateText(date, year: true),
                          style: TextStyle(
                            color: p.card.withValues(alpha: .7),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: days > 0
                              ? '$days'
                              : days == 0
                              ? '今天'
                              : '已结束',
                          style: TextStyle(
                            fontSize: days > 0 ? 42 : 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (days > 0)
                          const TextSpan(
                            text: ' 天',
                            style: TextStyle(fontSize: 14),
                          ),
                      ],
                    ),
                    style: TextStyle(color: p.card),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PageLayout(
      storageKey: const PageStorageKey('plan-scroll'),
      header: PageHeader(
        title: '计划',
        action: HeaderAction(
          icon: Icons.add_rounded,
          label: '新建计划',
          onTap: edit,
        ),
      ),
      children: [
        if (plans.isEmpty)
          Surface(
            child: Column(
              children: [
                const EmptyHint('创建第一份计划', '设置学习时长、考试倒计时或长期项目'),
                FilledButton(onPressed: edit, child: const Text('新建计划')),
              ],
            ),
          ),
        for (final exam in exams.where(
          (e) => beijingParseDate(e['date'])!.isBefore(today) == false,
        ))
          examCard(exam),
        for (final period in _periods)
          if (plans.any((e) => e['kind'] == period.name)) goals(period),
        if (projects.isNotEmpty)
          group('长期项目', [
            for (final project in projects)
              Builder(
                builder: (context) {
                  final ids = (project['taskIds'] as List).toSet();
                  final tasks = state.tasks
                      .where((task) => ids.contains(task.id))
                      .toList();
                  final completed = tasks.where((t) => t.done).length;
                  return _ProgressRow(
                    title: project['title'],
                    progress: tasks.isEmpty ? 0 : completed / tasks.length,
                    detail: tasks.isEmpty
                        ? '重新关联待办'
                        : '$completed / ${tasks.length} 项',
                    onTap: () => edit(project),
                    tasks: tasks,
                    controller: controller,
                  );
                },
              ),
          ]),
        for (final exam in exams.where(
          (e) => beijingParseDate(e['date'])!.isBefore(today),
        ))
          examCard(exam),
      ],
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.title,
    required this.progress,
    required this.detail,
    required this.onTap,
    this.tasks = const [],
    this.controller,
  });
  final String title, detail;
  final double progress;
  final VoidCallback onTap;
  final List<FocusTask> tasks;
  final FocusController? controller;
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        detail,
                        textAlign: TextAlign.end,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                    ),
                    if (progress >= 1)
                      const Padding(
                        padding: EdgeInsets.only(left: 5),
                        child: Icon(Icons.check_circle_rounded, size: 16),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: progress.clamp(0, 1),
                  minHeight: 7,
                  color: p.ink,
                  backgroundColor: p.well,
                  borderRadius: BorderRadius.circular(8),
                ),
              ],
            ),
          ),
        ),
        for (final task in tasks)
          InkWell(
            onTap: () => controller!.command('doneTask', {'id': task.id}),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Icon(
                    task.done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: task.done ? p.ink : p.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      task.title,
                      style: TextStyle(
                        color: task.done ? p.muted : p.ink,
                        decoration: task.done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _PlanEditor extends StatefulWidget {
  final FocusController controller;
  final Json? plan;
  const _PlanEditor({required this.controller, this.plan});
  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  late final title = TextEditingController(text: widget.plan?['title']);
  late final hours = TextEditingController(
    text: goalHoursText(widget.plan?['minutes'] ?? 60),
  );
  late final tasks = (widget.plan?['taskIds'] as List? ?? [])
      .cast<String>()
      .toSet();
  late String kind = widget.plan?['kind'] ?? 'week';
  late DateTime date =
      beijingParseDate(widget.plan?['date'] ?? '') ??
      dayStart(beijingNow()).add(const Duration(days: 30));
  String? error;
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    hours.dispose();
    super.dispose();
  }

  Future<void> submit({bool delete = false}) async {
    if (busy) return;
    if (delete) {
      if (!await confirmAction(
            context,
            title: '删除计划？',
            copy: '关联的待办和专注记录会保留。',
            confirm: '删除',
            danger: true,
          ) ||
          !mounted)
        return;
    }
    final timed = kind != 'exam' && kind != 'project';
    final value = double.tryParse(hours.text) ?? 0;
    final maxHours = kind == 'day'
        ? 24
        : kind == 'week'
        ? 168
        : 744;
    final ids = widget.controller.state.tasks
        .where((t) => tasks.contains(t.id))
        .map((t) => t.id)
        .toList();
    if (!delete) {
      final issue = title.text.trim().isEmpty
          ? '请输入名称'
          : timed && (value < 1 / 60 || value > maxHours || !value.isFinite)
          ? '目标至少 1 分钟，最多 $maxHours 小时'
          : kind != 'exam' && ids.isEmpty
          ? '请选择关联待办'
          : null;
      if (issue != null) {
        setState(() => error = issue);
        return;
      }
    }
    setState(() => busy = true);
    final ok = await widget.controller.command(
      delete ? 'deletePlan' : 'savePlan',
      {
        'id': widget.plan?['id'] ?? '',
        if (!delete) ...{
          'title': title.text.trim(),
          'kind': kind,
          if (timed) 'minutes': (value * 60).round(),
          if (kind == 'exam') 'date': dayKey(date) else 'taskIds': ids,
        },
      },
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        error = '操作失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = AppColors.of(context);
    final section = kind == 'exam'
        ? 'exam'
        : kind == 'project'
        ? 'project'
        : 'goal';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              widget.plan == null ? '新建计划' : '编辑计划',
              trailing: widget.plan == null
                  ? null
                  : IconButton(
                      tooltip: '删除计划',
                      onPressed: busy ? null : () => submit(delete: true),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
            ),
            ChoiceBar<String>(
              values: const ['goal', 'project', 'exam'],
              selected: section,
              label: (v) => const {
                'goal': '时长目标',
                'project': '长期项目',
                'exam': '考试倒计时',
              }[v]!,
              onChanged: (v) => setState(() {
                kind = v == 'goal' ? 'week' : v;
                error = null;
              }),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: title,
              maxLength: 60,
              decoration: const InputDecoration(
                hintText: '计划名称',
                counterText: '',
              ),
            ),
            const SizedBox(height: 14),
            if (section == 'goal') ...[
              ChoiceBar<String>(
                values: const ['day', 'week', 'month'],
                selected: kind,
                label: (v) =>
                    const {'day': '每日', 'week': '每周', 'month': '每月'}[v]!,
                onChanged: (v) => setState(() => kind = v),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: hours,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  prefixText: '目标时长    ',
                  suffixText: '小时',
                ),
              ),
            ],
            if (section == 'exam')
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('考试日期'),
                trailing: Text(dateText(date, year: true)),
                onTap: () async {
                  final today = dayStart(beijingNow());
                  final picked = await showFocusCalendar(
                    context,
                    initialDate: date,
                    firstDate: date.isBefore(today) ? date : today,
                    lastDate: beijingCalendar(today.year + 30),
                    label: '考试日期',
                  );
                  if (mounted && picked != null) setState(() => date = picked);
                },
              )
            else ...[
              const SizedBox(height: 18),
              Text('关联待办', style: TextStyle(color: p.muted)),
              if (c.state.tasks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('请先在待办页添加任务'),
                ),
              for (final task in c.state.tasks)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(task.title),
                  value: tasks.contains(task.id),
                  onChanged: (v) => setState(() {
                    AppHaptics.selection();
                    if (v == true) {
                      tasks.add(task.id);
                    } else {
                      tasks.remove(task.id);
                    }
                  }),
                ),
            ],
            if (error != null)
              Text(error!, style: TextStyle(color: p.coralInk)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => submit(),
              child: Text(widget.plan == null ? '创建计划' : '保存修改'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'ctdp_ui.dart';
import 'focus_toggle.dart';
import 'models.dart';
import 'statistics.dart';
import 'task_progress.dart';

import 'focus_goal_dialog.dart';
import 'ui.dart';

part 'focus_dials.dart';

Future<void> toggleFocus(
  BuildContext context,
  FocusController controller, {
  FocusTask? task,
}) async {
  if (controller.busy || controller.goalPromptOpen) return;
  if (controller.state.ctdp.pending != null) {
    await showProtocolReview(context, controller);
    return;
  }
  final reservation = controller.state.ctdp.reservation;
  if (reservation != null && task != null && task.id != reservation['taskId']) {
    controller.message('请先处理当前预约，再切换任务');
    return;
  }
  final active = controller.state.active;
  if (active != null) {
    if (task != null && task.id != active.taskId) {
      controller.message('请先结束当前专注');
      return;
    }
    await controller.command(active.running ? 'pause' : 'resume', {
      'id': active.taskId,
    });
    if (context.mounted && controller.state.ctdp.pending != null)
      await showProtocolReview(context, controller);
    return;
  }

  final selected = task ?? controller.state.selected;
  if (selected == null) return;
  final protocol = controller.state.ctdp;
  if (!protocol.enabled && !controller.state.settings.promptFocusGoal) {
    await controller.command('start', {'id': selected.id});
    return;
  }
  controller.goalPromptOpen = true;
  try {
    final confirmed = await showInputDialog<String>(
      context: context,
      builder: (_) => FocusGoalDialog(
        task: selected,
        protocol: protocol.enabled ? protocol : null,
      ),
    );
    if (!context.mounted || confirmed == null) return;
    await controller.command('start', {'id': selected.id, 'goal': confirmed});
  } finally {
    controller.goalPromptOpen = false;
  }
}

Future<void> finishFocus(
  BuildContext context,
  FocusController controller,
) async {
  final before = controller.state;
  if (before.active == null) return;
  if (before.active!.protocol != null) {
    if (await controller.command('finish') && context.mounted)
      await showProtocolReview(context, controller);
    return;
  }
  final short = before.elapsedMs <= 10000;
  final yes = await confirmAction(
    context,
    title: short ? '结束这次专注？' : '保存这次专注？',
    copy: short
        ? '当前有效专注不超过 10 秒。结束时若仍不超过 10 秒，将不生成记录、不计入统计。'
        : '本次有效专注 ${durationText(before.elapsedMs)}。结束后会计入统计，随时可以开始下一次。',
    confirm: short ? '结束' : '结束并保存',
    danger: true,
  );
  if (yes && await controller.command('finish')) {
    controller.message(
      controller.state.sessions.length > before.sessions.length
          ? '专注已结束，记录已保存'
          : '有效专注不超过 10 秒，本次未计入统计',
    );
  }
}

Future<bool> _deleteTask(
  BuildContext context,
  FocusController c,
  FocusTask task,
) async {
  final confirmed = await confirmAction(
    context,
    title: '删除这个任务？',
    copy: '已有专注记录会保留在统计中。任务删除后不能撤销。',
    confirm: '删除任务',
    danger: true,
  );
  if (!context.mounted || !confirmed) return false;
  final ok = await c.command('deleteTask', {'id': task.id});
  if (ok) c.message('任务已删除，历史记录已保留');
  return ok;
}

class TodoPage extends StatefulWidget {
  final FocusController controller;
  final VoidCallback onContinued;
  const TodoPage({
    super.key,
    required this.controller,
    required this.onContinued,
  });
  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> with TickerProviderStateMixin {
  bool showDone = false;
  final _finishing = <String, ({int index, AnimationController motion})>{};

  @override
  void dispose() {
    for (final row in _finishing.values) {
      row.motion.dispose();
    }
    super.dispose();
  }

  Future<void> _toggleTask(FocusTask task, int? index) async {
    if (c.busy || _finishing.containsKey(task.id)) return;
    final animate =
        index != null && !task.done && !MediaQuery.disableAnimationsOf(context);
    if (animate) {
      _finishing[task.id] = (
        index: index,
        motion: AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 320),
        ),
      );
    }
    final ok = await c.command('doneTask', {'id': task.id});
    if (!mounted || !animate) return;
    // Commit immediately. Only the outgoing visual row waits for the animation.
    final motion = _finishing[task.id]!.motion;
    if (ok) await motion.forward();
    if (!mounted) return;
    setState(() => _finishing.remove(task.id));
    motion.dispose();
  }

  FocusController get c => widget.controller;
  void _openEditor([FocusTask? task]) {
    if (c.busy) return;
    c.feedback();
    showInputSheet<void>(
      context: context,
      builder: (_) => TaskEditor(controller: c, task: task),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = c.state, p = AppColors.of(context), now = beijingNow();
    final stats = c.statistics;
    final goalMs = s.settings.goal * 60000;
    final ratio = (stats.today / goalMs).clamp(0.0, 1.0);
    final tasks = s.tasks.where((t) => !t.done).toList();
    final done = s.tasks
        .where((t) => t.done && !_finishing.containsKey(t.id))
        .toList();
    for (final task in s.tasks.where(
      (t) => t.done && _finishing.containsKey(t.id),
    )) {
      tasks.insert(_finishing[task.id]!.index.clamp(0, tasks.length), task);
    }
    return PageLayout(
      storageKey: const PageStorageKey('todo-scroll'),
      header: PageHeader(
        title: dateText(now),
        titleSuffix: '星期${'一二三四五六日'[now.weekday - 1]}',
        action: HeaderAction(
          icon: Icons.add_rounded,
          label: '添加学习任务',
          onTap: _openEditor,
        ),
      ),
      children: [
        if (s.ctdp.enabled) ...[
          CtdpCard(controller: c, onStart: () => toggleFocus(context, c)),
          const SizedBox(height: 12),
        ],
        Surface(
          key: const ValueKey('today-focus'),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 56,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: ratio,
                      semanticsLabel: '今日目标进度',
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      backgroundColor: p.well,
                      color: ratio >= 1 ? p.done : p.ink,
                    ),
                    Center(
                      child: Text(
                        '${(100 * stats.today ~/ goalMs).clamp(0, 100)}%',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '今日专注',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          '连续 ${stats.streak} 天',
                          style: TextStyle(color: p.muted, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: HoursMinutesText(
                            milliseconds: stats.today,
                            numberSize: 22,
                            unitSize: 11,
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                        Text(
                          '目标 ${goalHoursText(s.settings.goal)} 小时',
                          style: TextStyle(fontSize: 11, color: p.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (s.ctdp.enabled && s.active == null)
          if (c.followUps.latestAvailable(s) case final record?) ...[
            const SizedBox(height: 12),
            ResumeTaskCard(
              controller: c,
              record: record,
              onStarted: widget.onContinued,
            ),
          ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SectionTitle(
            '待办',
            fontSize: 17,
            spacing: 10,
            trailing: Text(
              '${tasks.length} 个任务',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ),
        ),
        if (tasks.isEmpty)
          Surface(
            child: s.tasks.isEmpty
                ? const EmptyHint('暂无待办', '点击右上角 ＋ 添加学习任务')
                : const Text('待办已全部完成', textAlign: TextAlign.center),
          ),
      ],
      slivers: [
        SliverReorderableList(
          itemCount: tasks.length,
          onReorderStart: (_) => c.feedback(),
          onReorderItem: (from, to) {
            if (from == to || c.busy || _finishing.isNotEmpty) return;
            final ids = tasks.map((t) => t.id).toList();
            ids.insert(to, ids.removeAt(from));
            c.command('sortTasks', {'ids': ids});
          },
          proxyDecorator: (child, index, animation) => Material(
            color: Colors.transparent,
            child: ScaleTransition(
              scale: Tween(begin: 1.0, end: 1.025).animate(animation),
              child: child,
            ),
          ),
          itemBuilder: (_, index) => _entry(
            tasks[index],
            stats,
            index: index,
            draggable: tasks.length > 1,
          ),
        ),
        if (done.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                c.feedback();
                setState(() => showDone = !showDone);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Text(
                      '已完成 ${done.length}',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      showDone
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: p.muted,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showDone)
            SliverList.builder(
              itemCount: done.length,
              itemBuilder: (_, index) => _entry(done[index], stats),
            ),
        ],
      ],
    );
  }

  Widget _entry(
    FocusTask task,
    FocusStatistics stats, {
    int? index,
    bool draggable = false,
  }) {
    if (task.done && index != null) {
      final motion = _finishing[task.id]!.motion;
      return AnimatedBuilder(
        key: ValueKey(task.id),
        animation: motion,
        builder: (context, _) {
          final t = motion.value;
          final fade = const Interval(
            .50,
            1,
            curve: Curves.easeInOut,
          ).transform(t);
          return ClipRect(
            child: Align(
              heightFactor: 1 - fade,
              child: Opacity(
                opacity: 1 - fade,
                child: Transform.scale(
                  scale: 1 - .035 * Curves.easeOutBack.transform(t),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IgnorePointer(
                      child: Surface(
                        radius: _taskRadius,
                        padding: EdgeInsets.zero,
                        child: _taskRow(
                          context,
                          task,
                          stats.durationForTask(task.id),
                          draggable ? index : null,
                          completion: t,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    }
    final locked =
        c.state.active?.taskId == task.id ||
        c.state.ctdp.reservation?['taskId'] == task.id;
    return Padding(
      key: ValueKey(task.id),
      padding: const EdgeInsets.only(bottom: 10),
      child: _TaskSwipe(
        taskId: task.id,
        direction: locked
            ? DismissDirection.none
            : task.done
            ? DismissDirection.endToStart
            : DismissDirection.horizontal,
        confirmDismiss: (direction) async {
          if (c.busy) return false;
          if (direction == DismissDirection.startToEnd) {
            await c.command('doneTask', {'id': task.id});
          } else {
            await _deleteTask(context, c, task);
          }
          // The controller owns removal and the completed section.
          return false;
        },
        child: _taskRow(
          context,
          task,
          stats.durationForTask(task.id),
          draggable ? index : null,
          taskIndex: index,
        ),
      ),
    );
  }

  Widget _taskRow(
    BuildContext context,
    FocusTask task,
    int total,
    int? dragIndex, {
    double? completion,
    int? taskIndex,
  }) {
    final s = c.state, p = AppColors.of(context);
    final active = s.active?.taskId == task.id;
    final running = active && s.active!.running;
    final mode = s.ctdp.enabled ? s.ctdp.focusMode : task.mode;
    final minutes = s.ctdp.enabled ? s.ctdp.focusMinutes : task.minutes;
    final timing = mode == 'up' ? '正计时' : '倒计时 $minutes 分钟';
    final history = total > 0
        ? '  ·  累计 ${durationText(total).replaceAll(" ", "")}'
        : '';
    final locked = active || s.ctdp.reservation?['taskId'] == task.id;
    return Padding(
      padding: EdgeInsets.fromLTRB(dragIndex == null ? 18 : 4, 9, 6, 9),
      child: Row(
        children: [
          if (dragIndex != null)
            ReorderableDelayedDragStartListener(
              index: dragIndex,
              enabled: !c.busy && _finishing.isEmpty,
              child: SizedBox(
                width: 36,
                height: 48,
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 18,
                  color: p.muted.withValues(alpha: .55),
                  semanticLabel: '长按拖动${task.title}',
                ),
              ),
            ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: task.done
                  ? null
                  : () => c.command('select', {'id': task.id}),
              onLongPress: () {
                if (locked) {
                  c.message(active ? '请先结束该任务的专注' : '请先处理该任务的预约');
                  return;
                }
                _openEditor(task);
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      decoration: task.done ? TextDecoration.lineThrough : null,
                      color: task.done
                          ? p.blend(0xff949494, 0xff929292)
                          : p.ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!task.done || completion != null) ...[
                    const SizedBox(height: 4),
                    if (active)
                      _TaskTimer(controller: c, history: history)
                    else
                      Text(
                        '$timing$history',
                        style: TextStyle(fontSize: 11, color: p.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (!task.done || completion != null)
            IconButton(
              tooltip: running
                  ? '暂停${task.title}'
                  : active
                  ? '继续${task.title}'
                  : '开始${task.title}',
              onPressed: c.busy
                  ? null
                  : () => toggleFocus(context, c, task: task),
              icon: RoundedPlayIcon(
                progress: running ? 1 : 0,
                color: p.ink,
                size: 27,
              ),
            ),
          IconButton(
            tooltip: task.done ? '恢复${task.title}' : '完成${task.title}',
            onPressed: locked || c.busy
                ? null
                : () => _toggleTask(task, taskIndex),
            icon: task.done
                ? Transform.scale(
                    scale: completion == null
                        ? 1
                        : .55 +
                              .45 *
                                  Curves.easeOutBack.transform(
                                    (completion * 2.5).clamp(0.0, 1.0),
                                  ),
                    child: Container(
                      width: 23,
                      height: 23,
                      decoration: BoxDecoration(
                        color: p.done,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  )
                : Icon(
                    Icons.circle_outlined,
                    size: 24,
                    color: locked ? p.line : p.blend(0xffc7c7c7, 0xff666666),
                  ),
          ),
        ],
      ),
    );
  }
}

const _taskRadius = 21.0;

class _TaskTimer extends StatelessWidget {
  const _TaskTimer({required this.controller, required this.history});
  final FocusController controller;
  final String history;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final running = controller.state.active?.running == true;
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: running ? p.done : p.muted,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ListenableBuilder(
            listenable: controller.timerTicks,
            builder: (_, _) {
              final s = controller.state;
              final time = clockText(s.clockMs, countdown: s.countingDown);
              final label = !running
                  ? '已暂停'
                  : s.countingDown
                  ? '剩余'
                  : '已用';
              return Text.rich(
                TextSpan(
                  text:
                      '$label ${time.startsWith('00:') ? time.substring(3) : time}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  children: [
                    if (history.isNotEmpty)
                      TextSpan(
                        text: history,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.normal,
                          color: p.muted,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TaskSwipe extends StatefulWidget {
  const _TaskSwipe({
    required this.taskId,
    required this.direction,
    required this.confirmDismiss,
    required this.child,
  });

  final String taskId;
  final DismissDirection direction;
  final ConfirmDismissCallback confirmDismiss;
  final Widget child;

  @override
  State<_TaskSwipe> createState() => _TaskSwipeState();
}

class _TaskSwipeState extends State<_TaskSwipe> {
  static const _actionWidth = 68.0;
  static const _minCardWidth = 208.0;
  double _progress = 0;

  @override
  Widget build(BuildContext context) {
    final deleting = _progress < 0;
    final cardColor = AppColors.of(context).card;
    return LayoutBuilder(
      builder: (_, constraints) {
        final width = constraints.maxWidth;
        final distance = width * _progress.abs();
        final arc = Radius.elliptical(math.min(22.0, distance), 33);
        // Keep both controls visible until the icon is fully revealed, then
        // slide the row off screen without squeezing the text any further.
        final inset = math.min(
          distance,
          (width - _minCardWidth).clamp(0.0, _actionWidth),
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(_taskRadius),
          child: Stack(
            children: [
              // Paint under the arc, but keep color away from the opposite corners.
              if (_progress != 0)
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  start: deleting ? null : 0,
                  end: deleting ? 0 : null,
                  width: math.min(width, distance + _actionWidth),
                  child: ColoredBox(
                    key: ValueKey('swipe-action-${widget.taskId}'),
                    color: deleting
                        ? const Color(0xffcf4646)
                        : const Color(0xff388956),
                    child: Align(
                      alignment: deleting
                          ? AlignmentDirectional.centerEnd
                          : AlignmentDirectional.centerStart,
                      child: SizedBox(
                        width: _actionWidth,
                        child: Icon(
                          deleting
                              ? Icons.delete_outline_rounded
                              : Icons.check_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              Dismissible(
                key: ValueKey('swipe-${widget.taskId}'),
                direction: widget.direction,
                confirmDismiss: widget.confirmDismiss,
                onUpdate: (details) {
                  final value = details.direction == DismissDirection.endToStart
                      ? -details.progress
                      : details.progress;
                  if (_progress != value) setState(() => _progress = value);
                },
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: deleting ? inset : 0,
                    end: deleting ? 0 : inset,
                  ),
                  child: DecoratedBox(
                    key: ValueKey('swipe-card-${widget.taskId}'),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadiusDirectional.horizontal(
                        start: deleting ? Radius.zero : arc,
                        end: deleting ? arc : Radius.zero,
                      ),
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class ClockDigits extends StatelessWidget {
  final FocusState state;
  final double size;
  final bool centered;
  const ClockDigits({
    super.key,
    required this.state,
    this.size = 58,
    this.centered = false,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '${state.countingDown ? '倒计时' : '正计时'} ${clockText(state.clockMs, countdown: state.countingDown)}',
    child: SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: centered || size >= 85
            ? Alignment.center
            : Alignment.centerLeft,
        child: Text(
          clockText(
            state.clockMs,
            countdown: state.countingDown,
          ).replaceFirst(RegExp(r"^00:"), ""),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            height: 1.1,
            letterSpacing: -2.4,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ),
  );
}

class _RainMarker extends CustomPainter {
  const _RainMarker(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..color = ink;
    canvas.drawCircle(const Offset(15, 12), 11.5, brush);
    canvas.drawCircle(const Offset(29, 15), 8.5, brush);
    canvas.drawRect(const Rect.fromLTRB(15, 14, 29, 23.5), brush);
    for (final d in const [
      Offset(13, 28),
      Offset(21, 31),
      Offset(29, 28),
      Offset(15, 36),
      Offset(27, 36),
    ]) {
      canvas.drawCircle(d, 1.6, brush);
    }
  }

  @override
  bool shouldRepaint(_RainMarker old) => old.ink != ink;
}

class FocusScreen extends StatefulWidget {
  final FocusController controller;
  final bool compact;
  final VoidCallback? onToggleControls;
  final Key? dialKey;
  final Animation<double>? deskTransition;
  const FocusScreen({
    super.key,
    required this.controller,
    this.compact = false,
    this.onToggleControls,
    this.dialKey,
    this.deskTransition,
  });
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  final taskButton = GlobalKey();
  final styleButton = GlobalKey();

  FocusController get controller => widget.controller;

  void edit([FocusTask? task]) {
    if (controller.busy) return;
    if (task != null && controller.state.ctdp.reservation?['taskId'] == task.id)
      return;
    showInputSheet<void>(
      context: context,
      builder: (_) => TaskEditor(controller: controller, task: task),
    );
  }

  Future<void> _showStyleMenu() async {
    final anchor = styleButton.currentContext;
    if (anchor == null || controller.busy) return;
    final palette = AppColors.of(context);
    final fontSize = MediaQuery.textScalerOf(context).scale(14);
    final width = (fontSize * 4 + 42).clamp(112.0, 184.0);
    final extent = math.max(34.0, fontSize + 14);
    final height = math.min(
      extent * 4.6,
      MediaQuery.sizeOf(context).height * .65,
    );
    var persistence = Future<void>.value();

    await showMenu<void>(
      context: anchor,
      semanticLabel: '时钟样式',
      positionBuilder: (ctx, _) => _dropdownAnchor(anchor, ctx, width: width),
      color: palette.card,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black12,
      elevation: 5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.line),
      ),
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints.tightFor(width: width),
      menuPadding: EdgeInsets.zero,
      items: [
        _DialStyleWheel(
          initial: controller.state.settings.dial,
          height: height,
          extent: extent,
          onSettled: (style) {
            persistence = persistence.then((_) async {
              if (mounted && controller.state.settings.dial != style) {
                await controller.command('setting', {
                  'key': 'dial',
                  'value': style.name,
                });
              }
            });
            unawaited(persistence);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([controller, controller.timerTicks]),
    builder: (context, _) {
      final c = controller,
          s = c.state,
          active = s.active,
          p = AppColors.of(context);
      final running = active?.running == true;
      final pending = s.ctdp.pending != null;
      final selected = s.selected;
      final title = active?.title ?? selected?.title ?? '选择学习任务';
      final goal = active?.goal ?? '';
      final canEdit = active == null && !pending && !c.busy;

      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220);
      void choose() => selectTask(taskButton.currentContext!, c, edit);
      final style = s.settings.dial;
      final cloud = active != null && style == DialStyle.rain;
      void switchDial() {
        if (!c.busy)
          c.command('setting', {
            'key': 'dial',
            'value': cloud ? 'digits' : 'rain',
          });
      }

      final custom = style != DialStyle.rain && style != DialStyle.digits;
      final headline = pending
          ? '等待判定'
          : goal.isNotEmpty
          ? goal
          : active == null
          ? c.statistics.today == 0
                ? '开启今日专注'
                : '今日已专注 ${durationText(c.statistics.today)}'
          : running
          ? ''
          : '已暂停';
      final header = Row(
        children: [
          IconButton(
            key: styleButton,
            tooltip: '时钟样式',
            onPressed: c.busy ? null : _showStyleMenu,
            icon: Icon(style.icon, size: 23, color: p.ink),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(48),
              backgroundColor: Colors.transparent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                key: taskButton,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(74, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  side: BorderSide(color: p.line),
                  disabledForegroundColor: p.ink,
                ),
                onPressed: canEdit ? choose : null,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      );
      final toggle = FocusToggleButton(
        size: active == null ? 78 : 60,
        running: running,
        label: pending
            ? '处理判定'
            : active == null
            ? '开始专注'
            : running
            ? '暂停专注'
            : '继续专注',
        onTap: c.busy
            ? null
            : () {
                if (selected == null && active == null && !pending) {
                  choose();
                } else {
                  toggleFocus(context, c);
                }
              },
      );
      final buttons = active == null || pending
          ? toggle
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: p.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    tooltip: custom
                        ? '更换表盘'
                        : cloud
                        ? '切换数字时钟'
                        : '切换雨云进度',
                    style: IconButton.styleFrom(
                      backgroundColor: p.well,
                      foregroundColor: p.ink,
                      minimumSize: const Size(58, 46),
                    ),
                    onPressed: custom ? _showStyleMenu : switchDial,
                    icon: Icon(
                      custom
                          ? Icons.tune_rounded
                          : cloud
                          ? Icons.schedule_rounded
                          : Icons.water_drop_outlined,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 8),
                  toggle,
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: s.settings.sound ? '关闭完成提醒' : '开启完成提醒',
                    style: IconButton.styleFrom(
                      backgroundColor: p.well,
                      foregroundColor: s.settings.sound ? p.ink : p.muted,
                      minimumSize: const Size(58, 46),
                    ),
                    onPressed: c.busy
                        ? null
                        : () => c.command('setting', {
                            'key': 'sound',
                            'value': !s.settings.sound,
                          }),
                    icon: Icon(
                      s.settings.sound
                          ? Icons.music_note_rounded
                          : Icons.music_off_rounded,
                      size: 22,
                    ),
                  ),
                ],
              ),
            );
      final label = cloud
          ? '${clockText(s.clockMs, countdown: s.countingDown).replaceFirst(RegExp(r"^00:"), "")}  ·  ${(s.focusProgress * 100).floor()}%'
          : (s.countingDown ? '倒计时' : '正计时');
      final modeEditable =
          canEdit &&
          selected != null &&
          !s.ctdp.enabled &&
          s.ctdp.reservation == null;
      final dial = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: active == null || custom ? null : switchDial,
            child: SizedBox(
              key: widget.dialKey,
              height: custom ? 218 : 112,
              // The moving dial owns the whole transition. Never crossfade two clocks.
              child: AnimatedBuilder(
                animation: widget.deskTransition ?? kAlwaysDismissedAnimation,
                builder: (_, child) => Opacity(
                  opacity: (widget.deskTransition?.value ?? 0) == 0 ? 1 : 0,
                  child: child,
                ),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: duration,
                    child: custom
                        ? FocusDial(state: s, key: ValueKey(style))
                        : cloud
                        ? _RainProgress(
                            progress: s.focusProgress,
                            duration: duration,
                          )
                        : ClockDigits(state: s, size: 82, centered: true),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(94, 39),
              backgroundColor: p.well,
              foregroundColor: p.muted,
              disabledForegroundColor: p.muted,
            ),
            onPressed: modeEditable
                ? () => edit(selected)
                : active != null && !custom
                ? switchDial
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                if (modeEditable) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more_rounded, size: 17),
                ],
              ],
            ),
          ),
        ],
      );
      final controls = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(duration: duration, child: buttons),
          if (active != null && !widget.compact && !pending)
            TextButton.icon(
              onPressed: c.busy ? null : () => finishFocus(context, c),
              style: TextButton.styleFrom(foregroundColor: p.dangerInk),
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('结束并保存'),
            ),
        ],
      );
      return Material(
        color: p.card,
        child: SafeArea(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: running ? widget.onToggleControls : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
              child: Column(
                children: [
                  header,
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final height = bounds.maxHeight;
                        if (bounds.maxWidth >= 400 && height < 350) {
                          return Row(
                            children: [
                              Expanded(
                                flex: 6,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    children: [
                                      if (headline.isNotEmpty)
                                        Text(
                                          headline,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      Expanded(
                                        child: Center(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: SizedBox(
                                              width: bounds.maxWidth * .53,
                                              child: dial,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 5,
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: controls,
                                  ),
                                ),
                              ),
                            ],
                          );
                        }
                        final dialTop = (height * (custom ? .18 : .325)).clamp(
                          78.0,
                          285.0,
                        );
                        final bottom = widget.compact
                            ? (height * .083).clamp(24.0, 84.0)
                            : 26.0;
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: height),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  children: [
                                    SizedBox(
                                      height: dialTop,
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            top: 20,
                                          ),
                                          child: headline.isEmpty
                                              ? null
                                              : Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 20,
                                                        vertical: 9,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: p.well,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          21,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    headline,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: p.muted,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                    dial,
                                    const SizedBox(height: 28),
                                  ],
                                ),
                                Padding(
                                  padding: EdgeInsets.only(bottom: bottom),
                                  child: controls,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _RainProgress extends StatelessWidget {
  final double progress;
  final Duration duration;
  final Color? ink;
  const _RainProgress({
    required this.progress,
    required this.duration,
    this.ink,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return FractionallySizedBox(
      widthFactor: .87,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress),
        duration: duration,
        builder: (_, value, __) => LayoutBuilder(
          builder: (_, bounds) {
            const marker = 42.0;
            final position = (bounds.maxWidth * value - marker / 2).clamp(
              0.0,
              bounds.maxWidth - marker,
            );
            return SizedBox(
              height: 76,
              child: Stack(
                children: [
                  Positioned(
                    top: 6,
                    left: position,
                    child: CustomPaint(
                      size: const Size(marker, marker),
                      painter: _RainMarker(ink ?? p.ink),
                    ),
                  ),
                  Positioned(
                    top: 56,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      borderRadius: BorderRadius.circular(5),
                      minHeight: 8,
                      value: value,
                      color: ink ?? p.ink,
                      backgroundColor: ink?.withValues(alpha: .12) ?? p.well,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

RelativeRect _dropdownAnchor(
  BuildContext anchor,
  BuildContext menuContext, {
  double? width,
}) {
  final overlay =
      Navigator.of(menuContext).overlay!.context.findRenderObject()
          as RenderBox;
  final button = anchor.mounted
      ? anchor.findRenderObject() as RenderBox?
      : null;
  if (button == null || !button.attached || !button.hasSize) {
    return RelativeRect.fromSize(Rect.zero, overlay.size);
  }
  final left = width == null ? 0.0 : (button.size.width - width) / 2;
  final topLeft = button.localToGlobal(
    Offset(left, button.size.height + 6),
    ancestor: overlay,
  );
  return RelativeRect.fromSize(
    topLeft & Size(width ?? button.size.width, 0),
    overlay.size,
  );
}

Future<void> selectTask(
  BuildContext context,
  FocusController c,
  void Function([FocusTask?]) onEditor,
) async {
  if (c.state.active != null) {
    c.message('请先结束当前专注，再切换任务');
    return;
  }
  if (!c.state.tasks.any((t) => !t.done)) {
    onEditor();
    return;
  }
  final current = c.state.selected;
  final p = AppColors.of(context);
  final result = await showMenu<String>(
    context: context,
    semanticLabel: '选择学习任务',
    positionBuilder: (ctx, _) => _dropdownAnchor(context, ctx),
    color: p.card,
    surfaceTintColor: Colors.transparent,
    elevation: 6,
    shadowColor: Colors.black26,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: p.line),
    ),
    clipBehavior: Clip.antiAlias,
    constraints: BoxConstraints.tightFor(
      width: 200,
    ).copyWith(maxHeight: MediaQuery.sizeOf(context).height * .5),
    menuPadding: const EdgeInsets.all(6),
    items: [
      for (final t in c.state.tasks.where((t) => !t.done))
        PopupMenuItem(
          value: t.id,
          height: 44,
          padding: EdgeInsets.zero,
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: current?.id == t.id ? p.well : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (current?.id == t.id)
                  Icon(Icons.check_rounded, size: 18, color: p.ink),
              ],
            ),
          ),
        ),
    ],
  );
  if (result != null && context.mounted && current?.id != result) {
    await c.command('select', {'id': result});
  }
}

class TaskEditor extends StatefulWidget {
  final FocusController controller;
  final FocusTask? task;
  const TaskEditor({super.key, required this.controller, required this.task});

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.task?.title ?? '');
  late String mode = widget.task?.mode ?? 'down';
  late final minutes = TextEditingController(
    text: '${widget.task?.minutes ?? 25}',
  );
  bool saving = false;

  @override
  void dispose() {
    title.dispose();
    minutes.dispose();

    super.dispose();
  }

  Future<void> _save() async {
    if (saving || !form.currentState!.validate()) return;
    final task = widget.task;
    final total = int.tryParse(minutes.text) ?? task?.minutes ?? 25;
    setState(() => saving = true);
    final ok = await widget.controller.command('saveTask', {
      'id': task?.id ?? '',
      'title': title.text.trim(),
      'minutes': total.clamp(1, 720),
      'mode': mode,
      'color': task?.color ?? '#087dff',
      'icon': task?.icon ?? 'book',
    });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      widget.controller.message(task == null ? '任务已创建' : '任务已更新');
    } else {
      setState(() => saving = false);
    }
  }

  Future<void> _delete() async {
    FocusScope.of(context).unfocus();
    if (await _deleteTask(context, widget.controller, widget.task!) && mounted)
      Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.task == null;
    const label = TextStyle(fontSize: 13);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                creating ? '新建学习任务' : '编辑当前任务',
                spacing: 6,
                trailing: creating
                    ? const SizedBox(height: 48)
                    : IconButton(
                        tooltip: '删除任务',
                        onPressed: saving ? null : _delete,
                        color: AppColors.of(context).dangerInk,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 21,
                        ),
                      ),
              ),
              const Text('任务名称', style: label),
              const SizedBox(height: 9),
              TextFormField(
                controller: title,
                maxLength: 40,
                textInputAction: mode == 'down'
                    ? TextInputAction.next
                    : TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: '例如：读完一章书',
                  counterText: '',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? '请输入任务名称' : null,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '开启正计时',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Switch(
                    value: mode == 'up',
                    onChanged: saving
                        ? null
                        : (up) {
                            widget.controller.feedback();
                            setState(() => mode = up ? 'up' : 'down');
                          },
                  ),
                ],
              ),
              if (mode == 'down') ...[
                const SizedBox(height: 22),
                const Text('倒计时时长（1–720 分钟）', style: label),
                const SizedBox(height: 9),
                TextFormField(
                  controller: minutes,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w600,
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return n == null || n < 1 || n > 720
                        ? '请输入 1–720 分钟'
                        : null;
                  },
                ),
              ],
              const SizedBox(height: 22),
              FilledButton(
                onPressed: saving ? null : _save,
                child: Text(
                  saving
                      ? '保存中…'
                      : creating
                      ? '创建任务'
                      : '保存修改',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'controller.dart';
import 'ctdp_timeline.dart';
import 'models.dart';
import 'task_follow_up.dart';
import 'task_progress.dart';
import 'ui.dart';

class CtdpHistoryPage extends StatefulWidget {
  const CtdpHistoryPage({super.key, required this.controller});

  final FocusController controller;

  @override
  State<CtdpHistoryPage> createState() => _CtdpHistoryPageState();
}

class _CtdpHistoryPageState extends State<CtdpHistoryPage> {
  TimelineChain _historyFilter = TimelineChain.all;
  FocusController get c => widget.controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      maintainBottomViewPadding: true,
      child: AnimatedBuilder(
        animation: c,
        builder: (context, _) => PageLayout(
          storageKey: const PageStorageKey('ctdp-history-scroll'),
          header: PageHeader(
            title: 'CTDP 历史',
            leading: HeaderAction(
              label: '返回',
              icon: Icons.arrow_back_rounded,
              onTap: () => Navigator.pop(context),
            ),
          ),
          children: _history(TaskFollowUps(c.state)),
        ),
      ),
    ),
  );

  void _setChainFilter(TimelineChain filter) {
    if (filter == _historyFilter) return;
    c.feedback();
    setState(() => _historyFilter = filter);
  }

  Future<void> _continueTask(FocusSession record) async {
    if (await continueFocusTask(context, c, record) &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  List<Widget> _history(TaskFollowUps followUps) {
    final data = c.state.ctdp;
    final p = AppColors.of(context);
    final showAll = _historyFilter == TimelineChain.all;
    return [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _score(TimelineChain.main, data.mainCount, data.mainBest),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _score(TimelineChain.aux, data.auxCount, data.auxBest),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SectionTitle(
        '链条时间线',
        fontSize: 16,
        fontWeight: FontWeight.w600,
        spacing: 6,
        trailing: Semantics(
          selected: showAll,
          child: TextButton(
            key: const ValueKey('ctdp-history-all'),
            onPressed: () => _setChainFilter(TimelineChain.all),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              foregroundColor: showAll ? p.blueText : p.muted,
              backgroundColor: showAll ? p.blueSoft : p.well,
              shape: const StadiumBorder(),
              enableFeedback: false,
            ),
            child: Text(
              TimelineChain.all.label,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
      ProtocolTimeline(
        data: data,
        filter: _historyFilter,
        controller: c,
        followUps: followUps,
        onContinueTask: _continueTask,
      ),
    ];
  }

  Widget _score(TimelineChain filter, int count, int best) {
    final p = AppColors.of(context);
    final selected = _historyFilter == filter;
    return Semantics(
      button: true,
      selected: selected,
      child: Surface(
        radius: 26,
        padding: EdgeInsets.zero,
        child: Material(
          color: selected ? p.blueSoft : p.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: selected
                ? BorderSide(color: p.blue.withValues(alpha: p.dark ? .6 : .3))
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('ctdp-history-${filter.name}'),
            enableFeedback: false,
            onTap: () => _setChainFilter(filter),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          filter.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: selected ? p.blueText : p.muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? p.blueText : p.muted,
                        size: 15,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '#$count',
                      style: const TextStyle(
                        fontSize: 31,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '历史最长 $best',
                    style: TextStyle(fontSize: 10, color: p.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

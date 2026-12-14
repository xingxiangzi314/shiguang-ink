import 'package:flutter/material.dart';

import 'models.dart';
import 'ui.dart';

Future<DateTime?> showFocusCalendar(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String label = '选择统计日期',
}) => showModalBottomSheet<DateTime>(
  context: context,
  sheetAnimationStyle: focusModalStyle(context),
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: false,
  builder: (_) => _FocusCalendar(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    label: label,
  ),
);

class _FocusCalendar extends StatefulWidget {
  const _FocusCalendar({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.label,
  });

  final DateTime initialDate, firstDate, lastDate;
  final String label;

  @override
  State<_FocusCalendar> createState() => _FocusCalendarState();
}

class _FocusCalendarState extends State<_FocusCalendar> {
  late final first = _day(widget.firstDate);
  late final last = _day(widget.lastDate);
  final today = _day(beijingNow());
  late DateTime selected = _initialSelection();
  late int page = _pageOf(selected);
  late final pager = PageController(initialPage: page);

  static DateTime _day(DateTime date) =>
      beijingCalendar(date.year, date.month, date.day);

  DateTime _initialSelection() {
    final date = _day(widget.initialDate);
    if (date.isBefore(first)) return first;
    if (date.isAfter(last)) return last;
    return date;
  }

  int _pageOf(DateTime date) => DateUtils.monthDelta(first, date);

  bool _available(DateTime date) =>
      !date.isBefore(first) && !date.isAfter(last);

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  void _jumpToDate(DateTime date) {
    setState(() => selected = _day(date));
    pager.jumpToPage(_pageOf(selected));
  }

  Future<void> _enterDate() async {
    final form = GlobalKey<FormState>();
    final date = await showInputDialog<DateTime>(
      context: context,
      builder: (ctx) {
        void submit() {
          final state = form.currentState;
          if (state != null && state.validate()) state.save();
        }

        return AlertDialog(
          scrollable: true,
          title: const Text('输入日期'),
          content: Form(
            key: form,
            child: DialogAutofocus(
              builder: (node) => InputDatePickerFormField(
                initialDate: selected,
                firstDate: first,
                lastDate: last,
                focusNode: node,
                onDateSubmitted: (_) => submit(),
                onDateSaved: (date) => Navigator.pop(ctx, date),
              ),
            ),
          ),
          actions: [
            DialogActions(
              primaryLabel: '确定',
              onPrimary: submit,
              onSecondary: () => Navigator.pop(ctx),
            ),
          ],
        );
      },
    );
    if (date != null && mounted) _jumpToDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final monthCount = _pageOf(last) + 1;
    final month = beijingCalendar(first.year, first.month + page);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeader(
              title: '${month.month}月',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: '输入日期',
                    child: TextButton(
                      onPressed: _enterDate,
                      child: Text('${month.year}年'),
                    ),
                  ),
                  HeaderAction(
                    icon: Icons.chevron_left_rounded,
                    label: '上个月',
                    onTap: page == 0 ? null : () => pager.jumpToPage(page - 1),
                  ),
                  HeaderAction(
                    icon: Icons.chevron_right_rounded,
                    label: '下个月',
                    onTap: page + 1 == monthCount
                        ? null
                        : () => pager.jumpToPage(page + 1),
                  ),
                ],
              ),
              subtitle: widget.label,
            ),
            Row(
              children: [
                for (final weekday in ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        weekday,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    ),
                  ),
              ],
            ),
            LayoutBuilder(
              builder: (context, bounds) => SizedBox(
                height: 6 * (bounds.maxWidth / 7).clamp(40.0, 62.0),
                child: PageView.builder(
                  controller: pager,
                  onPageChanged: (value) => setState(() => page = value),
                  itemCount: monthCount,
                  itemBuilder: (context, index) => _monthGrid(
                    p,
                    beijingCalendar(first.year, first.month + index),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _available(today) ? () => _jumpToDate(today) : null,
                child: const Text('今天'),
              ),
            ),
            DialogActions(
              primaryLabel: '确定',
              onPrimary: () => Navigator.pop(context, selected),
              onSecondary: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _monthGrid(AppColors colors, DateTime month) {
    final leading = month.weekday - DateTime.monday;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    return Column(
      children: [
        for (var week = 0; week < 6; week++)
          Expanded(
            child: Row(
              children: [
                for (
                  var day = week * 7 - leading + 1;
                  day <= week * 7 - leading + 7;
                  day++
                )
                  Expanded(
                    child: day < 1 || day > days
                        ? const SizedBox.shrink()
                        : _dateCell(
                            colors,
                            beijingCalendar(month.year, month.month, day),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dateCell(AppColors p, DateTime date) {
    final enabled = _available(date), chosen = date == selected;
    final color = chosen
        ? p.card
        : enabled
        ? p.ink
        : p.muted.withValues(alpha: .55);
    final shape = BorderRadius.circular(13);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        label: dateText(date, year: true),
        button: true,
        enabled: enabled,
        selected: chosen,
        child: Material(
          color: chosen ? p.ink : Colors.transparent,
          animationDuration: Duration.zero,
          shape: RoundedRectangleBorder(
            borderRadius: shape,
            side: date == today && enabled && !chosen
                ? BorderSide(color: p.muted)
                : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: shape,
            onTap: enabled ? () => setState(() => selected = date) : null,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ExcludeSemantics(
                  child: Text(
                    '${date.day}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: chosen ? FontWeight.w600 : FontWeight.normal,
                      color: color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'haptics.dart';
import 'ui.dart';

Future<TimeOfDay?> showFocusTimePicker(
  BuildContext context, {
  required TimeOfDay initialTime,
  required String title,
}) => showDialog<TimeOfDay>(
  context: context,
  builder: (_) => WheelTimePickerDialog(initialTime: initialTime, title: title),
);

class WheelTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String title;
  const WheelTimePickerDialog({
    super.key,
    required this.initialTime,
    required this.title,
  });

  @override
  State<WheelTimePickerDialog> createState() => _WheelTimePickerDialogState();
}

class _WheelTimePickerDialogState extends State<WheelTimePickerDialog> {
  late final hours = FixedExtentScrollController(
    initialItem: 48 + widget.initialTime.hour,
  );
  late final minutes = FixedExtentScrollController(
    initialItem: 120 + widget.initialTime.minute,
  );
  late int hour = widget.initialTime.hour, minute = widget.initialTime.minute;

  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final labelStyle = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(fontSize: 14, fontWeight: FontWeight.w500);
    return Dialog(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Text(
                        '小时',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Center(
                      child: Text(
                        '分钟',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: p.blueSoft,
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black,
                          Colors.black,
                          Colors.transparent,
                        ],
                        stops: [0, .28, .72, 1],
                      ).createShader(bounds),
                      child: Row(
                        children: [
                          Expanded(child: wheel(p, true)),
                          SizedBox(
                            width: 24,
                            child: Center(
                              child: Text(
                                ':',
                                style: TextStyle(
                                  fontSize: 31,
                                  color: p.ink,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                          Expanded(child: wheel(p, false)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('24 小时制', style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('cancel-wheel-time'),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.well,
                        foregroundColor: p.muted,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        '取消',
                        style: labelStyle.copyWith(color: p.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('confirm-wheel-time'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.pop(
                        context,
                        TimeOfDay(
                          hour: hours.selectedItem % 24,
                          minute: minutes.selectedItem % 60,
                        ),
                      ),
                      child: Text(
                        '确定',
                        style: labelStyle.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget wheel(AppColors p, bool isHour) {
    final count = isHour ? 24 : 60, selected = isHour ? hour : minute;
    return ListWheelScrollView.useDelegate(
      key: ValueKey(isHour ? 'time-wheel-hour' : 'time-wheel-minute'),
      controller: isHour ? hours : minutes,
      itemExtent: 44,
      diameterRatio: 2.5,
      perspective: .002,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (index) => setState(() {
        if ((isHour ? hour : minute) == index % count) return;
        AppHaptics.selection();
        if (isHour) {
          hour = index % count;
        } else {
          minute = index % count;
        }
      }),
      childDelegate: ListWheelChildLoopingListDelegate(
        children: List.generate(
          count,
          (index) => Semantics(
            label: '${index.toString().padLeft(2, '0')}${isHour ? '小时' : '分钟'}',
            selected: index == selected,
            excludeSemantics: true,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  index.toString().padLeft(2, '0'),
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: index == selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    height: 1.2,
                    color: index == selected ? p.ink : p.muted,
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

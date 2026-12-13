import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controller.dart';
import 'ctdp_models.dart';
import 'models.dart';
import 'ui.dart';

const testRuleActions = {
  'focusInterruption': '暂停／结束通用',
  'reservationMissed': '预约超时',
  'reservationCancel': '取消预约',
};

Future<void> deleteTestChain(
  BuildContext context,
  FocusController c,
  Json chain,
) async {
  if (!c.state.ctdp.testMode ||
      c.busy ||
      c.state.active != null ||
      c.state.ctdp.hasObligation)
    return;
  if (await confirmAction(
    context,
    title: '删除这条链？',
    copy: '移除这条链的节点、判例和链条标记，实际学习记录与时长保留。当前链删除后从 0 重新开始。',
    confirm: '删除',
    danger: true,
  )) {
    await c.command('ctdpTestDeleteChain', {'id': chain['id']});
  }
}

class CtdpTestEditDialog extends StatefulWidget {
  final FocusController controller;
  final Json item;
  final bool rule, current;
  const CtdpTestEditDialog({
    required this.controller,
    required this.item,
    required this.rule,
    required this.current,
  });
  @override
  State<CtdpTestEditDialog> createState() => CtdpTestEditDialogState();
}

class CtdpTestEditDialogState extends State<CtdpTestEditDialog> {
  late final first = TextEditingController(
    text: '${widget.item[widget.rule ? 'label' : 'count']}',
  );
  late final second = TextEditingController(
    text:
        '${widget.item[widget.rule
                ? 'scope'
                : widget.current
                ? 'best'
                : 'reason'] ?? ''}',
  );
  late String action = protocolRuleAction(
    widget.item['chainKind'] as String? ?? 'main',
    widget.item['action'] as String? ?? 'focusInterruption',
  );
  bool saving = false;
  String error = '';
  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final count = int.tryParse(first.text), best = int.tryParse(second.text);
    if (widget.rule
        ? first.text.trim().isEmpty || second.text.trim().isEmpty
        : count == null ||
              count < 0 ||
              count > 10000 ||
              (widget.current &&
                  (best == null || best < count || best > 1000000))) {
      setState(
        () => error = widget.rule ? '请填写名称和具体适用条件' : '节点数为 0–10000，历史最长不能小于节点数',
      );
      return;
    }
    setState(() => saving = true);
    final ok = await widget.controller.command(
      widget.rule ? 'ctdpTestSaveRule' : 'ctdpTestSaveChain',
      {
        'id': widget.item['id'],
        if (widget.rule) ...{
          'label': first.text.trim(),
          'scope': second.text.trim(),
          'action': action,
        } else ...{
          'count': count,
          if (widget.current) 'best': best else 'reason': second.text.trim(),
        },
      },
    );
    if (!mounted) return;
    if (ok)
      Navigator.pop(context);
    else
      setState(() {
        saving = false;
        error = '保存失败，请检查数值或稍后重试';
      });
  }

  Widget field(
    String label,
    TextEditingController controller,
    String key, {
    int? maxLength,
    bool number = false,
    int lines = 1,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(fontSize: 12, color: AppColors.of(context).muted),
      ),
      const SizedBox(height: 8),
      TextField(
        key: ValueKey(key),
        controller: controller,
        enabled: !saving,
        maxLength: maxLength,
        minLines: lines,
        maxLines: lines,
        keyboardType: number
            ? TextInputType.number
            : lines > 1
            ? TextInputType.multiline
            : TextInputType.text,
        inputFormatters: number
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
      ),
      const SizedBox(height: 12),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final operationValues = widget.item['chainKind'] == 'aux'
        ? const ['reservationMissed', 'reservationCancel']
        : const ['focusInterruption'];
    return AlertDialog(
      title: Text(
        widget.rule ? '编辑判例' : '调整链条',
        style: const TextStyle(fontSize: 20),
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field(
                widget.rule ? '判例名称' : '节点数量',
                first,
                'test-edit-first',
                maxLength: widget.rule ? 40 : null,
                number: !widget.rule,
              ),
              field(
                widget.rule
                    ? '具体适用条件'
                    : widget.current
                    ? '历史最长'
                    : '归档说明',
                second,
                'test-edit-second',
                maxLength: widget.rule
                    ? 160
                    : widget.current
                    ? null
                    : 160,
                number: !widget.rule && widget.current,
                lines: widget.rule || !widget.current ? 3 : 1,
              ),
              if (widget.rule) ...[
                Text(
                  widget.item['chainKind'] == 'aux' ? '适用操作' : '适用范围',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
                const SizedBox(height: 8),
                if (widget.item['chainKind'] != 'aux')
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.well,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      '暂停与提前结束共用',
                      style: TextStyle(fontSize: 13),
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: const ValueKey('test-rule-action'),
                    initialValue: action,
                    decoration: const InputDecoration(),
                    items: [
                      for (final value in operationValues)
                        DropdownMenuItem(
                          value: value,
                          child: Text(
                            testRuleActions[value]!,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (v) => setState(() => action = v!),
                  ),
              ],
              if (!widget.rule)
                Text(
                  widget.current
                      ? '调整节点不增加学习时长。历史最长不能低于保留的链条长度。'
                      : '归档链调整后，相关节点会同步更新。',
                  style: TextStyle(fontSize: 11, color: p.muted, height: 1.7),
                ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    error,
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
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('test-edit-save'),
          onPressed: saving ? null : save,
          child: Text(
            '保存',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

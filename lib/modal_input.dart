import 'package:flutter/material.dart';

Future<T?> showInputDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showDialog<T>(
  context: context,
  builder: (_) => _KeyboardInset(child: Builder(builder: builder)),
);

Future<T?> showInputSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool enableDrag = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
  builder: (_) => _KeyboardInset(child: Builder(builder: builder)),
);

// Android reports the IME position frame by frame. Consume it once outside the
// editor so Dialog's AnimatedPadding never chases a moving target.
class _KeyboardInset extends StatelessWidget {
  const _KeyboardInset({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: child,
    ),
  );
}

// Let the entrance finish before requesting the IME. A tap still focuses
// immediately, and cancelling during the transition never opens the keyboard.
class DialogAutofocus extends StatefulWidget {
  const DialogAutofocus({
    super.key,
    required this.builder,
    this.enabled = true,
  });
  final Widget Function(FocusNode node) builder;
  final bool enabled;

  @override
  State<DialogAutofocus> createState() => _DialogAutofocusState();
}

class _DialogAutofocusState extends State<DialogAutofocus> {
  final node = FocusNode();
  Animation<double>? _entrance;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _entrance = ModalRoute.of(context)?.animation;
      if (_entrance == null || _entrance!.isCompleted) {
        _focus();
      } else {
        _entrance!.addStatusListener(_onStatus);
      }
    });
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _focus();
  }

  void _focus() {
    _entrance?.removeStatusListener(_onStatus);
    _entrance = null;
    if (widget.enabled &&
        !node.hasFocus &&
        ModalRoute.isCurrentOf(context) == true) {
      node.requestFocus();
    }
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_onStatus);
    node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(node);
}

import 'package:flutter/material.dart';

import 'haptics.dart';
import 'motion.dart';

import 'modal_input.dart';
export 'modal_input.dart';

class RoundedPlayIcon extends StatelessWidget {
  const RoundedPlayIcon({
    super.key,
    required this.size,
    this.color,
    this.progress = 0,
  });

  final double size;
  final Color? color;
  final double progress;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _PlayPainter(
      color ?? IconTheme.of(context).color ?? Colors.black,
      progress,
    ),
  );
}

class _PlayPainter extends CustomPainter {
  const _PlayPainter(this.color, this.progress);
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final path = Path();
    // The two halves share an edge at rest and separate into pause bars.
    double mix(double a, double b) => a + (b - a) * progress;
    void half(double x, double y, double center) {
      final left = mix(x, center - .5);
      final right = mix(x + 4.5, center + .5);
      final top = mix(y, 6.6);
      final end = mix(y + 2.7, 6.6);
      path
        ..moveTo(left, top)
        ..lineTo(right, end)
        ..lineTo(right, 24 - end)
        ..lineTo(left, 24 - top)
        ..close();
    }

    half(8, 6.6, 8);
    half(12.5, 9.3, 16);
    final paint = Paint()..color = color;
    canvas.drawPath(path, paint);
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlayPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

const taskIcons = <String, IconData>{
  'book': Icons.menu_book_rounded,
  'read': Icons.auto_stories_rounded,
  'language': Icons.translate_rounded,
  'code': Icons.code_rounded,
  'pen': Icons.edit_rounded,
  'coffee': Icons.coffee_rounded,
};
Color taskColor(String hex) =>
    Color(0xff000000 | int.parse(hex.substring(1), radix: 16));

class AppColors extends ThemeExtension<AppColors> {
  final double _darkness;
  const AppColors(bool dark) : _darkness = dark ? 1 : 0;
  const AppColors._(this._darkness);
  bool get dark => _darkness >= .5;
  factory AppColors.of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ??
      AppColors(Theme.of(context).brightness == Brightness.dark);
  Color blend(int light, int dark) =>
      Color.lerp(Color(light), Color(dark), _darkness)!;
  Color get background => blend(0xfff2f2f2, 0xff101010);
  Color get card => blend(0xffffffff, 0xff202020);
  Color get well => blend(0xfff1f1f1, 0xff343434);
  Color get ink => blend(0xff080808, 0xfffafafa);
  Color get muted => blend(0xff686868, 0xffacacac);
  Color get line => blend(0xffeaeaea, 0xff383838);
  Color get blue => ink;
  Color get blueText => ink;
  Color get blueSoft => well;
  Color get taskBranch => blend(0xff898989, 0xffa6a6a6);
  Color get done => blend(0xff9ae458, 0xff9ade61);
  Color get coral => well;
  Color get coralInk => ink;

  // Destructive actions use the same red on cards, wells and inverse selections.
  static const _redOnLight = 0xffbc3434, _redOnDark = 0xffff8989;
  Color get dangerInk => blend(_redOnLight, _redOnDark);
  Color get dangerOnInk => blend(_redOnDark, _redOnLight);

  @override
  AppColors copyWith({bool? dark}) => dark == null ? this : AppColors(dark);
  @override
  AppColors lerp(covariant AppColors? other, double t) => other == null
      ? this
      : AppColors._(_darkness + (other._darkness - _darkness) * t);
}

ThemeData focusTheme(Brightness brightness) {
  final p = AppColors(brightness == Brightness.dark);
  final scheme = ColorScheme.fromSeed(
    seedColor: p.blue,
    brightness: brightness,
    primary: p.ink,
    onPrimary: p.card,
    surfaceTint: Colors.transparent,
    surface: p.card,
    onSurface: p.ink,
  );
  final text = ThemeData(
    brightness: brightness,
  ).textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    extensions: [p],
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    textTheme: text,
    dividerColor: p.line,
    splashFactory: InkRipple.splashFactory,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.well,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.card),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        enableFeedback: false,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(enableFeedback: false),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => p.dark && !states.contains(WidgetState.selected)
            ? p.muted
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.done
            : p.dark
            ? p.well
            : const Color(0xffe4e4e7),
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => p.dark && !states.contains(WidgetState.selected)
            ? p.muted.withValues(alpha: .55)
            : Colors.transparent,
      ),
    ),
  );
}

AppBar secondaryPageBar(BuildContext context, String title) {
  final colors = AppColors.of(context);
  return AppBar(
    backgroundColor: colors.background,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: true,
    leadingWidth: 72,
    leading: Center(
      child: HeaderAction(
        icon: Icons.chevron_left_rounded,
        label: '返回',
        onTap: () => Navigator.pop(context),
      ),
    ),
    title: Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: colors.ink,
      ),
    ),
  );
}

class Surface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.radius = 23,
  });
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(radius),
      ),
      padding: padding,
      child: child,
    );
  }
}

Widget settingsGroupLabel(BuildContext context, String title) => Padding(
  padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
  child: Text(
    title,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.normal,
      color: AppColors.of(context).muted,
    ),
  ),
);

Widget settingsRow(
  BuildContext context,
  IconData icon,
  String title,
  String copy, {
  String? value,
  bool? toggled,
  Key? switchKey,
  bool border = true,
  bool danger = false,
  bool compact = false,
  required VoidCallback? onTap,
}) {
  final p = AppColors.of(context);
  return MergeSemantics(
    child: InkWell(
      enableFeedback: false,
      excludeFromSemantics: toggled != null,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: EdgeInsets.symmetric(vertical: compact ? 2 : 9),
        decoration: BoxDecoration(
          border: border && !compact
              ? Border(bottom: BorderSide(color: p.line))
              : null,
        ),
        child: Row(
          children: [
            if (!compact) ...[
              Icon(icon, color: p.ink, size: 20),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: danger ? p.dangerInk : p.ink,
                    ),
                  ),
                  if (!compact) const SizedBox(height: 6),
                  if (!compact)
                    Text(
                      copy,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            if (toggled != null)
              Transform.scale(
                scale: .9,
                child: Switch(
                  key: switchKey,
                  value: toggled,
                  onChanged: onTap == null ? null : (_) => onTap(),
                ),
              )
            else ...[
              if (value != null) ...[
                Text(value, style: TextStyle(color: p.muted, fontSize: 12)),
                const SizedBox(width: 4),
              ],
              Icon(Icons.chevron_right_rounded, color: p.ink, size: 21),
            ],
          ],
        ),
      ),
    ),
  );
}

class PageLayout extends StatefulWidget {
  final Widget header;
  final Widget? controls;
  final List<Widget> slivers;
  final List<Widget> children;
  final PageStorageKey<String> storageKey;
  final ScrollController? controller;

  const PageLayout({
    super.key,
    required this.header,
    required this.children,
    required this.storageKey,
    this.controls,
    this.slivers = const [],
    this.controller,
  });

  @override
  State<PageLayout> createState() => _PageLayoutState();
}

class _PageLayoutState extends State<PageLayout> {
  final _progress = ValueNotifier<double>(0);

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  bool _onScroll(Notification notification) {
    final metrics = switch (notification) {
      ScrollNotification(depth: 0, :final metrics) => metrics,
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.vertical) {
      _progress.value = (metrics.pixels / 40).clamp(0.0, 1.0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<double>(
          valueListenable: _progress,
          builder: (context, progress, child) => _HeaderProgress(
            progress: progress,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: 0,
                    color: colors.ink.withValues(alpha: .06 * progress),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                child: child,
              ),
            ),
          ),
          child: widget.header,
        ),
        if (widget.controls case final controls?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: controls,
          ),
        Expanded(
          child: NotificationListener<Notification>(
            onNotification: _onScroll,
            child: widget.slivers.isNotEmpty
                ? CustomScrollView(
                    key: widget.storageKey,
                    controller: widget.controller,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: widget.children,
                          ),
                        ),
                      ),
                      for (final sliver in widget.slivers)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          sliver: sliver,
                        ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 20 + MediaQuery.paddingOf(context).bottom,
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    key: widget.storageKey,
                    controller: widget.controller,
                    padding: EdgeInsets.fromLTRB(
                      20,
                      0,
                      20,
                      20 + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: widget.children,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _HeaderProgress extends InheritedWidget {
  final double progress;
  const _HeaderProgress({required this.progress, required super.child});

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeaderProgress>()?.progress ??
      0;

  @override
  bool updateShouldNotify(_HeaderProgress oldWidget) =>
      oldWidget.progress != progress;
}

class PageHeader extends StatelessWidget {
  static const _titleFontSize = 24.0;

  final String title;
  final String? titleSuffix;
  final String? subtitle;
  final Widget? leading;
  final Widget? action;
  const PageHeader({
    super.key,
    required this.title,
    this.titleSuffix,
    this.subtitle,
    this.leading,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final progress = _HeaderProgress.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * (1 - progress)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                if (leading != null) leading!,
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: title,
                      children: [
                        if (titleSuffix != null)
                          TextSpan(
                            text: ' $titleSuffix',
                            style: TextStyle(
                              fontSize: _titleFontSize / 2,
                              color: AppColors.of(
                                context,
                              ).muted.withValues(alpha: 1 - progress),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 21 - 3 * progress,
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).ink,
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: TextStyle(
                color: AppColors.of(
                  context,
                ).muted.withValues(alpha: 1 - progress),
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }
}

class HoursMinutesText extends StatelessWidget {
  final int milliseconds;
  final double numberSize, unitSize;
  final double? minuteSize;
  final FontWeight fontWeight;
  final Alignment alignment;
  const HoursMinutesText({
    super.key,
    required this.milliseconds,
    this.numberSize = 23,
    this.unitSize = 10,
    this.minuteSize,
    this.fontWeight = FontWeight.w600,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final minutes = milliseconds ~/ 60000;
    final unitStyle = TextStyle(
      fontSize: unitSize,
      fontWeight: FontWeight.normal,
      color: AppColors.of(context).muted,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: numberSize, fontWeight: fontWeight),
          children: [
            TextSpan(text: '${minutes ~/ 60}'),
            TextSpan(text: '小时', style: unitStyle),
            const TextSpan(text: ' '),
            TextSpan(
              text: '${minutes % 60}',
              style: minuteSize == null
                  ? null
                  : TextStyle(
                      fontSize: minuteSize,
                      fontWeight: FontWeight.normal,
                      color: AppColors.of(context).muted,
                    ),
            ),
            TextSpan(text: '分钟', style: unitStyle),
          ],
        ),
        textAlign: TextAlign.center,
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

class HeaderAction extends StatelessWidget {
  final IconData? icon;
  final CustomPainter? painter;
  final String label;
  final double? glyphSize;
  final VoidCallback? onTap;
  const HeaderAction({
    super.key,
    this.icon,
    this.painter,
    required this.label,
    this.glyphSize,
    this.onTap,
  }) : assert((icon == null) != (painter == null));
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final progress = _HeaderProgress.of(context);
    final diameter = (icon == Icons.add_rounded ? 34.0 : 38.0) - 4 * progress;
    final size = (glyphSize ?? 24) * (1 - progress * .11);
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      icon: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.card),
        alignment: Alignment.center,
        child: painter != null
            ? CustomPaint(size: Size.square(size), painter: painter)
            : Icon(
                icon,
                size: size,
                color: onTap == null
                    ? colors.muted.withValues(alpha: .55)
                    : colors.ink,
              ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final String? heightReferenceText;
  final IconData? icon;
  final Widget? trailing;
  final double fontSize, spacing;
  final FontWeight fontWeight;
  const SectionTitle(
    this.text, {
    super.key,
    this.icon,
    this.trailing,
    this.heightReferenceText,
    this.fontSize = 18,
    this.spacing = 18,
    this.fontWeight = FontWeight.w700,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: spacing),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 19, color: AppColors.of(context).ink),
          const SizedBox(width: 10),
        ],
        Expanded(child: _title(context)),
        if (trailing != null) trailing!,
      ],
    ),
  );

  Widget _title(BuildContext context) {
    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: AppColors.of(context).ink,
    );
    final title = Text(text, style: style);
    if (heightReferenceText == null) return title;
    return LayoutBuilder(
      builder: (context, constraints) {
        final reference = TextPainter(
          text: TextSpan(
            text: heightReferenceText,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        return SizedBox(
          height: reference.height,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: title,
          ),
        );
      },
    );
  }
}

class TaskBadge extends StatelessWidget {
  final String color, icon;
  final double size;
  const TaskBadge({
    super.key,
    required this.color,
    required this.icon,
    this.size = 44,
  });
  @override
  Widget build(BuildContext context) {
    final c = taskColor(color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(
        taskIcons[icon] ?? Icons.menu_book_rounded,
        color: c,
        size: size * .49,
      ),
    );
  }
}

class SoftButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool danger;
  const SoftButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.danger = false,
  });
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Material(
      color: danger ? p.coral : p.well,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        enableFeedback: false,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: danger ? p.dangerInk : p.muted),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: danger ? p.dangerInk : p.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChoiceBar<T> extends StatelessWidget {
  final double? verticalPadding;
  final List<T> values;
  final T selected;
  final T? dangerValue;
  final String Function(T) label;
  final IconData Function(T)? icon;
  final ValueChanged<T>? onChanged;
  final bool enableFeedback;
  final bool compact;
  const ChoiceBar({
    this.enableFeedback = true,
    super.key,
    this.verticalPadding,
    required this.values,
    required this.selected,
    this.dangerValue,
    required this.label,
    this.icon,
    this.onChanged,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: EdgeInsets.all(compact ? 2 : 4),
      decoration: BoxDecoration(
        color: p.well,
        borderRadius: BorderRadius.circular(compact ? 12 : 19),
      ),
      child: SelectionTrack(
        count: values.length,
        selected: values.indexOf(selected),
        color: p.blue,
        radius: compact ? 9 : 15,
        builder: (context, position) => Row(
          children: [
            for (final (index, v) in values.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: v == selected,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onChanged == null
                        ? null
                        : () {
                            if (v == selected) return;
                            if (enableFeedback) AppHaptics.selection();
                            onChanged!(v);
                          },
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: verticalPadding ?? (compact ? 5 : 11),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (icon != null) ...[
                            Icon(
                              icon!(v),
                              size: compact ? 12 : 16,
                              color: selectionTint(
                                position,
                                index,
                                v == dangerValue ? p.dangerInk : p.muted,
                                v == dangerValue ? p.dangerOnInk : p.card,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            label(v),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: compact ? 10 : 13,
                              fontWeight: FontWeight.w600,
                              color: selectionTint(
                                position,
                                index,
                                v == dangerValue ? p.dangerInk : p.muted,
                                v == dangerValue ? p.dangerOnInk : p.card,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  final String title, subtitle;
  const EmptyHint(this.title, this.subtitle, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Center(
      child: Column(
        children: [
          Icon(
            Icons.spa_outlined,
            size: 35,
            color: AppColors.of(context).muted.withValues(alpha: .5),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(color: AppColors.of(context).muted, fontSize: 14),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.of(context).muted,
                fontSize: 11,
                height: 1.7,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class DialogActions extends StatelessWidget {
  const DialogActions({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onSecondary,
    this.secondaryLabel = '取消',
    this.primaryKey,
    this.secondaryKey,
    this.danger = false,
    this.secondaryDanger = false,
  });

  final String primaryLabel, secondaryLabel;
  final VoidCallback? onPrimary, onSecondary;
  final Key? primaryKey, secondaryKey;
  final bool danger, secondaryDanger;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const padding = EdgeInsets.all(8);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: FilledButton(
              key: secondaryKey,
              style: FilledButton.styleFrom(
                backgroundColor: colors.well,
                foregroundColor: secondaryDanger
                    ? colors.dangerInk
                    : colors.ink,
                padding: padding,
              ),
              onPressed: onSecondary,
              child: Text(secondaryLabel, textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              key: primaryKey,
              style: FilledButton.styleFrom(
                backgroundColor: danger ? colors.coral : null,
                foregroundColor: danger ? colors.dangerInk : null,
                padding: padding,
              ),
              onPressed: onPrimary,
              child: Text(primaryLabel, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String copy,
  String confirm = '确认',
  bool danger = false,
  bool scrollable = false,
}) async =>
    await showFocusDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: scrollable,
        title: Text(title),
        content: Text(copy, style: const TextStyle(height: 1.8)),
        actions: [
          DialogActions(
            onSecondary: () => Navigator.pop(ctx, false),
            primaryLabel: confirm,
            onPrimary: () => Navigator.pop(ctx, true),
            danger: danger,
          ),
        ],
      ),
    ) ??
    false;

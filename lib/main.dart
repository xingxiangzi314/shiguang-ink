import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controller.dart';
import 'dock_selection.dart';
import 'motion.dart';
import 'plans_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';
import 'tasks.dart';
import 'ui.dart';

const _homeDestinations = [
  (label: '计划', outline: Icons.book_outlined, filled: Icons.book_rounded),
  (
    label: '待办',
    outline: Icons.assignment_outlined,
    filled: Icons.assignment_rounded,
  ),
  (
    label: '专注',
    outline: Icons.watch_later_outlined,
    filled: Icons.watch_later_rounded,
  ),
  (
    label: '统计数据',
    outline: Icons.pie_chart_outline_rounded,
    filled: Icons.pie_chart_rounded,
  ),
  (
    label: '设置',
    outline: Icons.settings_outlined,
    filled: Icons.settings_rounded,
  ),
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ShiguangApp());
}

class ShiguangApp extends StatefulWidget {
  final FocusController? controller;
  final bool startPolling;
  final int initialPage;
  const ShiguangApp({
    super.key,
    this.controller,
    this.startPolling = true,
    this.initialPage = 1,
  }) : assert(initialPage >= 0 && initialPage < 5);
  @override
  State<ShiguangApp> createState() => _ShiguangAppState();
}

class _ShiguangAppState extends State<ShiguangApp> {
  late final FocusController controller;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? subscription;
  final lightTheme = focusTheme(Brightness.light);
  final darkTheme = focusTheme(Brightness.dark);
  late ThemeMode themeMode;
  late final Widget home = AnimatedBuilder(
    animation: controller,
    builder: (context, _) =>
        _Home(controller: controller, initialPage: widget.initialPage),
  );

  ThemeMode get configuredTheme => switch (controller.state.settings.theme) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  void _updateTheme() {
    final next = configuredTheme;
    if (next != themeMode) setState(() => themeMode = next);
  }

  @override
  void initState() {
    super.initState();
    controller = widget.controller ?? FocusController(AndroidGateway());
    themeMode = configuredTheme;
    controller.addListener(_updateTheme);
    subscription = controller.messages.stream.listen((text) {
      final state = messenger.currentState;
      if (state == null) return;
      state.hideCurrentSnackBar();
      state.showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
      );
    });
    if (!controller.loaded)
      unawaited(controller.initialize(polling: widget.startPolling));
  }

  @override
  void dispose() {
    subscription?.cancel();
    controller.removeListener(_updateTheme);
    if (widget.controller == null) controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '拾光极简',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: messenger,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: lightTheme,
    darkTheme: darkTheme,
    themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : focusSelectionTime,
    themeAnimationCurve: focusEaseOut,
    themeMode: themeMode,
    home: home,
  );
}

// Keep scroll positions and page state while isolating hidden pages from the
// per-frame theme interpolation (especially the annual heatmap).
class _RetainedPage extends StatefulWidget {
  final bool active;
  final Widget Function() builder;
  const _RetainedPage({required this.active, required this.builder});
  @override
  State<_RetainedPage> createState() => _RetainedPageState();
}

class _RetainedPageState extends State<_RetainedPage> {
  ThemeData? theme;
  Widget? child;
  @override
  Widget build(BuildContext context) {
    if (widget.active) {
      theme = Theme.of(context);
      child = RepaintBoundary(
        child: ColoredBox(
          color: theme!.scaffoldBackgroundColor,
          child: widget.builder(),
        ),
      );
    }
    if (child == null) return const SizedBox.shrink();
    return TickerMode(
      enabled: widget.active,
      child: Theme(data: theme!, child: child!),
    );
  }
}

class _Home extends StatefulWidget {
  final FocusController controller;
  final int initialPage;
  const _Home({required this.controller, required this.initialPage});
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> with SingleTickerProviderStateMixin {
  late int page = widget.initialPage;
  bool controlsVisible = false;
  bool get immersive =>
      page == 2 &&
      widget.controller.state.active?.running == true &&
      !controlsVisible;

  int handledStatisticsRequest = -1;
  void _readStatisticsRequest() {
    final c = widget.controller;
    if (handledStatisticsRequest != c.statisticsRequest) {
      handledStatisticsRequest = c.statisticsRequest;
      if (c.statisticsDate != null) _showPage(3);
    }
  }

  @override
  void initState() {
    super.initState();
    _readStatisticsRequest();
  }

  @override
  void didUpdateWidget(_Home oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.state.active?.running != true)
      controlsVisible = false;
    _readStatisticsRequest();
  }

  final scrolls = List.generate(
    _homeDestinations.length,
    (_) => ScrollController(),
  );
  List<double>? startingWeights;
  final offsets = List<double>.filled(_homeDestinations.length, 0);
  bool reduced = false;
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced && animation.isAnimating) animation.value = 1;
  }

  double get _pageProgress => Curves.easeOutCubic.transform(animation.value);
  double _weight(int index, double progress) {
    final target = index == page ? 1.0 : 0.0;
    final start = startingWeights?[index] ?? target;
    return start + (target - start) * progress;
  }

  double get _focusWeight => _weight(2, _pageProgress);

  List<double> get weights {
    final progress = _pageProgress;
    return List.generate(_homeDestinations.length, (i) => _weight(i, progress));
  }

  void _showPage(int next) {
    if (next == page) return;
    startingWeights = weights;
    final remaining = 1 - _pageProgress;
    for (var i = 0; i < offsets.length; i++) {
      offsets[i] *= remaining;
    }
    if (startingWeights![next] == 0) offsets[next] = next > page ? 6 : -6;
    page = next;
    controlsVisible = false;
    if (reduced || !widget.controller.loaded) {
      animation.value = 1;
    } else {
      animation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    for (final scroll in scrolls) {
      scroll.dispose();
    }
    animation.dispose();
    super.dispose();
  }

  void select(int next) {
    if (next == page) {
      final scroll = scrolls[page];
      if (scroll.hasClients) {
        if (reduced) {
          scroll.jumpTo(0);
        } else {
          scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 260),
            curve: focusEaseOut,
          );
        }
      }
      return;
    }
    widget.controller.feedback();
    setState(() => _showPage(next));
  }

  void _returnToTodo() {
    if (mounted) setState(() => _showPage(1));
  }

  Widget _pages(FocusController c) {
    final pages = [
      _RetainedPage(
        active: page == 0,
        builder: () => PlansPage(controller: c),
      ),
      _RetainedPage(
        active: page == 1,
        builder: () => TodoPage(controller: c),
      ),
      _RetainedPage(
        active: page == 2,
        builder: () => FocusScreen(
          controller: c,
          compact: immersive,
          onToggleControls: () =>
              setState(() => controlsVisible = !controlsVisible),
          onExit: () => select(1),
        ),
      ),
      _RetainedPage(
        active: page == 3,
        builder: () => StatsPage(
          controller: c,
          requestedDate: c.statisticsDate,
          requestId: c.statisticsRequest,
          onContinued: _returnToTodo,
        ),
      ),
      _RetainedPage(
        active: page == 4,
        builder: () => SettingsPage(controller: c, onContinued: _returnToTodo),
      ),
    ];
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final frame = weights;
        var covered = 0.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < pages.length; i++)
              Offstage(
                offstage: i != page && frame[i] == 0,
                child: ExcludeFocus(
                  excluding: i != page,
                  child: ExcludeSemantics(
                    excluding: i != page,
                    child: IgnorePointer(
                      ignoring: i != page,
                      child: Opacity(
                        // Composite each page over the ones below it without
                        // fading both pages through the scaffold background.
                        opacity: frame[i] == 0
                            ? 0
                            : frame[i] / (covered += frame[i]),
                        alwaysIncludeSemantics: i == page,
                        child: Transform.translate(
                          offset: Offset(offsets[i] * (1 - _pageProgress), 0),
                          child: PrimaryScrollController(
                            controller: scrolls[i],
                            child: pages[i],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, p = AppColors.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (immersive)
          setState(() => controlsVisible = true);
        else if (page != 1)
          select(1);
        else
          c.minimize();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
          statusBarBrightness: p.dark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: p.dark
              ? Brightness.light
              : Brightness.dark,
        ),
        // Match the safe areas and dock surround to the composited page color.
        child: AnimatedBuilder(
          animation: animation,
          builder: (_, child) => ColoredBox(
            key: const ValueKey('home-backdrop'),
            color: Color.lerp(p.background, p.card, _focusWeight)!,
            child: child,
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: false,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: c.loaded ? _pages(c) : _loading(c),
                ),
              ),
            ),
            bottomNavigationBar: c.loaded
                ? TweenAnimationBuilder<double>(
                    tween: Tween(end: immersive ? 0 : 1),
                    duration: reduced ? Duration.zero : focusSelectionTime,
                    curve: focusEaseOut,
                    builder: (_, value, child) => value == 0
                        ? const SizedBox.shrink()
                        : ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: value,
                              child: IgnorePointer(
                                ignoring: immersive,
                                child: Opacity(opacity: value, child: child),
                              ),
                            ),
                          ),
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 644),
                            child: _navigation(p),
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _loading(FocusController c) => Center(
    child: c.loadError == null
        ? const CircularProgressIndicator()
        : Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 40),
                const SizedBox(height: 15),
                Text(c.loadError!),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: c.reload,
                  child: const Text('重新读取本机数据'),
                ),
              ],
            ),
          ),
  );
  Widget _navigation(AppColors p) => AnimatedBuilder(
    animation: animation,
    builder: (_, child) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(
          color: p.line.withValues(alpha: p.line.a * _focusWeight),
        ),
        borderRadius: BorderRadius.circular(40),
      ),
      child: child,
    ),
    child: Container(
      key: const ValueKey('focus-bottom-navigation'),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(40),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.dark ? .14 : .025),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          for (final (i, destination) in _homeDestinations.indexed)
            Expanded(
              child: DockIcon(
                label: destination.label,
                outline: destination.outline,
                filled: destination.filled,
                selected: page == i,
                onTap: () => select(i),
                progress: i == 2 && widget.controller.state.active != null
                    ? widget.controller.state.focusProgress
                    : null,
                onLongPress: i != 2
                    ? null
                    : () {
                        final c = widget.controller;
                        if (c.state.selected == null &&
                            c.state.active == null &&
                            c.state.ctdp.pending == null) {
                          select(1);
                          c.message('请先添加或恢复待办');
                          return;
                        }
                        toggleFocus(context, c);
                      },
              ),
            ),
        ],
      ),
    ),
  );
}

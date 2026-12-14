import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controller.dart';
import 'dock_selection.dart';
import 'motion.dart';
import 'models.dart';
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
  final navigator = GlobalKey<NavigatorState>();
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

  Future<bool> _confirmRestore(int tasks, int records) async {
    final context = navigator.currentState?.overlay?.context;
    if (context == null) return false;
    return confirmAction(
      context,
      title: '确认恢复备份？',
      copy: '即将恢复 $tasks 个任务与 $records 条记录，并替换当前本机数据。',
      confirm: '恢复',
      danger: true,
    );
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
      unawaited(
        controller.initialize(
          polling: widget.startPolling,
          confirmRestore: _confirmRestore,
        ),
      );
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
    navigatorKey: navigator,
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

class _HomeState extends State<_Home> with TickerProviderStateMixin {
  late int page = widget.initialPage;
  Timer? _hideTimer;
  bool immersive = false;
  final _dialKey = GlobalKey();
  Offset? _dialOrigin;
  late final _desk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  void _setImmersion(bool show) {
    immersive = show;
    if (reduced) {
      _desk.value = show ? 1 : 0;
    } else if (show) {
      _desk.forward();
    } else {
      _desk.reverse();
    }
    unawaited(_systemBars(show));
  }

  bool accessible = false;
  bool get _canEnter =>
      page == 2 &&
      widget.controller.state.active?.running == true &&
      widget.controller.state.ctdp.pending == null;
  bool get _autoHide =>
      _canEnter && !(widget.controller.touchExploration ?? accessible);

  Future<void> _systemBars(bool hide) async {
    if (widget.controller.gateway is AndroidGateway) {
      try {
        final applied = await AndroidGateway.channel.invokeMethod<bool>(
          'immersive',
          hide,
        );
        if (applied == true) return;
      } on PlatformException {
        // Fall back to SystemChrome when the window is not attached yet.
      } on MissingPluginException {
        // Older hosts have no native insets bridge.
      }
    }
    if (hide && (!mounted || !immersive)) return;
    await SystemChrome.setEnabledSystemUIMode(
      hide ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _enterDesk() {
    if (!mounted || !_canEnter || immersive) return;
    _hideTimer?.cancel();
    _hideTimer = null;
    final dial = _dialKey.currentContext?.findRenderObject();
    _dialOrigin = dial is RenderBox && dial.hasSize
        ? dial.localToGlobal(dial.size.center(Offset.zero))
        : null;
    setState(() => _setImmersion(true));
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!_autoHide || immersive) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      _hideTimer = null;
      if (!mounted || !_autoHide) return;
      if (ModalRoute.of(context)?.isCurrent != true || widget.controller.busy) {
        _scheduleHide();
        return;
      }
      _enterDesk();
    });
  }

  void _reveal() {
    if (immersive) {
      setState(() => _setImmersion(false));
    }
    _scheduleHide();
  }

  void _syncImmersion() {
    if (!_canEnter) {
      _hideTimer?.cancel();
      _hideTimer = null;
      if (immersive) _setImmersion(false);
    } else if (_hideTimer == null && !immersive) {
      _scheduleHide();
    }
  }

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
    _readStatisticsRequest();
    _syncImmersion();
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
    accessible = MediaQuery.accessibleNavigationOf(context);
    reduced = MediaQuery.disableAnimationsOf(context);
    _syncImmersion();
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
    _syncImmersion();
    if (reduced || !widget.controller.loaded) {
      animation.value = 1;
    } else {
      animation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    if (immersive) unawaited(_systemBars(false));
    for (final scroll in scrolls) {
      scroll.dispose();
    }
    _desk.dispose();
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
        builder: () => TodoPage(
          controller: c,
          onContinued: () {
            if (mounted && page == 1 && c.state.active != null)
              setState(() => _showPage(2));
          },
        ),
      ),
      _RetainedPage(
        active: page == 2,
        builder: () => FocusScreen(
          controller: c,
          dialKey: _dialKey,
          deskTransition: _desk,
          onToggleControls: _enterDesk,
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
          _reveal();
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
        child: Listener(
          onPointerDown: (_) => _hideTimer?.cancel(),
          onPointerUp: (_) => _scheduleHide(),
          onPointerCancel: (_) => _scheduleHide(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                ignoring: immersive,
                child: ExcludeSemantics(
                  excluding: immersive,
                  child: TickerMode(
                    enabled: !immersive,
                    child: AnimatedBuilder(
                      animation: animation,
                      builder: (_, child) => ColoredBox(
                        key: const ValueKey('home-backdrop'),
                        color: Color.lerp(p.background, p.card, _focusWeight)!,
                        child: child,
                      ),
                      child: Scaffold(
                        resizeToAvoidBottomInset: false,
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
                            ? SafeArea(
                                maintainBottomViewPadding: true,
                                top: false,
                                minimum: const EdgeInsets.fromLTRB(
                                  18,
                                  10,
                                  18,
                                  10,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Center(
                                    heightFactor: 1,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 644,
                                      ),
                                      child: ListenableBuilder(
                                        listenable: c.timerTicks,
                                        builder: (_, _) => _navigation(p),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: Listenable.merge([_desk, c.timerTicks]),
                builder: (context, child) {
                  final value = _desk.value;
                  if (value == 0) return const SizedBox.shrink();
                  return IgnorePointer(
                    ignoring: !immersive,
                    child: _DeskClock(
                      state: c.state,
                      onTap: _reveal,
                      origin: _dialOrigin,
                      cover: Curves.easeOut.transform(
                        (value * 1.6).clamp(0.0, 1.0),
                      ),
                      progress: Curves.easeInOutCubic.transform(value),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loading(FocusController c) => Center(
    child: SingleChildScrollView(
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
                  TextButton(
                    onPressed: () => c.export('json'),
                    child: const Text('导出原始数据'),
                  ),
                  TextButton(
                    onPressed: c.importBackup,
                    child: const Text('从备份恢复'),
                  ),
                ],
              ),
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

class _DeskClock extends StatelessWidget {
  final FocusState state;
  final VoidCallback onTap;
  final Offset? origin;
  final double progress, cover;
  const _DeskClock({
    required this.state,
    required this.onTap,
    required this.origin,
    required this.cover,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final center = Offset(
      (viewport.width + padding.left - padding.right) / 2,
      (viewport.height + padding.top - padding.bottom) / 2,
    );
    final offset = origin == null || !(Offset.zero & viewport).contains(origin!)
        ? Offset.zero
        : (origin! - center) * (1 - progress);
    final minute = state.elapsedMs ~/ 60000;
    // Move the whole dial a few logical pixels each minute, including static artwork.
    final shift = Offset(
      ((minute * 5 + 6) % 13 - 6).toDouble(),
      ((minute * 3 + 5) % 11 - 5).toDouble(),
    );
    return GestureDetector(
      key: const ValueKey('desk-clock'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Material(
        animationDuration: Duration.zero,
        color: (state.settings.oled ? Colors.black : p.card).withValues(
          alpha: cover,
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: TweenAnimationBuilder<Offset>(
              tween: Tween(end: shift),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(seconds: 2),
              builder: (_, drift, child) => Transform.translate(
                offset: offset + drift * progress,
                child: Transform.scale(
                  scale: .86 + .14 * progress,
                  child: child,
                ),
              ),
              child: FocusDial(state: state, full: true, cover: cover),
            ),
          ),
        ),
      ),
    );
  }
}

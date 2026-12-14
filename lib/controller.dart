import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'haptics.dart';
import 'models.dart';
import 'statistics.dart';
import 'task_follow_up.dart';

abstract class FocusGateway {
  Future<String> command(String name, Json params);
  Future<String> poll();
  Future<void> export(String format);
  Future<void> importBackup();
  Future<void> minimize();
}

class AndroidGateway implements FocusGateway {
  static const channel = MethodChannel('com.shiguang.focus/native');
  @override
  Future<String> command(String name, Json params) async =>
      (await channel.invokeMethod<String>('command', {
        'name': name,
        'params': jsonEncode(params),
      }))!;
  @override
  Future<String> poll() async => (await channel.invokeMethod<String>('poll'))!;
  @override
  Future<void> export(String format) => channel.invokeMethod('export', format);
  @override
  Future<void> importBackup() => channel.invokeMethod('import');
  @override
  Future<void> minimize() => channel.invokeMethod('minimize');
}

class FocusController extends ChangeNotifier with WidgetsBindingObserver {
  final FocusGateway gateway;
  final timerTicks = ValueNotifier<int>(0);
  FocusState state = const FocusState();
  bool loaded = false, busy = false;
  bool goalPromptOpen = false;
  // Null when a platform cannot distinguish touch exploration from other services.
  bool? touchExploration;
  String? statisticsDate;
  int statisticsRequest = 0;

  void openStatisticsDate(String value) {
    final date = beijingParseDate(value);
    if (_disposed ||
        date == null ||
        dayKey(date) != value ||
        date.year < 2000 ||
        date.isAfter(dayStart(beijingNow())))
      return;
    statisticsDate = value;
    statisticsRequest++;
    notifyListeners();
  }

  Future<void> _takeWidgetDate() async {
    try {
      final value = await AndroidGateway.channel.invokeMethod<String>(
        'widgetDate',
      );
      if (value != null) openStatisticsDate(value);
    } catch (_) {
      /* A normal launch has no widget request. */
    }
  }

  String? loadError;
  final messages = StreamController<String>.broadcast();
  Timer? _timer;
  bool _disposed = false, _polling = false;
  bool _pollingEnabled = false;
  int _generation = 0;
  FocusStatistics? _statistics;
  List<FocusSession>? _statisticsSource;
  List<FocusTask>? _statisticsTasks;
  String? _statisticsDay;
  FocusStatistics get statistics {
    final today = dayKey(beijingNow());
    if (!identical(_statisticsSource, state.sessions) ||
        !identical(_statisticsTasks, state.tasks) ||
        _statisticsDay != today) {
      _statistics = FocusStatistics(state.sessions, tasks: state.tasks);
      _statisticsSource = state.sessions;
      _statisticsTasks = state.tasks;
      _statisticsDay = today;
    }
    return _statistics!;
  }

  ({FocusState snapshot, TaskFollowUps index})? _taskIndex;
  TaskFollowUps get followUps {
    final cached = _taskIndex;
    if (cached != null &&
        identical(cached.snapshot.sessions, state.sessions) &&
        identical(cached.snapshot.ctdp, state.ctdp)) {
      return cached.index;
    }
    final index = TaskFollowUps(state);
    _taskIndex = (snapshot: state, index: index);
    return index;
  }

  FocusController(this.gateway);
  Future<void> initialize({
    bool polling = true,
    Future<bool> Function(int tasks, int records)? confirmRestore,
  }) async {
    _pollingEnabled = polling;
    WidgetsBinding.instance.addObserver(this);
    if (gateway is AndroidGateway) {
      AndroidGateway.channel.setMethodCallHandler((call) async {
        if (call.method == 'confirmRestore') {
          final counts = call.arguments as List<dynamic>;
          return !_disposed &&
              confirmRestore != null &&
              await confirmRestore(counts[0] as int, counts[1] as int);
        }
        if (call.method == 'touchExplorationChanged' && !_disposed) {
          touchExploration = call.arguments as bool;
          notifyListeners();
        }
        if (call.method == 'refresh') await reload();
        if (call.method == 'message') message(call.arguments.toString());
        if (call.method == 'widgetLaunch') {
          await reload();
          await _takeWidgetDate();
        }
      });
      try {
        touchExploration = await AndroidGateway.channel.invokeMethod<bool>(
          'touchExploration',
        );
      } on PlatformException {
        touchExploration = null;
      } on MissingPluginException {
        touchExploration = null;
      }
      await _takeWidgetDate();
    }
    await reload();
    if (polling) _startPolling();
  }

  void _startPolling() {
    _timer?.cancel();
    if (_disposed || !_pollingEnabled) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => poll());
  }

  void message(String text) {
    if (!_disposed) messages.add(text);
  }

  String _error(Object e) =>
      e is PlatformException ? e.message ?? '操作未完成，请重试' : '数据读取失败，请重试';
  Future<void> reload() async {
    if (_disposed) return;
    final generation = ++_generation;
    try {
      final next = FocusState.decode(await gateway.command('snapshot', {}));
      if (_disposed || generation != _generation) return;
      state = next;
      AppHaptics.enabled = next.settings.hapticsEnabled;
      loaded = true;
      loadError = null;
      notifyListeners();
    } catch (e) {
      if (_disposed || generation != _generation) return;
      loadError = _error(e);
      notifyListeners();
    }
  }

  Future<void> poll() async {
    if (_polling || busy || !loaded || _disposed) return;
    _polling = true;
    final generation = _generation;
    try {
      final j = jsonDecode(await gateway.poll()) as Json;
      if (_disposed || generation != _generation) return;
      if (number(j['sessionCount']) != state.sessions.length ||
          number(j['ctdpRevision']) != state.ctdp.revision) {
        final wasActive = state.active != null;
        await reload();
        if (wasActive && state.active == null) {
          message(
            state.ctdp.pending != null ? '本轮时长已保存，请确认协议执行情况' : '专注已完成，记录已自动保存',
          );
        }
      } else {
        if (state.active == null &&
            state.ctdp.reservation == null &&
            j['active'] == null &&
            j['selectedTaskId'] == state.selectedTaskId) {
          if (_statisticsDay != null &&
              _statisticsDay != dayKey(beijingNow())) {
            _statisticsDay = null;
            notifyListeners();
          }
          return;
        }
        final previous = state;
        state = state.withTimer(j);
        if (previous.active?.taskId != state.active?.taskId ||
            previous.active?.running != state.active?.running ||
            previous.selectedTaskId != state.selectedTaskId ||
            (_statisticsDay != null &&
                _statisticsDay != dayKey(beijingNow()))) {
          notifyListeners();
        } else if (previous.elapsedMs != state.elapsedMs ||
            previous.reservationRemainingMs != state.reservationRemainingMs) {
          timerTicks.value++;
        }
      }
    } catch (_) {
      /* A transient lifecycle interruption does not reset an active timer. */
    } finally {
      _polling = false;
    }
  }

  Future<bool> command(String name, [Json params = const {}]) async {
    if (busy || _disposed) return false;
    final wasEnabled = state.settings.hapticsEnabled;
    final toggle = name == 'setting' && params['key'] == 'hapticsEnabled';
    if (toggle) {
      AppHaptics.enabled = params['value'] == true;
      if (!wasEnabled && AppHaptics.enabled) AppHaptics.light();
    }
    busy = true;
    ++_generation;
    notifyListeners();
    try {
      final next = FocusState.decode(await gateway.command(name, params));
      if (_disposed) return false;
      state = next;
      AppHaptics.enabled = next.settings.hapticsEnabled;
      loaded = true;
      loadError = null;
      if (!toggle && wasEnabled) {
        if (const {
              'deleteTask',
              'deleteSession',
              'deletePlan',
              'reset',
              'restore',
              'discard',
              'ctdpRestart',
              'ctdpWithdraw',
              'ctdpTestDeleteRule',
              'ctdpTestDeleteChain',
              'ctdpTestDeleteEvent',
              'ctdpTestDeleteNode',
            }.contains(name) ||
            (name == 'ctdpResolve' && params['decision'] == 'break')) {
          AppHaptics.medium();
        } else if (const {
              'start',
              'resume',
              'finish',
              'saveTask',
              'doneTask',
              'savePlan',
              'editSession',
              'addSession',
              'ctdpReserve',
              'ctdpConfirm',
              'ctdpResolve',
              'ctdpTestSaveRule',
              'ctdpTestSaveChain',
              'ctdpTestSaveEvent',
              'ctdpTestSaveNode',
              'linkTaskRound',
            }.contains(name) ||
            (name == 'setting' && params['key'] == 'goal')) {
          AppHaptics.light();
        } else if (const {
          'pause',
          'select',
          'taskMode',
          'setting',
          'ctdpTestMode',
          'ctdpConfigure',
        }.contains(name)) {
          AppHaptics.selection();
        }
      }
      return true;
    } catch (e) {
      message(_error(e));
      return false;
    } finally {
      if (toggle && !_disposed)
        AppHaptics.enabled = state.settings.hapticsEnabled;
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void feedback() {
    if (!_disposed) AppHaptics.selection();
  }

  Future<void> export(String format) async {
    try {
      await gateway.export(format);
    } catch (e) {
      message(_error(e));
    }
  }

  Future<void> importBackup() async {
    try {
      await gateway.importBackup();
    } catch (e) {
      message(_error(e));
    }
  }

  Future<void> minimize() async {
    try {
      await gateway.minimize();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      reload();
      _startPolling();
    } else if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (gateway is AndroidGateway)
      AndroidGateway.channel.setMethodCallHandler(null);
    timerTicks.dispose();
    messages.close();
    super.dispose();
  }
}

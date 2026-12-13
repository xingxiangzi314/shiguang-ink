import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class AppHaptics {
  static bool enabled = true;
  static const _channel = MethodChannel('com.shiguang.focus/haptics');

  static void selection() => _send('selection', HapticFeedback.selectionClick);
  static void light() => _send('light', HapticFeedback.lightImpact);
  static void medium() => _send('medium', HapticFeedback.mediumImpact);

  static void _send(String kind, Future<void> Function() fallback) {
    if (!enabled) return;
    final request = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? _channel.invokeMethod<void>('vibrate', {'kind': kind})
        : fallback();
    unawaited(request.catchError((_) {}));
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> captureHaptics() {
  final pulses = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('com.shiguang.focus/haptics'),
        (call) async {
          expect(call.method, 'vibrate');
          pulses.add(call.arguments['kind'] as String);
          return null;
        },
      );
  return pulses;
}

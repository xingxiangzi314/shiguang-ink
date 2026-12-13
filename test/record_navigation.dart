import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/statistics.dart';

Future<void> showStatsRecords(
  WidgetTester tester, {
  FocusPeriod? period,
}) async {
  final heading = find.byKey(const ValueKey('focus-records-heading'));
  if (heading.evaluate().isEmpty) {
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
  }
  if (period != null) {
    final periods = find.byKey(const ValueKey('statistics-periods'));
    await tester.ensureVisible(periods);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: periods, matching: find.text(period.label)),
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(heading);
  await tester.pumpAndSettle();
}

Future<void> showCtdpHistory(WidgetTester tester) async {
  await tester.tap(find.byTooltip('设置'));
  await tester.pumpAndSettle();
  final protocol = find.text('CTDP 链式专注');
  await tester.ensureVisible(protocol);
  await tester.pumpAndSettle();
  await tester.tap(protocol);
  await tester.pumpAndSettle();
  final history = find.byKey(const ValueKey('ctdp-history-entry'));
  await tester.ensureVisible(history);
  await tester.pumpAndSettle();
  await tester.tap(history);
  await tester.pumpAndSettle();
}

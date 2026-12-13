import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';

import 'test_gateway.dart';

class _PlansGateway extends TestGateway {
  @override
  Future<String> command(String name, Json params) async {
    final plans = data.putIfAbsent('plans', () => <Json>[]) as List;
    if (name == 'savePlan' || name == 'deletePlan') {
      plans.removeWhere((p) => p['id'] == params['id']);
      if (name == 'savePlan') plans.add({...params, 'id': 'example'});
    }
    return super.command(name, params);
  }
}

void main() {
  testWidgets('创建和编辑周期目标，计时刷新后仍可查看及删除', (tester) async {
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = FocusController(_PlansGateway());
    addTearDown(c.dispose);
    await tester.pumpWidget(ShiguangApp(controller: c, startPolling: false));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('计划'));
    await tap(find.byTooltip('新建计划'));
    await tester.enterText(find.byType(TextField).first, '数学冲刺');
    await tap(find.text('每月'));
    await tester.enterText(find.byType(TextField).last, '3.5');
    await tap(find.text('数学'));
    await tap(find.text('创建计划'));
    expect(c.state.plans.single['minutes'], 210);
    expect(c.state.plans.single['taskIds'], ['math']);
    expect(find.text('本月目标'), findsOneWidget);
    await tap(find.text('数学冲刺'));
    await tap(find.text('每日'));
    await tap(find.text('保存修改'));
    expect(c.state.withTimer({}).plans.single['kind'], 'day');
    await c.reload();
    await tester.pumpAndSettle();
    expect(find.text('今日目标'), findsOneWidget);
    await tap(find.text('数学冲刺'));
    await tap(find.byTooltip('删除计划'));
    await tap(find.text('删除'));
    expect(c.state.plans, isEmpty);
    expect(c.state.tasks, hasLength(2));
  });
}

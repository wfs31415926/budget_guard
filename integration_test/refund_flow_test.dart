import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:budget_guard/main.dart';
import 'package:budget_guard/store.dart';

/// 在真机上跑一遍「退款」全流程，用于验证交互与渲染。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('记一笔后退款，剩余恢复', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20, note: '薯片');

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('¥740'), findsOneWidget);

    // 进入明细
    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    await tester.pumpAndSettle();
    expect(find.text('共 1 笔 · ¥20'), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 5));

    // 点记录 -> 操作面板
    await tester.tap(find.text('零食'));
    await tester.pumpAndSettle();
    expect(find.text('退款'), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 5));

    // 退款对话框
    await tester.tap(find.text('退款'));
    await tester.pumpAndSettle();
    expect(find.text('确认退款'), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 6));

    // 确认退款
    await tester.tap(find.text('确认退款'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 笔 · 支出 ¥20 · 退款 ¥20'), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 5));

    // 回首页确认剩余恢复
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('¥760'), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 4));
  });
}

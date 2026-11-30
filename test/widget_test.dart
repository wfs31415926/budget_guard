import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:budget_guard/main.dart';
import 'package:budget_guard/models.dart';
import 'package:budget_guard/pages/stats_page.dart';
import 'package:budget_guard/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// 记一笔页面比较长，默认 800x600 的测试窗口里「保存」在屏幕外，
  /// 这里把窗口调高，避免测试依赖滚动。
  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  // ── 首页 ────────────────────────────────────────────────────────────

  testWidgets('首页显示总预算 760', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));

    expect(find.text('本期剩余'), findsOneWidget);
    expect(find.text('¥760'), findsOneWidget);
    expect(find.text('预算 ¥760 · 已花 ¥0'), findsOneWidget);
  });

  testWidgets('首页统计入口是迷你环形图', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20);
    await tester.pumpWidget(BudgetApp(store: store));

    expect(
      find.byKey(const ValueKey<String>('stats-entry-icon')),
      findsOneWidget,
    );
  });

  test('入口图标取本周期净额前三，其余合并为其他', () async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'transport', amount: 50);
    store.addExpense(categoryId: 'snack', amount: 30);
    store.addExpense(categoryId: 'breakfast', amount: 20);
    store.addExpense(categoryId: 'daily', amount: 5);

    final slices = categorySlices(
      store,
      start: store.cycleStart,
      end: store.cycleEnd,
    );
    expect(
      slices.map((s) => s.def.id).toList(),
      <String>['transport', 'snack', 'breakfast', 'daily'],
    );
    // 第 4 名往后合并成「其他」
    expect(slices.skip(3).fold<double>(0, (a, s) => a + s.value), 5);
  });

  testWidgets('记一笔后剩余减少', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));

    await tester.tap(find.text('记一笔'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '6');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('¥754'), findsOneWidget);
  });

  testWidgets('首页日均把零花与交通分成两列', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.setCycleStart(DateTime.now().subtract(const Duration(days: 9)));
    store.addExpense(categoryId: 'snack', amount: 30);
    await tester.pumpWidget(BudgetApp(store: store));
    await tester.pumpAndSettle();

    // 表头 + 两行：日均额度 / 日均已花，两行都是「每天多少」
    expect(find.textContaining('日均预算', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('（以 28 天计）', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('（以 10 天计）', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('日均已花', findRichText: true), findsOneWidget);
    expect(find.text('零花'), findsOneWidget);
    // 「交通」既是列头也是分类行
    expect(find.text('交通'), findsWidgets);

    expect(store.dayLeft, 19);
    expect(store.dailyPocketSpent, 3);
    expect(store.dailyTransportSpent, 0);
    // 额度平摊到 28 天，已花按已过 10 天摊
    expect(store.dailyPocketBudget, closeTo(500 / 28, 0.001));
    expect(store.dailyTransportBudget, closeTo(260 / 28, 0.001));
    expect(store.dailyPocketLeft, closeTo(470 / 19, 0.001));
    expect(find.text('¥3'), findsOneWidget);
  });

  testWidgets('超支时剩余显示成负数', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 800);
    await tester.pumpWidget(BudgetApp(store: store));

    // 预算是 760，花 800 → 剩余 -40，而不是抹掉符号变成 40
    expect(find.text('本期剩余'), findsOneWidget);
    expect(find.text('¥-40'), findsOneWidget);
  });

  testWidgets('首页滚动分类列表时头部固定', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));
    await tester.pumpAndSettle();

    final headerBefore = tester.getRect(find.text('分类额度'));
    final cardBefore = tester.getRect(find.text('本期剩余'));

    await tester.drag(find.text('早餐'), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text('本期剩余')), cardBefore);
    expect(tester.getRect(find.text('分类额度')), headerBefore);
  });

  // ── 支出与退款 ──────────────────────────────────────────────────────

  test('退款冲减支出，且可退金额不超过原金额', () async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20);
    final record = store.records.first;

    expect(store.spentOf('snack'), 20);
    expect(store.refundableOf(record), 20);

    store.addRefund(categoryId: 'snack', amount: 20, refundOf: record.id);

    expect(store.spentOf('snack'), 0);
    expect(store.refundedOf(record.id), 20);
    expect(store.refundableOf(record), 0);
    expect(store.refundTotal, 20);
    expect(store.remaining, 760);
  });

  test('删除支出时连带删除挂在它下面的退款', () async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20);
    final record = store.records.first;
    store.addRefund(categoryId: 'snack', amount: 20, refundOf: record.id);

    store.deleteRecord(record.id);

    expect(store.records, isEmpty);
    expect(store.remaining, 760);
  });

  testWidgets('在明细页退款后剩余恢复', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20, note: '薯片');
    await tester.pumpWidget(BudgetApp(store: store));

    expect(find.text('¥740'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    await tester.pumpAndSettle();
    expect(find.text('共 1 笔 · ¥20'), findsOneWidget);

    // 明细行的标题是分类名，备注在副标题里
    await tester.tap(find.text('零食'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('退款'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('确认退款'));
    await tester.pumpAndSettle();

    expect(find.text('共 2 笔 · 支出 ¥20 · 退款 ¥20'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('¥760'), findsOneWidget);
  });

  test('补记：支出按所选时间入账，未来时间被压回现在', () async {
    final store = await BudgetStore.load();
    store.setCycleStart(DateTime.now().subtract(const Duration(days: 20)));
    final now = DateTime.now();

    store.addExpense(
      categoryId: 'snack',
      amount: 10,
      time: now.subtract(const Duration(days: 10)),
    );
    store.addExpense(
      categoryId: 'snack',
      amount: 5,
      time: now.add(const Duration(days: 2)),
    );

    final early = store.records.first;
    expect(early.time.isBefore(now.subtract(const Duration(days: 9))), isTrue);
    // 未来时间被压回现在
    expect(
      store.records.last.time.isBefore(now.add(const Duration(minutes: 1))),
      isTrue,
    );
  });

  testWidgets('明细页可以按金额排序，周期可折叠', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    final now = DateTime.now();
    store.addExpense(
      categoryId: 'transport',
      amount: 12,
      note: '公交',
      time: now.subtract(const Duration(hours: 2)),
    );
    store.addExpense(
      categoryId: 'transport',
      amount: 8,
      note: '地铁',
      time: now.subtract(const Duration(hours: 1)),
    );
    store.addExpense(categoryId: 'snack', amount: 20, note: '薯片');

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    await tester.pumpAndSettle();

    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    // 默认时间倒序：最新的一笔在最上面
    expect(top('-¥20'), lessThan(top('-¥8')));
    expect(top('-¥8'), lessThan(top('-¥12')));

    // 切到按金额：20 → 12 → 8
    await tester.tap(find.text('按金额'));
    await tester.pumpAndSettle();
    expect(top('-¥20'), lessThan(top('-¥12')));
    expect(top('-¥12'), lessThan(top('-¥8')));

    // 折叠本周期：记录收起，只剩汇总
    await tester.tap(find.text('本期'));
    await tester.pumpAndSettle();
    expect(find.text('-¥12'), findsNothing);
    expect(find.text('共 3 笔 · ¥40'), findsOneWidget);
  });

  // ── 统计页 ──────────────────────────────────────────────────────────

  testWidgets('统计页按分类显示占比与退款净额', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 20, note: '薯片');
    store.addExpense(categoryId: 'transport', amount: 65);
    final snack = store.records.first;
    store.addRefund(categoryId: 'snack', amount: 5, refundOf: snack.id);

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    expect(find.text('花费统计'), findsOneWidget);
    // 只有一个周期时，右侧不出现可切换的箭头
    expect(
      find.byKey(const ValueKey<String>('stats-cycle-menu')),
      findsNothing,
    );
    // 净额 15 + 65 = 80
    expect(find.text('¥15'), findsOneWidget);
    expect(find.text('¥65'), findsOneWidget);
    expect(find.text('19%'), findsOneWidget);
    expect(find.text('81%'), findsOneWidget);
  });

  testWidgets('统计页选中分类后展开这段时间的明细', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'transport', amount: 8, note: '地铁');
    store.addExpense(categoryId: 'transport', amount: 12, note: '公交');
    store.addExpense(categoryId: 'snack', amount: 20, note: '薯片');

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    expect(find.text('明细 2 笔'), findsNothing);

    await tester.tap(find.text('交通'));
    await tester.pumpAndSettle();

    expect(find.text('明细 2 笔'), findsOneWidget);
    expect(find.text('地铁'), findsOneWidget);
    expect(find.text('公交'), findsOneWidget);
    expect(find.text('薯片'), findsNothing);

    await tester.tap(find.text('看全部'));
    await tester.pumpAndSettle();
    expect(find.text('明细 2 笔'), findsNothing);
  });

  testWidgets('统计按周期第 1/2 周与整周期切窗口', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    store.setCycleStart(DateTime.now().subtract(const Duration(days: 10)));
    final now = DateTime.now();
    store.addExpense(
      categoryId: 'snack',
      amount: 10,
      time: now.subtract(const Duration(days: 9)),
    );
    store.addExpense(categoryId: 'snack', amount: 20);

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    // 默认落在当前所在周（第 10 天 → 第 2 周）
    // 金额同时出现在圆心和图例
    expect(find.text('¥20'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey<String>('stats-week-segment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第 1 周').last);
    await tester.pumpAndSettle();
    expect(find.text('¥10'), findsNWidgets(2));

    // 点右侧周期段：直接回到本周期的整期
    await tester.tap(find.byKey(const ValueKey<String>('stats-cycle-segment')));
    await tester.pumpAndSettle();
    expect(find.text('¥30'), findsNWidgets(2));
  });

  testWidgets('统计页可以切到上一期，周的范围跟着周期走', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    final now = DateTime.now();
    store.setCycleStart(now.subtract(const Duration(days: 6)));
    // 上一期的第 1 周
    store.addExpense(
      categoryId: 'snack',
      amount: 42,
      time: now.subtract(const Duration(days: 33)),
    );
    // 本期的第 1 周
    store.addExpense(categoryId: 'snack', amount: 7, time: now);

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    expect(find.text('¥7'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey<String>('stats-cycle-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('上一期').last);
    await tester.pumpAndSettle();

    expect(find.text('¥42'), findsNWidgets(2));
    expect(find.text('¥7'), findsNothing);
  });

  testWidgets('统计页空周期给出提示', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    expect(find.text('第 1 周还没有支出'), findsOneWidget);
    expect(find.text('记一笔之后，这里会显示各分类的占比'), findsOneWidget);
  });

  testWidgets('点击环形图上的扇区也能选中，再点看全部恢复', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'transport', amount: 65);
    store.addExpense(categoryId: 'snack', amount: 20);

    await tester.pumpWidget(BudgetApp(store: store));
    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();

    expect(find.text('¥85'), findsOneWidget);

    // 交通从 12 点方向开始，占 65/85 ≈ 76%，取 0.2rad 处的点
    final donut = find.byKey(const ValueKey<String>('stats-donut'));
    final center = tester.getCenter(donut);
    await tester.tapAt(
      center +
          Offset(
            101 * math.cos(-math.pi / 2 + 0.2),
            101 * math.sin(-math.pi / 2 + 0.2),
          ),
    );
    await tester.pumpAndSettle();

    expect(find.text('¥85'), findsNothing);
    expect(find.text('¥65'), findsNWidgets(3));
    expect(find.text('看全部'), findsOneWidget);

    await tester.tap(find.text('看全部'));
    await tester.pumpAndSettle();
    expect(find.text('¥85'), findsOneWidget);
  });

  // ── 分类与额度 ──────────────────────────────────────────────────────

  test('新增分类的额度从应急里划出', () async {
    final store = await BudgetStore.load();
    expect(store.categoryOf('buffer')!.limit, 92);

    final error = store.addCategory(
      name: '水果',
      iconKey: 'gift',
      limit: 20,
      inWeek: true,
    );

    expect(error, isNull);
    expect(store.categoryOf('buffer')!.limit, 72);
    expect(store.limitTotal, 760);
    expect(store.categories[store.categories.length - 1].id, 'buffer');
  });

  test('应急额度不够时不能新增分类', () async {
    final store = await BudgetStore.load();
    final error = store.addCategory(
      name: '水果',
      iconKey: 'gift',
      limit: 200,
      inWeek: true,
    );

    expect(error, '应急额度只剩 ¥92，不够划给新分类');
    expect(store.categories.length, 9);
  });

  test('新增分类改成按比例挤：总额不变，各项按比例缩小', () async {
    final store = await BudgetStore.load();
    final before = store.categoryOf('breakfast')!.limit;

    final error = store.addCategory(
      name: '水果',
      iconKey: 'gift',
      limit: 20,
      inWeek: true,
      source: LimitSource.proportional,
    );

    expect(error, isNull);
    expect(store.limitTotal, 760);
    expect(store.pocketTotal, 500);
    expect(store.categoryOf('breakfast')!.limit, lessThan(before));
    // 额度都是整数
    for (final c in store.categories) {
      expect(c.limit, c.limit.roundToDouble());
    }
  });

  test('编辑分类：改名或改额度，差额从应急走', () async {
    final store = await BudgetStore.load();

    final error = store.updateCategory(
      id: 'breakfast',
      name: '早饭',
      limit: 130,
      inWeek: true,
    );

    expect(error, isNull);
    expect(store.categoryName('breakfast'), '早饭');
    expect(store.categoryOf('breakfast')!.limit, 130);
    // 多出的 10 元从应急扣
    expect(store.categoryOf('buffer')!.limit, 82);
  });

  test('应急不够时不能把分类额度调大', () async {
    final store = await BudgetStore.load();
    final error = store.updateCategory(
      id: 'breakfast',
      name: '早餐',
      limit: 400,
      inWeek: true,
    );

    expect(error, '应急只剩 ¥92，不够加这么多');
    expect(store.categoryOf('breakfast')!.limit, 120);
  });

  test('交通和应急不能删', () async {
    final store = await BudgetStore.load();
    expect(store.removeCategory('transport'), '交通是固定分类，不能删除');
    expect(store.removeCategory('buffer'), '应急是兜底分类，不能删除');
    expect(store.categories.length, 9);
  });

  test('删除分类后额度回到应急，记录并入应急', () async {
    final store = await BudgetStore.load();
    store.addCategory(
      name: '水果',
      iconKey: 'gift',
      limit: 20,
      inWeek: true,
    );
    final fruit = store.categories.firstWhere((c) => c.name == '水果');
    store.addExpense(categoryId: fruit.id, amount: 8);
    expect(store.categoryOf('buffer')!.limit, 72);

    final error = store.removeCategory(fruit.id);

    expect(error, isNull);
    expect(store.categoryOf('buffer')!.limit, 92);
    expect(store.categories.length, 9);
    // 记录并入应急，账目不丢
    expect(store.records.single.categoryId, 'buffer');
    expect(store.spentOf('buffer'), 8);
  });

  test('新增分类不会让已有分类换配色', () async {
    final store = await BudgetStore.load();
    final colors = <String, int>{
      for (final c in store.categories) c.id: c.colorIndex,
    };

    store.addCategory(
      name: '水果',
      iconKey: 'gift',
      limit: 10,
      inWeek: true,
    );

    for (final c in store.categories) {
      if (colors.containsKey(c.id)) {
        expect(c.colorIndex, colors[c.id], reason: '${c.name} 配色变了');
      }
    }
    final used = store.categories.map((c) => c.colorIndex).toSet();
    expect(used.length, store.categories.length);
  });

  // ── 周期 ────────────────────────────────────────────────────────────

  test('周期到 28 天自动向前滚，记录不丢', () async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 12);
    store.setCycleStart(DateTime.now().subtract(const Duration(days: 40)));

    expect(store.dayIndex, 12);
    expect(store.records.single.amount, 12);
  });

  test('上一期的记录保留，但不算进本期的已花', () async {
    final store = await BudgetStore.load();
    final now = DateTime.now();
    store.addExpense(
      categoryId: 'snack',
      amount: 30,
      time: now.subtract(const Duration(days: 31)),
    );
    store.addExpense(categoryId: 'snack', amount: 5, time: now);

    expect(store.records.length, 2);
    expect(store.spentTotal, 5);
    expect(store.remaining, 755);
  });

  test('提前结束本期：挪周期起点，不清空记录', () async {
    final store = await BudgetStore.load();
    store.addExpense(categoryId: 'snack', amount: 40);
    expect(store.remaining, 720);

    store.endCycleEarly();

    expect(store.records.single.amount, 40);
    expect(store.dayIndex, 0);
    expect(store.spentTotal, 40);
  });

  // ── 设置页 ──────────────────────────────────────────────────────────

  testWidgets('设置页可以新建分类', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('settings-add-category')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '水果');
    await tester.enterText(find.byType(TextField).at(1), '20');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();

    expect(store.categories.any((c) => c.name == '水果'), isTrue);
  });

  testWidgets('改周期起点要二次确认，取消就不生效', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    final before = store.cycleStart;
    await tester.pumpWidget(BudgetApp(store: store));

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更改'));
    await tester.pumpAndSettle();

    expect(find.text('选择本期开始日期'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(store.cycleStart, before);
  });

  testWidgets('零花总额度填 0 时提示且不能保存', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设定总额度'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '0');
    await tester.pumpAndSettle();

    expect(find.text('零花总额度至少 ¥1，否则各分类额度都会变成 0。'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    // 弹窗没关，额度没变
    expect(find.text('设置总额度'), findsOneWidget);
    expect(store.pocketTotal, 500);
  });

  testWidgets('用掉超过预警阈值后，进度条变成琥珀色', (WidgetTester tester) async {
    final store = await BudgetStore.load();
    store.setWarnPercent(90);
    store.addExpense(categoryId: 'breakfast', amount: 60);
    await tester.pumpWidget(BudgetApp(store: store));
    await tester.pumpAndSettle();

    expect(_barColors(tester), isNot(contains(kWarnColor)));

    store.setWarnPercent(50);
    await tester.pumpAndSettle();
    expect(_barColors(tester), contains(kWarnColor));

    store.setWarnPercent(95);
    await tester.pumpAndSettle();
    expect(_barColors(tester), isNot(contains(kWarnColor)));
  });
  testWidgets('首页左右箭头翻看往期；只有一期时不显示箭头', (WidgetTester tester) async {
    useTallScreen(tester);
    final store = await BudgetStore.load();
    await tester.pumpWidget(BudgetApp(store: store));
    await tester.pumpAndSettle();

    // 只有一期：标题后面不给箭头
    expect(find.byTooltip('上一期'), findsNothing);
    expect(find.byTooltip('下一期'), findsNothing);

    // 造出上一期：周期起点前移，再补一条上一期的记录
    final now = DateTime.now();
    store.setCycleStart(now.subtract(const Duration(days: 30)));
    store.addExpense(
      categoryId: 'snack',
      amount: 12,
      time: now.subtract(const Duration(days: 10)),
    );
    store.addExpense(categoryId: 'snack', amount: 8);
    await tester.pumpAndSettle();

    expect(find.byTooltip('上一期'), findsOneWidget);
    expect(find.byTooltip('下一期'), findsOneWidget);

    // 翻到上一期：只剩那一期的 12 元，且不给「记一笔」避免记错周期
    await tester.tap(find.byTooltip('上一期'));
    await tester.pumpAndSettle();
    expect(find.text('往期剩余'), findsOneWidget);
    expect(find.text('¥748'), findsOneWidget);
    expect(find.text('记一笔'), findsNothing);

    // 翻回来
    await tester.tap(find.byTooltip('下一期'));
    await tester.pumpAndSettle();
    expect(find.text('本期剩余'), findsOneWidget);
    expect(find.text('记一笔'), findsOneWidget);
  });

}

List<Color?> _barColors(WidgetTester tester) {
  return tester
      .widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
      .map((w) => w.color)
      .toList();
}

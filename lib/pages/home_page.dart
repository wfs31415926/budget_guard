import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../typography.dart';
import 'add_record_page.dart';
import 'records_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';

/// 「日均已花」用的柔和红：够醒目，又不像 colorScheme.error 那样刺眼
const Color _spentTone = Color(0xFFC0554B);

/// 进度条配色：用满 → 红；超过预警阈值 → 琥珀；否则用主题色。
Color progressColor({
  required double ratio,
  required int warnPercent,
  required Color base,
  required Color over,
}) {
  if (ratio >= 1.0) return over;
  if (ratio >= warnPercent / 100) return kWarnColor;
  return base;
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.store});

  final BudgetStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final total = store.limitTotal;
        final ratio =
            total <= 0 ? 0.0 : (store.spentTotal / total).clamp(0.0, 1.0);

        return Scaffold(
          appBar: AppBar(
            title: const Text('预算管家'),
            actions: <Widget>[
              IconButton(
                tooltip: '统计',
                icon: StatsEntryIcon(store: store),
                onPressed: () => _push(context, StatsPage(store: store)),
              ),
              IconButton(
                tooltip: '明细',
                icon: const Icon(Icons.receipt_long_outlined),
                onPressed: () => _push(context, RecordsPage(store: store)),
              ),
              IconButton(
                tooltip: '设置',
                icon: const Icon(Icons.tune),
                onPressed: () => _push(context, SettingsPage(store: store)),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _push(context, AddRecordPage(store: store)),
            icon: const Icon(Icons.add),
            label: const Text('记一笔'),
          ),
          body: Column(
            children: <Widget>[
              // 固定区：本期剩余、本周/交通、分类额度标题都不随列表滚动
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  children: <Widget>[
                    _BalanceCard(store: store, ratio: ratio),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _MiniCard(
                            title: '本周零花',
                            icon: Icons.calendar_view_week_outlined,
                            remaining: store.weekRemaining,
                            limit: store.weekLimit,
                            ratio: store.weekLimit <= 0
                                ? 0
                                : store.weekSpent / store.weekLimit,
                            warnPercent: store.warnPercent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _MiniCard(
                            title: '交通余额',
                            icon: Icons.subway_outlined,
                            remaining: store.transportRemaining,
                            limit: store.limitOf('transport'),
                            ratio: store.limitOf('transport') <= 0
                                ? 0
                                : store.spentOf('transport') /
                                      store.limitOf('transport'),
                            warnPercent: store.warnPercent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    SectionHeader(
                      '分类额度',
                      padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
                      trailing: Text(
                        '共 ${store.categories.length} 项',
                        style: AppType.caption.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // 只有分类条目可以上下滑
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _CategoryCard(store: store),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.store, required this.ratio});

  final BudgetStore store;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final onColor = cs.onPrimaryContainer;
    final subtle = TextStyle(fontSize: 12.5, color: onColor.withValues(alpha: 0.78));

    // 列头（零花 / 交通）
    final headerStyle = TextStyle(
      fontSize: 11,
      color: onColor.withValues(alpha: 0.6),
    );
    // 数字统一等宽数字，四列数字才能在竖直方向对齐
    final numStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: onColor,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final spentStyle = numStyle.copyWith(color: _spentTone);
    final spentStyleSoft = numStyle.copyWith(
      color: _spentTone.withValues(alpha: 0.8),
    );

    // 标签后面紧跟一行小字注释，标清这行是用几天算出来的平均，
    // 否则「日均预算」和「日均已花」的分母不同容易看成同一口径
    final noteStyle = TextStyle(
      fontSize: 9.5,
      color: onColor.withValues(alpha: 0.55),
      height: 1.25,
    );

    // 两行都是「每天多少」：上面是额度平摊到 28 天的允许速度，
    // 下面是已花除以已过天数。分母统一成「天」，两个数才真的可比。
    final pocketFast =
        store.dailyPocketSpent > store.dailyPocketBudget + 0.004;
    final transportFast =
        store.dailyTransportSpent > store.dailyTransportBudget + 0.004;
    // 花得比平摊进度快 ≠ 超支：红了会让人以为总额爆了，
    // 所以「超进度」用预警色，真把这一份花光了才用红。
    final pocketOver = store.pocketRemaining < -0.004;
    final transportOver = store.transportRemaining < -0.004;
    final warnPocketStyle = numStyle.copyWith(color: kWarnColor);
    final warnTransportStyle = numStyle.copyWith(
      color: kWarnColor.withValues(alpha: 0.85),
    );
    TextStyle pocketSpentStyle() {
      if (pocketOver) return spentStyle;
      return pocketFast ? warnPocketStyle : numStyle;
    }

    TextStyle transportSpentStyle() {
      if (transportOver) return spentStyleSoft;
      return transportFast ? warnTransportStyle : numStyle;
    }

    // 超支时不再显示「¥-12」这种负号金额，改成明确的「超支」
    final overspent = store.remaining < -0.004;
    final left = overspent ? -store.remaining : store.remaining;

    return Card(
      elevation: 0,
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              overspent ? '本期超支' : '本期剩余',
              style: TextStyle(fontSize: 13, color: onColor.withValues(alpha: 0.85)),
            ),
            const SizedBox(height: 4),
            Text(
              '¥${money(left)}',
              style: TextStyle(
                fontSize: 40,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: overspent ? _spentTone : onColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              store.refundTotal > 0
                  ? '预算 ¥${money(store.limitTotal)} · 已花 ¥${money(store.spentTotal)} · 已退 ¥${money(store.refundTotal)}'
                  : '预算 ¥${money(store.limitTotal)} · 已花 ¥${money(store.spentTotal)}',
              style: subtle,
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: onColor.withValues(alpha: 0.18),
                color: progressColor(
                  ratio: store.limitTotal <= 0
                      ? 0
                      : store.spentTotal / store.limitTotal,
                  warnPercent: store.warnPercent,
                  base: cs.primary,
                  over: cs.error,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Text(
                  '第 ${store.dayIndex + 1} / 28 天 · 剩 ${BudgetStore.cycleDays - store.dayIndex} 天',
                  style: subtle,
                ),
                const Spacer(),
                Text(
                  '每天可花 ¥${money(store.dailyAllowance)}',
                  style: subtle,
                ),
              ],
            ),
            const SizedBox(height: 6),
            // 零花与交通分列：交通是月初一次性支出，混在一起会让「日均已花」
            // 看起来很吓人，而其实零花并没有超。两行两列对齐成表，方便
            // 横向比「额度 vs 已花」、纵向比「零花 vs 交通」。
            Table(
              columnWidths: const <int, TableColumnWidth>{
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
                2: FlexColumnWidth(),
              },
              children: <TableRow>[
                TableRow(
                  children: <Widget>[
                    const SizedBox.shrink(),
                    _cell('零花', headerStyle),
                    _cell('交通', headerStyle),
                  ],
                ),
                TableRow(
                  children: <Widget>[
                    _cellLabel(
                      '日均预算',
                      '（以 ${BudgetStore.cycleDays} 天计）',
                      subtle,
                      noteStyle,
                    ),
                    _cell('¥${money(store.dailyPocketBudget)}', numStyle),
                    _cell('¥${money(store.dailyTransportBudget)}', numStyle),
                  ],
                ),
                TableRow(
                  children: <Widget>[
                    _cellLabel(
                      '日均已花',
                      '（以 ${store.elapsedDays} 天计）',
                      subtle,
                      noteStyle,
                    ),
                    _cell(
                      '¥${money(store.dailyPocketSpent)}',
                      pocketSpentStyle(),
                    ),
                    _cell(
                      '¥${money(store.dailyTransportSpent)}',
                      transportSpentStyle(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 标签格：主标签后面紧跟一行小字注释（口径/分母），不换行
Widget _cellLabel(
  String main,
  String note,
  TextStyle mainStyle,
  TextStyle noteStyle,
) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(text: main, style: mainStyle),
          TextSpan(text: note, style: noteStyle),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.left,
    ),
  );
}

/// 表格单元格：上下留 3px，数字默认右对齐，纵向才能对齐比较
Widget _cell(String text, TextStyle style, [TextAlign align = TextAlign.right]) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text(text, style: style, textAlign: align),
  );
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.title,
    required this.icon,
    required this.remaining,
    required this.limit,
    required this.ratio,
    required this.warnPercent,
  });

  final String title;
  final IconData icon;
  final double remaining;
  final double limit;
  final double ratio;
  final int warnPercent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: cs.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 16, color: cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '¥${money(remaining < -0.004 ? -remaining : remaining)}',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: remaining < -0.004 ? _spentTone : cs.onSurface,
              ),
            ),
            Text(
              remaining < -0.004
                  ? '已超支 · 额度 ¥${money(limit)}'
                  : '额度 ¥${money(limit)}',
              style: AppType.caption.copyWith(
                color: remaining < -0.004 ? _spentTone : cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
                color: progressColor(
                  ratio: ratio,
                  warnPercent: warnPercent,
                  base: cs.primary,
                  over: cs.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.store});

  final BudgetStore store;

  @override
  Widget build(BuildContext context) {
    final list = store.categories;
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        // 底部留出悬浮按钮的高度，最后一条也能滚到按钮上方
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: list.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) => _CategoryRow(store: store, def: list[i]),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.store, required this.def});

  final BudgetStore store;
  final CategoryDef def;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final limit = store.limitOf(def.id);
    final spent = store.spentOf(def.id);
    final ratio = limit <= 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
    final over = spent > limit + 0.001;
    final barColor = progressColor(
      ratio: limit <= 0 ? 0 : spent / limit,
      warnPercent: store.warnPercent,
      base: cs.primary,
      over: cs.error,
    );

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RecordsPage(store: store, categoryId: def.id),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(def.icon, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Text(def.name, style: AppType.item),
                const Spacer(),
                Text(
                  '¥${money(spent)}',
                  style: AppType.number.copyWith(
                    color: over ? cs.error : cs.onSurface,
                  ),
                ),
                Text(
                  ' / ${money(limit)}',
                  style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                backgroundColor: cs.surfaceContainerHighest,
                color: barColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

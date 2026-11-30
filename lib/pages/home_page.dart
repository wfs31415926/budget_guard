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

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store});

  final BudgetStore store;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// 0 = 本期，1 = 上一期……往上翻只读，不给人「记一笔」记到错周期
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final total = store.limitTotal;
        final spent = store.spentTotalIn(_offset);
        final ratio = total <= 0 ? 0.0 : (spent / total).clamp(0.0, 1.0);
        final past = _offset > 0;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('预算管家'),
                if (store.cycleCount > 1) ...<Widget>[
                  const SizedBox(width: 10),
                  _CycleArrows(
                    canPrev: _offset < store.cycleCount - 1,
                    canNext: _offset > 0,
                    onPrev: () => setState(() => _offset++),
                    onNext: () => setState(() => _offset--),
                  ),
                ],
              ],
            ),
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
          floatingActionButton: past
              ? null
              : FloatingActionButton.extended(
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
                    _BalanceCard(
                      store: store,
                      ratio: ratio,
                      offset: _offset,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: past
                              ? _MiniCard(
                                  title: '零花已花',
                                  icon: Icons.calendar_view_week_outlined,
                                  value: store.pocketSpentIn(_offset),
                                  limit: store.pocketTotal,
                                  warnPercent: store.warnPercent,
                                  spentMode: true,
                                )
                              : _MiniCard(
                                  title: '本周零花',
                                  icon: Icons.calendar_view_week_outlined,
                                  value: store.weekRemaining,
                                  limit: store.weekLimit,
                                  ratio: store.weekLimit <= 0
                                      ? 0
                                      : store.weekSpent / store.weekLimit,
                                  warnPercent: store.warnPercent,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: past
                              ? _MiniCard(
                                  title: '交通已花',
                                  icon: Icons.subway_outlined,
                                  value: store.spentOfIn('transport', _offset),
                                  limit: store.limitOf('transport'),
                                  warnPercent: store.warnPercent,
                                  spentMode: true,
                                )
                              : _MiniCard(
                                  title: '交通余额',
                                  icon: Icons.subway_outlined,
                                  value: store.transportRemaining,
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
                    const SizedBox(height: 12),
                    SectionHeader(
                      '分类额度',
                      padding: const EdgeInsets.fromLTRB(0, 2, 0, 6),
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
                  child: _CategoryCard(store: store, offset: _offset),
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

/// 标题右侧的双箭头：两个实心三角各指一侧，中间留一道缝。
/// 左半切换上一期、右半切回下一期；只有一期数据时调用方不渲染。
class _CycleArrows extends StatelessWidget {
  const _CycleArrows({
    required this.canPrev,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
  });

  final bool canPrev;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dim = cs.onSurface.withValues(alpha: 0.16);
    return SizedBox(
      width: 34,
      height: 10,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _DoubleArrowPainter(
                leftColor: canPrev ? cs.onSurface : dim,
                rightColor: canNext ? cs.onSurface : dim,
              ),
            ),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Tooltip(
                  message: '上一期',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: canPrev ? onPrev : null,
                  ),
                ),
              ),
              Expanded(
                child: Tooltip(
                  message: '下一期',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: canNext ? onNext : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 两枚实心箭头：三角头 + 短尾巴，中间被同一条斜线劈开，两半互补。
class _DoubleArrowPainter extends CustomPainter {
  const _DoubleArrowPainter({
    required this.leftColor,
    required this.rightColor,
  });

  final Color leftColor;
  final Color rightColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double cy = h / 2;
    final double mid = w / 2;

    // 整体缩到 3/4 后，保持尾巴可见长度不变（≈9dp），差值全部由头部吸收
    final double headW = mid - 1.25 - 9.0;
    final double tailH = h * 0.46;     // 尾巴厚度
    final double top = cy - tailH / 2;
    final double bottom = cy + tailH / 2;

    const double gap = 2.5;            // 斜缝宽度
    final double slant = h * 0.32;     // 斜切水平位移

    final double cutTopL = mid - gap / 2 - slant / 2;
    final double cutTopR = mid + gap / 2 - slant / 2;
    final double cutBotL = mid - gap / 2 + slant / 2;
    final double cutBotR = mid + gap / 2 + slant / 2;

    // 两半的尾巴都伸到中线以外，由同一条斜线切掉多余部分 → 天然互补
    final Path left = Path()
      ..moveTo(0, cy)
      ..lineTo(headW, 0)
      ..lineTo(headW, top)
      ..lineTo(mid + 5, top)
      ..lineTo(mid + 5, bottom)
      ..lineTo(headW, bottom)
      ..lineTo(headW, h)
      ..close();

    final Path right = Path()
      ..moveTo(w, cy)
      ..lineTo(w - headW, 0)
      ..lineTo(w - headW, top)
      ..lineTo(mid - 5, top)
      ..lineTo(mid - 5, bottom)
      ..lineTo(w - headW, bottom)
      ..lineTo(w - headW, h)
      ..close();

    final Path leftClip = Path()
      ..moveTo(-1, -1)
      ..lineTo(cutTopL, -1)
      ..lineTo(cutBotL, h + 1)
      ..lineTo(-1, h + 1)
      ..close();

    final Path rightClip = Path()
      ..moveTo(cutTopR, -1)
      ..lineTo(w + 1, -1)
      ..lineTo(w + 1, h + 1)
      ..lineTo(cutBotR, h + 1)
      ..close();

    final Paint paint = Paint()..isAntiAlias = true;
    canvas.drawPath(
      Path.combine(PathOperation.intersect, left, leftClip),
      paint..color = leftColor,
    );
    canvas.drawPath(
      Path.combine(PathOperation.intersect, right, rightClip),
      paint..color = rightColor,
    );
  }

  @override
  bool shouldRepaint(covariant _DoubleArrowPainter oldDelegate) =>
      oldDelegate.leftColor != leftColor ||
      oldDelegate.rightColor != rightColor;
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.store,
    required this.ratio,
    this.offset = 0,
  });

  final BudgetStore store;
  final double ratio;

  /// 0 = 本期，>0 = 往前看的期数（只读）
  final int offset;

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

    // 往期只读：数字一概按「第 offset 期」的时间窗重算
    final past = offset > 0;
    final spent = past ? store.spentTotalIn(offset) : store.spentTotal;
    final refunded = past ? store.refundTotalIn(offset) : store.refundTotal;
    final remaining = store.limitTotal - spent;

    // 剩余就是「预算 − 已花」，超支时自然为负，不再把负号抹掉
    final overspent = remaining < -0.004;

    final cycleStart = store.cycleStartAt(offset);
    final rangeEnd = cycleStart.add(const Duration(days: BudgetStore.cycleDays - 1));
    String two(int v) => v.toString().padLeft(2, '0');
    final rangeText =
        '${cycleStart.year}/${two(cycleStart.month)}/${two(cycleStart.day)}'
        ' – ${two(rangeEnd.month)}/${two(rangeEnd.day)}';

    return Card(
      elevation: 0,
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              past ? '往期剩余' : '本期剩余',
              style: TextStyle(fontSize: 12.5, color: onColor.withValues(alpha: 0.85)),
            ),
            const SizedBox(height: 2),
            Text(
              '¥${money(remaining)}',
              style: TextStyle(
                fontSize: 33,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: overspent ? _spentTone : onColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              refunded > 0
                  ? '预算 ¥${money(store.limitTotal)} · 已花 ¥${money(spent)} · 已退 ¥${money(refunded)}'
                  : '预算 ¥${money(store.limitTotal)} · 已花 ¥${money(spent)}',
              style: subtle,
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: onColor.withValues(alpha: 0.18),
                color: progressColor(
                  ratio: store.limitTotal <= 0
                      ? 0
                      : spent / store.limitTotal,
                  warnPercent: store.warnPercent,
                  base: cs.primary,
                  over: cs.error,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Text(
                  past
                      ? '$rangeText · 已结束'
                      : '第 ${store.dayIndex + 1} / 28 天 · 剩 ${BudgetStore.cycleDays - store.dayIndex} 天',
                  style: subtle,
                ),
                const Spacer(),
                Text(
                  past
                      ? '日均已花 ¥${money(spent / BudgetStore.cycleDays)}'
                      : '每天可花 ¥${money(store.dailyAllowance)}',
                  style: subtle,
                ),
              ],
            ),
            const SizedBox(height: 2),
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
                      past
                          ? '（以 ${BudgetStore.cycleDays} 天计）'
                          : '（以 ${store.elapsedDays} 天计）',
                      subtle,
                      noteStyle,
                    ),
                    _cell(
                      '¥${money(past ? store.pocketSpentIn(offset) / BudgetStore.cycleDays : store.dailyPocketSpent)}',
                      pocketSpentStyle(),
                    ),
                    _cell(
                      '¥${money(past ? store.spentOfIn('transport', offset) / BudgetStore.cycleDays : store.dailyTransportSpent)}',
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
    padding: const EdgeInsets.symmetric(vertical: 2),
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
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(text, style: style, textAlign: align),
  );
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.title,
    required this.icon,
    required this.value,
    required this.limit,
    required this.warnPercent,
    this.ratio = 0,
    this.spentMode = false,
  });

  final String title;
  final IconData icon;

  /// 正常模式是「剩余」，spentMode 下是「已花」
  final double value;
  final double limit;
  final double ratio;
  final int warnPercent;
  final bool spentMode;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final over = spentMode ? value > limit + 0.004 : value < -0.004;
    final big = value;
    final shownRatio = spentMode
        ? (limit <= 0 ? 0.0 : (value / limit).clamp(0.0, 1.0))
        : ratio;
    return Card(
      elevation: 0,
      color: cs.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 15, color: cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 3),
            // 额度与金额同一行，省掉一行副标题，把高度让给下面的分类列表
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '¥${money(big)}',
                  style: TextStyle(
                    fontSize: 19,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: over ? _spentTone : cs.onSurface,
                  ),
                ),
                const Spacer(),
                Text(
                  '额度 ¥${money(limit)}',
                  style: AppType.caption.copyWith(
                    color: over ? _spentTone : cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: shownRatio.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
                color: progressColor(
                  ratio: shownRatio,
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
  const _CategoryCard({required this.store, this.offset = 0});

  final BudgetStore store;
  final int offset;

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
        itemBuilder: (context, i) =>
            _CategoryRow(store: store, def: list[i], offset: offset),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.store,
    required this.def,
    this.offset = 0,
  });

  final BudgetStore store;
  final CategoryDef def;
  final int offset;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final limit = store.limitOf(def.id);
    final spent = store.spentOfIn(def.id, offset);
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
                Icon(def.icon, size: 18, color: categoryColorOf(def)),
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

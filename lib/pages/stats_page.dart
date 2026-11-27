import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../typography.dart';

/// 分类配色：顺序稳定，同分类在任何窗口里颜色一致。
const List<Color> kSlicePalette = <Color>[
  Color(0xFF2E7D6F),
  Color(0xFF5C9DFF),
  Color(0xFFF2A94C),
  Color(0xFFE5716B),
  Color(0xFF8E7CC3),
  Color(0xFF4FB3A9),
  Color(0xFFD9B44A),
  Color(0xFF7FA05A),
  Color(0xFFB0879B),
];

/// 环形图几何参数：画布 240、环宽 26，半径留出选中放大的余量。
const double _ringSize = 240;
const double _ringThickness = 26;
const double _ringRadius = _ringSize / 2 - _ringThickness / 2 - 6;

String _percent(double value, double total) {
  final p = total <= 0 ? 0.0 : value / total * 100;
  return p >= 10 ? '${p.toStringAsFixed(0)}%' : '${p.toStringAsFixed(1)}%';
}

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.store});

  final BudgetStore store;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage>
    with SingleTickerProviderStateMixin {
  /// 当前查看的周（0 起算），默认落在所在的那一周
  late int _week = widget.store.weekIndex;

  /// true = 选中的那一期整 28 天
  bool _wholeCycle = false;

  /// 看的是哪一期：0 = 本周期，1 = 上一期，以此类推
  int _cycleOffset = 0;

  /// 当前高亮的分类；空表示未选择
  String? _selectedId;
  String? _prevId;

  /// 高亮过渡动画。在 initState 里就建好：空态（没有任何支出）时
  /// 不会用到它，如果留成 late 惰性初始化，dispose() 里第一次访问会
  /// 在已经 deactivate 的 Element 上去查 TickerMode，直接抛异常。
  late final AnimationController _focus;

  @override
  void initState() {
    super.initState();
    _focus = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..value = 1;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    setState(() {
      _prevId = _selectedId;
      _selectedId = _selectedId == id ? null : id;
    });
    _focus.forward(from: 0);
  }

  void _clearSelection() {
    if (_selectedId == null) return;
    setState(() {
      _prevId = _selectedId;
      _selectedId = null;
    });
    _focus.forward(from: 0);
  }

  /// 换窗口：清掉高亮，回到「看整体」的状态
  void _selectWeek(int index) {
    _clearSelection();
    setState(() {
      _week = index;
      _wholeCycle = false;
    });
  }

  /// 换周期：直接看这个周期的整期；周的选择仍保留着，
  /// 回到周视图时还是原来那一周
  void _selectCycle(int offset) {
    if (offset == _cycleOffset && _wholeCycle) return;
    _clearSelection();
    setState(() {
      _cycleOffset = offset;
      _wholeCycle = true;
    });
  }

  /// 点左边的周按钮：
  /// - 当前在看本周期 → 直接回到上次看的那一周，不弹选择
  /// - 当前已经在看某一周 → 再点才弹出选周菜单
  void _handleWeekTap(BuildContext anchor) {
    if (_wholeCycle) {
      _clearSelection();
      setState(() => _wholeCycle = false);
      return;
    }
    _openWeekMenu(anchor);
  }

  /// 当前选中的周期名：本周期 / 上一期 / 前 N 期（菜单里用完整说法）
  String get _cycleLabel {
    if (_cycleOffset == 0) return '本周期';
    if (_cycleOffset == 1) return '上一期';
    return '前 $_cycleOffset 期';
  }

  String get _label => _wholeCycle ? _cycleLabel : '第 ${_week + 1} 周';

  /// 选中的那一期的第一天
  DateTime get _cycleStart => widget.store.cycleStartAt(_cycleOffset);

  /// 空态标题：分清「还没开始 / 还没记账 / 全退回去了」三种情况，
  /// 否则刚进入新周期时会看到「本周期还没有支出」，容易被当成数据丢了。
  String _emptyTitle({
    required List<SpendRecord> items,
    required DateTime start,
    required DateTime now,
  }) {
    if (start.isAfter(now)) return '$_label还没开始';
    if (items.isEmpty) return '$_label还没有支出';
    // 有记录但净额 ≤ 0：钱都退回来了（或金额为 0 的历史数据）
    return '$_label的钱已经全退回来了';
  }

  String _emptyHint({required List<SpendRecord> items}) {
    if (items.isEmpty) return '记一笔之后，这里会显示各分类的占比';
    return '退款已经把这一期的支出抵掉了，这里暂时没有可看的数据';
  }

  /// 弹出「第 1–4 周」菜单，锚点用被点的那个按钮
  Future<void> _openWeekMenu(BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final overlay = Overlay.of(anchor).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    // 锚点用按钮自身的矩形，但整体下移到按钮下方 8dp：
    // showMenu 会把菜单顶边贴在锚点矩形顶部，直接用按钮矩形会盖住按钮
    final rect = Rect.fromPoints(
      box.localToGlobal(Offset.zero, ancestor: overlay),
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
    );
    const gap = 8.0;
    final position = RelativeRect.fromLTRB(
      rect.left,
      rect.bottom + gap,
      overlay.size.width - rect.right,
      overlay.size.height - rect.bottom - gap,
    );

    final cs = Theme.of(anchor).colorScheme;
    // 只有第 1–4 周；「整期」是右侧周期按钮的动作
    final picked = await showMenu<int>(
      context: anchor,
      position: position,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: <PopupMenuEntry<int>>[
        for (var i = 0; i < 4; i++)
          PopupMenuItem<int>(
            value: i,
            child: _menuRow(
              cs: cs,
              active: !_wholeCycle && i == _week,
              title: '第 ${i + 1} 周',
              range: _rangeLabel(
                widget.store.weekStartIn(_cycleOffset, i),
              ),
              titleWidth: 84,
            ),
          ),
      ],
    );
    if (picked != null) _selectWeek(picked);
  }

  /// 弹出周期列表（本周期 / 上一期 / …），锚点用右侧按钮
  Future<void> _openCycleMenu(BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final overlay = Overlay.of(anchor).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final rect = Rect.fromPoints(
      box.localToGlobal(Offset.zero, ancestor: overlay),
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
    );
    const gap = 8.0;
    final position = RelativeRect.fromLTRB(
      rect.left,
      rect.bottom + gap,
      overlay.size.width - rect.right,
      overlay.size.height - rect.bottom - gap,
    );

    final cs = Theme.of(anchor).colorScheme;
    final count = widget.store.cycleCount.clamp(1, 12);
    final picked = await showMenu<int>(
      context: anchor,
      position: position,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: <PopupMenuEntry<int>>[
        for (var i = 0; i < count; i++)
          PopupMenuItem<int>(
            value: i,
            child: _menuRow(
              cs: cs,
              active: i == _cycleOffset,
              title: i == 0
                  ? '本周期'
                  : (i == 1 ? '上一期' : '往前 $i 期'),
              range: _cycleRangeLabel(widget.store.cycleStartAt(i)),
              titleWidth: 84,
            ),
          ),
      ],
    );
    if (picked != null) _selectCycle(picked);
  }

  Widget _menuRow({
    required ColorScheme cs,
    required bool active,
    required String title,
    required String range,
    required double titleWidth,
  }) {
    return Row(
      children: <Widget>[
        Icon(
          active ? Icons.check : Icons.circle_outlined,
          size: 16,
          color: active ? cs.primary : Colors.transparent,
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: titleWidth,
          child: Text(
            title,
            style: TextStyle(
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        Text(range, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('花费统计')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          // 窗口按「周期 + 周」切：选中周期里的某一周 7 天，或整期 28 天
          final cycleStart = _cycleStart;
          final start = _wholeCycle
              ? cycleStart
              : widget.store.weekStartIn(_cycleOffset, _week);
          final windowDays = _wholeCycle ? BudgetStore.cycleDays : 7;
          final end = start.add(Duration(days: windowDays));
          final items = widget.store.recordsBetween(start, end);

          // 按分类累计净额（支出为正、退款为负），从大到小
          final slices =
              categorySlices(widget.store, start: start, end: end);
          final total = slices.fold(0.0, (a, s) => a + s.value);

          // 分类消失（比如切窗口）时清掉选择
          if (_selectedId != null &&
              !slices.any((s) => s.def.id == _selectedId)) {
            _selectedId = null;
            _prevId = null;
          }

          final refunded = items
              .where((r) => r.refund)
              .fold(0.0, (a, r) => a + r.amount);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: <Widget>[
              Center(
                child: _PeriodSwitcher(
                  weekLabel: _wholeCycle ? '整期' : '第 ${_week + 1} 周',
                  weekActive: !_wholeCycle,
                  onWeekTap: _handleWeekTap,
                  cycleLabel: _cycleLabel,
                  onCycleTap: (BuildContext _) => _selectCycle(0),
                  // 只有一个周期时没什么可切的，连箭头一起收起来
                  onCycleMenu: widget.store.cycleCount > 1 ? _openCycleMenu : null,
                ),
              ),
              const SizedBox(height: 24),
              if (total <= 0)
                _Empty(
                  title: _emptyTitle(items: items, start: start, now: DateTime.now()),
                  hint: _emptyHint(items: items),
                  cs: cs,
                )
              else
                AnimatedBuilder(
                  animation: _focus,
                  builder: (context, _) {
                    final t = _focus.value;
                    final emphasis = <String, double>{
                      for (final s in slices)
                        s.def.id: s.def.id == _selectedId
                            ? t
                            : (s.def.id == _prevId ? 1 - t : 0.0),
                    };
                    final focus = emphasis.values.isEmpty
                        ? 0.0
                        : emphasis.values.reduce(math.max);
                    CategorySlice? selected;
                    for (final s in slices) {
                      if (s.def.id == _selectedId) selected = s;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: _Donut(
                            slices: slices,
                            total: total,
                            label: _label,
                            selected: selected,
                            emphasis: emphasis,
                            focus: focus,
                            onHit: _toggle,
                            onMiss: _clearSelection,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '共 ${items.where((r) => !r.refund).length} 笔 · '
                          '日均 ¥${money(total / windowDays)}'
                          '${refunded > 0 ? ' · 已抵扣退款 ¥${money(refunded)}' : ''}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (selected == null)
                          Text(
                            '点扇区或图例，只看这一项',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                            ),
                          )
                        else
                          Center(
                            child: FilledButton.tonalIcon(
                              onPressed: _clearSelection,
                              icon: const Icon(Icons.donut_large, size: 18),
                              label: const Text('看全部'),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        Text(
                          '分类占比',
                          style: AppType.section.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          elevation: 0,
                          color: cs.surfaceContainerLow,
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: <Widget>[
                              for (var i = 0; i < slices.length; i++) ...<Widget>[
                                _LegendRow(
                                  slice: slices[i],
                                  total: total,
                                  selected: slices[i].def.id == _selectedId,
                                  dimmed: _selectedId != null &&
                                      slices[i].def.id != _selectedId,
                                  onTap: () => _toggle(slices[i].def.id),
                                ),
                                // 选中后在该行下方展开这段时间的明细
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 180),
                                  alignment: Alignment.topCenter,
                                  curve: Curves.easeOut,
                                  child: slices[i].def.id == _selectedId
                                      ? _CategoryRecords(
                                          slice: slices[i],
                                          records: items
                                              .where((r) =>
                                                  r.categoryId ==
                                                  slices[i].def.id)
                                              .toList()
                                            ..sort((a, b) =>
                                                b.time.compareTo(a.time)),
                                          cs: cs,
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                if (i != slices.length - 1) const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class CategorySlice {
  const CategorySlice(this.def, this.value, this.color);

  final CategoryDef def;
  final double value;
  final Color color;
}

/// 时间窗 [start, end) 内的分类净额（支出为正、退款为负），金额从大到小。
/// 统计页和首页入口图标共用，保证两处配色与口径一致。
List<CategorySlice> categorySlices(
  BudgetStore store, {
  required DateTime start,
  required DateTime end,
}) {
  final items = store.recordsBetween(start, end);

  final net = <String, double>{};
  for (final r in items) {
    net[r.categoryId] = (net[r.categoryId] ?? 0) + r.signedAmount;
  }

  final slices = <CategorySlice>[];
  final categories = store.categories;
  for (var i = 0; i < categories.length; i++) {
    final c = categories[i];
    final value = net[c.id] ?? 0;
    if (value <= 0.004) continue;
    // 配色跟着分类走（建分类时定下的 colorIndex），不随位置变化：
    // 新增/删除分类、跨窗口切换都不会让老分类换颜色。
    final slot = c.colorIndex >= 0 ? c.colorIndex : i;
    slices.add(
      CategorySlice(c, value, kSlicePalette[slot % kSlicePalette.length]),
    );
  }
  slices.sort((a, b) => b.value.compareTo(a.value));
  return slices;
}

/// 统计入口图标：迷你环形图。
///
/// 取**本周期（固定 28 天）**花费最高的三个分类，按金额占比画扇区，其余分类
/// 合并成灰色「其他」；没有任何记录时画一圈灰色细环。配色与统计页「本周期」
/// 一致。
class StatsEntryIcon extends StatelessWidget {
  const StatsEntryIcon({
    super.key,
    required this.store,
    this.size = 24,
  });

  final BudgetStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final slices = categorySlices(
      store,
      start: store.cycleStart,
      end: store.cycleEnd,
    );
    final top = slices.take(3).toList();
    final other = slices.skip(3).fold<double>(0, (a, s) => a + s.value);

    final segments = <_MiniSegment>[
      for (final s in top) _MiniSegment(s.value, s.color),
      if (other > 0) _MiniSegment(other, cs.outline.withValues(alpha: 0.45)),
    ];

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        key: const ValueKey<String>('stats-entry-icon'),
        painter: _MiniDonutPainter(
          segments: segments,
          emptyColor: cs.outline.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

class _MiniSegment {
  const _MiniSegment(this.value, this.color);

  final double value;
  final Color color;
}

/// 迷你环：从 12 点顺时针排布，段与段之间留一点缝，24px 下也能看出边界。
class _MiniDonutPainter extends CustomPainter {
  _MiniDonutPainter({required this.segments, required this.emptyColor});

  final List<_MiniSegment> segments;
  final Color emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final thickness = size.width * 0.17;
    final radius = size.width / 2 - thickness / 2 - 0.5;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.butt;

    final total = segments.fold<double>(0, (a, s) => a + s.value);
    if (total <= 0) {
      canvas.drawCircle(
        rect.center,
        radius,
        paint..color = emptyColor,
      );
      return;
    }

    // 单段时整圈不留缝
    final gap = segments.length > 1 ? 0.10 : 0.0;
    var start = -math.pi / 2;
    for (final s in segments) {
      final sweep = s.value / total * 2 * math.pi;
      final drawSweep = math.max(sweep - gap, 0.02);
      canvas.drawArc(rect, start + gap / 2, drawSweep, false, paint..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_MiniDonutPainter old) {
    if (old.segments.length != segments.length) return true;
    for (var i = 0; i < segments.length; i++) {
      if (old.segments[i].value != segments[i].value ||
          old.segments[i].color != segments[i].color) {
        return true;
      }
    }
    return old.emptyColor != emptyColor;
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.total,
    required this.label,
    required this.selected,
    required this.emphasis,
    required this.focus,
    required this.onHit,
    required this.onMiss,
  });

  final List<CategorySlice> slices;
  final double total;
  final String label;
  final CategorySlice? selected;
  final Map<String, double> emphasis;
  final double focus;
  final void Function(String categoryId) onHit;
  final VoidCallback onMiss;

  /// 把点击坐标换算成命中的扇区；点在环带外返回 null。
  CategorySlice? _hitTest(Offset local) {
    const center = Offset(_ringSize / 2, _ringSize / 2);
    final v = local - center;
    final d = v.distance;
    final inner = _ringRadius - _ringThickness / 2 - 8;
    final outer = _ringRadius + _ringThickness / 2 + 12;
    if (d < inner || d > outer || total <= 0) return null;

    var angle = math.atan2(v.dy, v.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var acc = 0.0;
    for (final s in slices) {
      final sweep = s.value / total * 2 * math.pi;
      if (angle >= acc && angle < acc + sweep) return s;
      acc += sweep;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      key: const ValueKey<String>('stats-donut'),
      width: _ringSize,
      height: _ringSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final hit = _hitTest(details.localPosition);
          if (hit != null) {
            onHit(hit.def.id);
          } else {
            onMiss();
          }
        },
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            CustomPaint(
              size: const Size.square(_ringSize),
              painter: _DonutPainter(
                slices: slices,
                total: total,
                progress: 1,
                emphasis: emphasis,
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onMiss,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        selected == null ? label : selected!.def.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected == null
                              ? FontWeight.w400
                              : FontWeight.w600,
                          color: selected == null
                              ? cs.onSurfaceVariant
                              : selected!.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '¥${money(selected?.value ?? total)}',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (selected != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          _percent(selected!.value, total),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.slices,
    required this.total,
    required this.progress,
    required this.emphasis,
  });

  final List<CategorySlice> slices;
  final double total;
  final double progress;
  final Map<String, double> emphasis;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxEmph = emphasis.values.isEmpty
        ? 0.0
        : emphasis.values.reduce(math.max);

    var start = -math.pi / 2;
    for (final s in slices) {
      final full = total <= 0 ? 0.0 : s.value / total * 2 * math.pi;
      final sweep = full * progress;
      final gap = full > 0.09 ? 0.03 : 0.0;

      final e = emphasis[s.def.id] ?? 0.0;
      // 选中的加粗外扩，其余按焦点程度压暗
      final alpha = (e >= maxEmph - 1e-6) ? 1.0 : (1.0 - 0.62 * maxEmph);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _ringThickness + 8 * e
        ..color = s.color.withValues(alpha: alpha.clamp(0.0, 1.0))
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: _ringRadius),
        start + gap / 2,
        math.max(0, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.total != total ||
      oldDelegate.slices != slices ||
      oldDelegate.emphasis != emphasis;
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.total,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final CategorySlice slice;
  final double total;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: dimmed ? 0.45 : 1,
        child: Container(
          color: selected ? slice.color.withValues(alpha: 0.10) : null,
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: slice.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Icon(slice.def.icon, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  slice.def.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              Text(
                '¥${money(slice.value)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 46,
                child: Text(
                  _percent(slice.value, total),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryRecords extends StatelessWidget {
  const _CategoryRecords({
    required this.slice,
    required this.records,
    required this.cs,
  });

  final CategorySlice slice;
  final List<SpendRecord> records;
  final ColorScheme cs;

  static const int _maxRows = 8;

  /// 按日期分组：换天时插一行日期，同一天的条目只显示时分
  List<Widget> _rows(List<SpendRecord> records) {
    final out = <Widget>[];
    String? lastDay;
    for (final r in records) {
      final day = dayLabel(r.time);
      if (day != lastDay) {
        lastDay = day;
        out.add(
          Padding(
            padding: EdgeInsets.only(top: out.isEmpty ? 0 : 8, bottom: 2),
            child: Text(
              day,
              style: AppType.caption.copyWith(
                fontSize: 11.5,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        );
      }
      out.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 44,
                child: Text(
                  clockLabel(r.time),
                  style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  r.note.isEmpty ? '无备注' : r.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    color: r.note.isEmpty
                        ? cs.onSurfaceVariant.withValues(alpha: 0.6)
                        : cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                r.refund ? '+¥${money(r.amount)}' : '¥${money(r.amount)}',
                style: AppType.number.copyWith(
                  fontSize: 13,
                  color: r.refund ? cs.primary : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return Container(
        width: double.infinity,
        color: slice.color.withValues(alpha: 0.06),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Text(
          '这段时间没有「${slice.def.name}」的记录',
          style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
        ),
      );
    }

    final shown = records.take(_maxRows).toList();
    final hidden = records.length - shown.length;
    final refunded = records
        .where((r) => r.refund)
        .fold(0.0, (a, r) => a + r.amount);

    return Container(
      width: double.infinity,
      color: slice.color.withValues(alpha: 0.06),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '明细 ${records.length} 笔',
                style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
              ),
              const Spacer(),
              if (refunded > 0)
                Text(
                  '已退 ¥${money(refunded)}',
                  style: AppType.caption.copyWith(color: cs.primary),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ..._rows(shown),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '还有 $hidden 笔，去「明细」看全部',
                style: AppType.caption.copyWith(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.hint, required this.cs});

  final String title;
  final String hint;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.donut_large_outlined,
            size: 56,
            color: cs.onSurfaceVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分段控件：左边「第 N 周」，右边周期选择，两段共用外框。
class _PeriodSwitcher extends StatelessWidget {
  const _PeriodSwitcher({
    required this.weekLabel,
    required this.weekActive,
    required this.onWeekTap,
    required this.cycleLabel,
    required this.onCycleTap,
    this.onCycleMenu,
  });

  final String weekLabel;
  final bool weekActive;
  final void Function(BuildContext anchor) onWeekTap;
  final String cycleLabel;
  final void Function(BuildContext anchor) onCycleTap;
  final void Function(BuildContext anchor)? onCycleMenu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);

    // 固定宽度：切换周期时标签长短变化，按钮不会忽大忽小
    final content = SizedBox(
      width: 252,
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _Segment(
                key: const ValueKey<String>('stats-week-segment'),
                icon: Icons.event_note,
                label: weekLabel,
                active: weekActive,
                onTap: onWeekTap,
                trailingIcon: Icons.expand_more,
              ),
            ),
            Container(width: 1, color: cs.outline),
            Expanded(
              child: _Segment(
                key: const ValueKey<String>('stats-cycle-segment'),
                icon: Icons.timelapse,
                label: cycleLabel,
                active: !weekActive,
                onTap: onCycleTap,
                trailingIcon: onCycleMenu == null ? null : Icons.expand_more,
                trailingKey: const ValueKey<String>('stats-cycle-menu'),
                onTrailingTap: onCycleMenu,
              ),
            ),
          ],
        ),
      ),
    );

    // 外框单独画在最上层，避免被选中段的填充色盖住
    return Stack(
      children: <Widget>[
        ClipRRect(borderRadius: radius, child: content),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: cs.outline),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 分段控件的一半：文字区和右侧的 ▾ 是两个独立热区，
/// 点文字和点 ▾ 可以指向不同动作，回调里带上自己的 context 做菜单锚点。
class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.trailingIcon,
    this.trailingKey,
    this.onTrailingTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final void Function(BuildContext anchor) onTap;
  final IconData? trailingIcon;
  final Key? trailingKey;
  final void Function(BuildContext anchor)? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = active ? cs.onPrimaryContainer : cs.onSurfaceVariant;

    return Material(
      color: active ? cs.primaryContainer : cs.surface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: InkWell(
              onTap: () => onTap(context),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  10,
                  onTrailingTap == null ? 12 : 6,
                  10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ),
                    // 没有独立动作时，▾ 跟着主点击区一起响应
                    if (trailingIcon != null && onTrailingTap == null) ...<Widget>[
                      const SizedBox(width: 4),
                      Icon(trailingIcon, size: 18, color: fg),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (trailingIcon != null && onTrailingTap != null)
            Builder(
              builder: (BuildContext chevronContext) {
                return InkWell(
                  key: trailingKey,
                  onTap: () => onTrailingTap!(chevronContext),
                  child: SizedBox(
                    width: 32,
                    child: Icon(trailingIcon, size: 18, color: fg),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// 「第 1 周 11/1–11/7」里的日期段
String _rangeLabel(DateTime start) => _rangeLabelSpan(start, 7);

/// 一个周期的日期段，标题用「整期」时显示 28 天范围
String _cycleRangeLabel(DateTime start) => _rangeLabelSpan(start, 28);

String _rangeLabelSpan(DateTime start, int days) {
  final end = start.add(Duration(days: days));
  String md(DateTime d) => '${d.month}/${d.day}';
  return '${md(start)}–${md(end.subtract(const Duration(days: 1)))}';
}

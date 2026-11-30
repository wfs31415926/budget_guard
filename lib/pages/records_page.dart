import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

/// 明细：按「所属周期」分组，周期可折叠（默认展开）；
/// 组内可以按时间倒序，也可以按消费金额从大到小 —— 两种排序都只作用于组内。
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.store, this.categoryId});

  final BudgetStore store;
  final String? categoryId;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  /// false = 时间倒序，true = 金额从大到小
  bool _byAmount = false;

  /// 折叠起来的周期：存周期起点的毫秒时间戳
  final Set<int> _collapsed = <int>{};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final cs = Theme.of(context).colorScheme;
        final items = store.records
            .where((r) =>
                widget.categoryId == null ||
                r.categoryId == widget.categoryId)
            .toList();
        final title = widget.categoryId == null
            ? '明细'
            : (store.categoryOf(widget.categoryId!)?.name ?? '明细');

        // 记录按「所属周期」分组，周期之外的旧账仍然保留、可回看
        final groups = <DateTime, List<SpendRecord>>{};
        for (final r in items) {
          groups
              .putIfAbsent(store.cycleStartOf(r.time), () => <SpendRecord>[])
              .add(r);
        }
        final starts = groups.keys.toList()..sort((a, b) => b.compareTo(a));

        final children = <Widget>[];
        for (final s in starts) {
          final rs = groups[s]!;
          rs.sort(_byAmount
              ? (a, b) {
                  final byAmount = b.amount.compareTo(a.amount);
                  return byAmount != 0 ? byAmount : b.time.compareTo(a.time);
                }
              : (a, b) => b.time.compareTo(a.time));

          final net = rs.fold(0.0, (sum, r) => sum + r.signedAmount);
          final refunded =
              rs.where((r) => r.refund).fold(0.0, (a, r) => a + r.amount);
          final summary = refunded > 0
              ? '共 ${rs.length} 笔 · 支出 ¥${money(net + refunded)} · 退款 ¥${money(refunded)}'
              : '共 ${rs.length} 笔 · ¥${money(net)}';
          final collapsed = _collapsed.contains(s.millisecondsSinceEpoch);

          children.add(_CycleHeader(
            start: s,
            end: s.add(const Duration(days: BudgetStore.cycleDays)),
            summary: summary,
            current: s == store.cycleStart,
            collapsed: collapsed,
            onTap: () => setState(() {
              final key = s.millisecondsSinceEpoch;
              if (!_collapsed.remove(key)) _collapsed.add(key);
            }),
          ));
          if (collapsed) continue;

          String? lastDay;
          for (final r in rs) {
            // 金额排序下不按天分组（同额跨天分组会误导），日期并进条目的副标题
            if (!_byAmount) {
              final label = dayLabel(r.time);
              if (label != lastDay) {
                children.add(_DateHeader(label: label));
                lastDay = label;
              }
            }
            children.add(_RecordTile(
              store: store,
              record: r,
              showDate: _byAmount,
            ));
          }
        }

        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Column(
            children: <Widget>[
              if (items.isNotEmpty)
                _SortBar(
                  byAmount: _byAmount,
                  cs: cs,
                  onTime: () => setState(() => _byAmount = false),
                  onAmount: () => setState(() => _byAmount = true),
                ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          '还没有记录',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: children,
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 排序切换：时间倒序 / 金额从大到小（都在各自周期内生效）
class _SortBar extends StatelessWidget {
  const _SortBar({
    required this.byAmount,
    required this.cs,
    required this.onTime,
    required this.onAmount,
  });

  final bool byAmount;
  final ColorScheme cs;
  final VoidCallback onTime;
  final VoidCallback onAmount;

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: active ? null : onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? cs.primary.withValues(alpha: 0.12) : null,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? cs.primary.withValues(alpha: 0.35) : cs.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            height: 1.1,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(
        children: <Widget>[
          Text(
            '排序',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(width: 10),
          _chip('按时间', !byAmount, onTime),
          const SizedBox(width: 6),
          _chip('按金额', byAmount, onAmount),
          const Spacer(),
          Text(
            byAmount ? '每个周期内从大到小' : '最新的在最上面',
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

class _CycleHeader extends StatelessWidget {
  const _CycleHeader({
    required this.start,
    required this.end,
    required this.summary,
    required this.current,
    required this.collapsed,
    required this.onTap,
  });

  final DateTime start;
  final DateTime end;
  final String summary;
  final bool current;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final last = end.subtract(const Duration(days: 1));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Material(
        color: current
            ? cs.primaryContainer.withValues(alpha: 0.55)
            : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (current) ...<Widget>[
                            Text(
                              '本期',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            '${dayLabel(start)} – ${dayLabel(last)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        summary,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  collapsed ? Icons.expand_more : Icons.expand_less,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: cs.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.store,
    required this.record,
    this.showDate = false,
  });

  final BudgetStore store;
  final SpendRecord record;

  /// 金额排序时列表不再按天分组，副标题里补上日期
  final bool showDate;

  /// 点一下：退款 / 删除。避免和左滑删除抢手势。
  Future<void> _openActions(BuildContext context) async {
    final refundable = store.refundableOf(record);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final cs = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (refundable > 0.001)
                ListTile(
                  leading: const Icon(Icons.undo_outlined),
                  title: const Text('退款'),
                  subtitle: Text('最多可退 ¥${money(refundable)}'),
                  onTap: () => Navigator.of(sheetContext).pop('refund'),
                ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: cs.error),
                title: Text('删除记录', style: TextStyle(color: cs.error)),
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (!context.mounted || action == null) return;

    if (action == 'delete') {
      store.deleteRecord(record.id);
      return;
    }

    final input = await showDialog<_RefundInput>(
      context: context,
      builder: (_) => _RefundDialog(maxRefund: refundable),
    );
    if (input == null) return;
    store.addRefund(
      categoryId: record.categoryId,
      amount: input.amount,
      note: input.note,
      refundOf: record.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cat = store.categoryOf(record.categoryId);
    final refunded = record.refund ? 0.0 : store.refundedOf(record.id);
    final fullyRefunded =
        !record.refund && refunded + 0.001 >= record.amount;

    final subtitle = <String>[
      if (showDate) dayLabel(record.time),
      clockLabel(record.time),
    ];
    if (record.note.isNotEmpty) subtitle.add(record.note);
    if (refunded > 0) {
      subtitle.add('已退 ¥${money(refunded)}${fullyRefunded ? '（全额）' : ''}');
    }

    final name = cat?.name ?? record.categoryId;
    final amountText = record.refund
        ? '+¥${money(record.amount)}'
        : '-¥${money(record.amount)}';

    return Dismissible(
      key: ValueKey<String>(record.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: cs.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: cs.onErrorContainer),
      ),
      onDismissed: (_) => store.deleteRecord(record.id),
      child: ListTile(
        dense: true,
        onTap: () => _openActions(context),
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: record.refund
              ? cs.primaryContainer
              : (cat == null
                  ? cs.surfaceContainerHighest
                  : categoryColorOf(cat).withValues(alpha: 0.15)),
          child: Icon(
            record.refund
                ? Icons.undo_outlined
                : (cat?.icon ?? Icons.help_outline),
            size: 16,
            color: record.refund
                ? cs.onPrimaryContainer
                : (cat == null ? cs.onSurfaceVariant : categoryColorOf(cat)),
          ),
        ),
        title: Text(
          record.refund ? '$name · 退款' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          subtitle.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          amountText,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: record.refund ? cs.primary : cs.onSurface,
            decoration: fullyRefunded ? TextDecoration.lineThrough : null,
            decorationColor: cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _RefundInput {
  const _RefundInput(this.amount, this.note);

  final double amount;
  final String note;
}

class _RefundDialog extends StatefulWidget {
  const _RefundDialog({required this.maxRefund});

  final double maxRefund;

  @override
  State<_RefundDialog> createState() => _RefundDialogState();
}

class _RefundDialogState extends State<_RefundDialog> {
  late final TextEditingController _amount =
      TextEditingController(text: money(widget.maxRefund));
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _submit() {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      _toast('请输入大于 0 的退款金额');
      return;
    }
    if (value > widget.maxRefund + 0.001) {
      _toast('最多可退 ¥${money(widget.maxRefund)}');
      return;
    }
    Navigator.of(context).pop(_RefundInput(value, _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('退款'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              prefixText: '¥ ',
              labelText: '退款金额',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: '备注（可选）',
              hintText: '比如 尺码不合适退货',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('确认退款'),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../typography.dart';
import 'budget_dialogs.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});

  final BudgetStore store;

  Future<void> _pickStart(BuildContext context) async {
    final today = DateTime.now();
    // 只允许在本期内选：选更早的日期会被自动滚到「包含今天」的那一期，
    // 反而让用户觉得没生效，所以把范围收到最近 28 天。
    final picked = await showDatePicker(
      context: context,
      initialDate: store.cycleStart,
      firstDate: today.subtract(const Duration(days: BudgetStore.cycleDays - 1)),
      lastDate: today,
      helpText: '选择本期开始日期',
    );
    if (picked == null) return;
    if (!context.mounted) return;

    final next = DateTime(picked.year, picked.month, picked.day);
    final old = store.cycleStart;
    if (next == old) return;

    // 改周期起点会让「哪些记录算本期」整体平移，属于容易误触的操作：
    // 弹一次确认，并把「新周期是哪几天、本期记录会从几笔变成几笔」写清楚。
    final nextEnd = next.add(const Duration(days: BudgetStore.cycleDays));
    final before = store
        .recordsBetween(old, old.add(const Duration(days: BudgetStore.cycleDays)))
        .length;
    final after = store.recordsBetween(next, nextEnd).length;
    final ok = await _confirm(
      context,
      '改本期起点？',
      '新起点：${dayLabel(next)}\n'
          '周期：${dayLabel(next)} – ${dayLabel(nextEnd.subtract(const Duration(days: 1)))}\n'
          '本期记录：$before 笔 → ${after == before ? '$after 笔（不变）' : '$after 笔'}',
      confirmText: '仍要改起点',
      danger: true,
      delaySeconds: 2,
      warning: '本期的「已花 / 剩余 / 各分类已用」都会按新周期重新算；'
          '历史记录不会被删除，只是不再算进本期。',
    );
    if (ok) store.setCycleStart(next);
  }

  Future<void> _editCategory(BuildContext context, CategoryDef def) =>
      showEditCategoryDialog(context, store, def);

  /// 敏感操作的二次确认。
  ///
  /// - 普通确认（提前结束本期）：中性样式。
  /// - `danger`：红底、警示图标、红色按钮，避免用户顺手点过。
  /// - `delaySeconds`：确认按钮先禁用并倒计时，防止手滑连点。
  /// - `requireText`：必须手输指定文字才解锁，用于不可恢复的删除。
  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body, {
    String confirmText = '确定',
    bool danger = false,
    String? warning,
    int delaySeconds = 0,
    String? requireText,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: !danger,
      builder: (_) => _ConfirmDialog(
        title: title,
        body: body,
        confirmText: confirmText,
        danger: danger,
        warning: warning,
        delaySeconds: delaySeconds,
        requireText: requireText,
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: <Widget>[
              _Section(
                title: '本期',
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('周期开始日期'),
                    titleTextStyle:
                        AppType.item.copyWith(color: cs.onSurface),
                    subtitleTextStyle:
                        AppType.subtitle.copyWith(color: cs.onSurfaceVariant),
                    subtitle: Text(
                      '${dayLabel(store.cycleStart)} – ${dayLabel(store.cycleEnd)}'
                      ' · 第 ${store.dayIndex + 1} 天',
                    ),
                    trailing: TextButton(
                      onPressed: () => _pickStart(context),
                      child: const Text('更改'),
                    ),
                    onTap: () => _pickStart(context),
                  ),
                ],
              ),
              _Section(
                title: '额度',
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('设定总额度'),
                    titleTextStyle:
                        AppType.item.copyWith(color: cs.onSurface),
                    subtitleTextStyle:
                        AppType.subtitle.copyWith(color: cs.onSurfaceVariant),
                    subtitle: Text(
                      '交通 ¥${money(store.transportTotal)} · 零花 ¥${money(store.pocketTotal)}',
                    ),
                    trailing: _Chevron(color: cs.onSurfaceVariant),
                    onTap: () => showTotalsDialog(context, store),
                  ),
                  const Divider(height: 1),
                  for (final c in store.categories)
                    ListTile(
                      dense: true,
                      leading: Icon(c.icon, size: 20, color: categoryColorOf(c)),
                      title: Text(c.name),
                      titleTextStyle:
                          AppType.item.copyWith(color: cs.onSurface),
                      subtitleTextStyle:
                          AppType.subtitle.copyWith(color: cs.onSurfaceVariant),
                      subtitle: c.id == BudgetStore.bufferId
                          ? const Text('兜底：其它分类调额度时自动补差')
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '¥${money(store.limitOf(c.id))}',
                            style: AppType.number.copyWith(
                              color: cs.onSurface,
                            ),
                          ),
                          _Chevron(color: cs.onSurfaceVariant),
                        ],
                      ),
                      onTap: () => _editCategory(context, c),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: OutlinedButton.icon(
                      key: const ValueKey<String>('settings-add-category'),
                      onPressed: () => showAddCategoryDialog(context, store),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新建分类'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                    ),
                  ),
                ],
              ),
              _Section(
                title: '预警',
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '预算使用进度预警',
                            style: AppType.item.copyWith(color: cs.onSurface),
                          ),
                        ),
                        Text(
                          '${store.warnPercent}%',
                          style: AppType.number.copyWith(
                            fontSize: 17,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                    child: Slider(
                      value: store.warnPercent.toDouble(),
                      min: 40,
                      max: 100,
                      divisions: 12,
                      label: '${store.warnPercent}%',
                      onChanged: (v) => store.setWarnPercent(v.round()),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Text(
                      '分类或总额度用掉超过这个比例，进度条变成琥珀色；用满变红。',
                      style: AppType.caption.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              _Section(
                title: '危险操作',
                danger: true,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Text(
                      '下面两个操作会改变本期的计算方式，点下去还要再确认一次。',
                      style: AppType.caption.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await _confirm(
                          context,
                          '提前结束本期？',
                          '周期起点会变成今天（${dayLabel(DateTime.now())}），重新算 28 天。',
                          confirmText: '提前结束',
                          warning: '只是把本期提前收尾，记录一条都不会少；'
                              '已花和剩余会从 0 开始重新算。',
                        );
                        if (ok) store.endCycleEarly();
                      },
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('提前结束本期'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: FilledButton.icon(
                      onPressed: () async {
                        final count = store
                            .recordsBetween(store.cycleStart, store.cycleEnd)
                            .length;
                        final ok = await _confirm(
                          context,
                          '清空本期 $count 笔记录？',
                          '这 $count 笔流水会被删掉，额度不变。',
                          confirmText: '清空记录',
                          danger: true,
                          delaySeconds: 3,
                          requireText: '删除',
                          warning: '删除后无法恢复，本期的已花和剩余会回到 ¥0。'
                              '如果只是要重新开始，用「提前结束本期」更合适。',
                        );
                        if (ok) store.clearRecords();
                      },
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      label: const Text('清空本期记录'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  '预算管家 v$kAppVersion · 交通与零花分开记账 · 总预算 ¥${money(store.limitTotal)}',
                  style: AppType.caption.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Icon(Icons.chevron_right, size: 20, color: color),
    );
  }
}

/// 一组设置项：标题 + 圆角卡片，卡片里放可点击的行或按钮。
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.children,
    this.danger = false,
  });

  final String title;
  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(title, danger: danger),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: danger
                  ? cs.error.withValues(alpha: 0.35)
                  : cs.outlineVariant.withValues(alpha: 0.7),
            ),
            color: danger ? cs.error.withValues(alpha: 0.04) : null,
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// 危险操作的确认框：倒计时解锁 + 可选的手输文字解锁。
class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmText,
    required this.danger,
    this.warning,
    this.delaySeconds = 0,
    this.requireText,
  });

  final String title;
  final String body;
  final String confirmText;
  final bool danger;
  final String? warning;
  final int delaySeconds;
  final String? requireText;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  late int _left = widget.delaySeconds;
  Timer? _timer;
  final TextEditingController _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (_left > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
    }
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  bool get _textOk =>
      widget.requireText == null || _input.text.trim() == widget.requireText;

  bool get _enabled => _left <= 0 && _textOk;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final danger = widget.danger;
    final onDanger = cs.onErrorContainer;

    return AlertDialog(
      backgroundColor: danger ? cs.errorContainer : null,
      icon: danger
          ? Icon(Icons.warning_amber_rounded, color: cs.error, size: 30)
          : null,
      iconColor: cs.error,
      title: Text(
        widget.title,
        style: danger
            ? TextStyle(color: onDanger, fontWeight: FontWeight.w700)
            : null,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            widget.body,
            style: danger ? TextStyle(color: onDanger, height: 1.5) : null,
          ),
          if (widget.warning != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: danger
                    ? cs.error.withValues(alpha: 0.12)
                    : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.info_outline, size: 16, color: cs.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.warning!,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: danger ? cs.error : cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (widget.requireText != null) ...<Widget>[
            const SizedBox(height: 14),
            Text(
              '输入「${widget.requireText}」确认',
              style: TextStyle(
                fontSize: 12.5,
                color: danger ? onDanger : cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _input,
              autofocus: false,
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.requireText,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: danger
              ? TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant)
              : null,
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _enabled ? () => Navigator.of(context).pop(true) : null,
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError,
                )
              : null,
          child: Text(
            _left > 0 ? '${widget.confirmText}（$_left）' : widget.confirmText,
          ),
        ),
      ],
    );
  }
}

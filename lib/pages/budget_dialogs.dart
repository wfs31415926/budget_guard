import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

/// 添加分类：额度从应急里划出来，总额度保持不变。
Future<bool> showAddCategoryDialog(
  BuildContext context,
  BudgetStore store,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _AddCategoryDialog(store: store),
  );
  return ok ?? false;
}

/// 设置交通 / 零花两个总额度，并按比例重算各分类额度。
Future<bool> showTotalsDialog(BuildContext context, BudgetStore store) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _TotalsDialog(store: store),
  );
  return ok ?? false;
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog({required this.store});

  final BudgetStore store;

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _limit = TextEditingController();
  String _iconKey = kPickableIconKeys.first;
  bool _inWeek = false;
  LimitSource _source = LimitSource.buffer;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _limit.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = double.tryParse(_limit.text.trim());
    if (amount == null) {
      setState(() => _error = '额度要填数字');
      return;
    }
    final err = widget.store.addCategory(
      name: _name.text,
      iconKey: _iconKey,
      limit: amount,
      inWeek: _inWeek,
      source: _source,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final buffer = widget.store.limitOf(BudgetStore.bufferId);

    return AlertDialog(
      title: const Text('新建分类'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '比如 水果',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _limit,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '每周期额度',
                prefixText: '¥ ',
                suffixText: '元 / 28 天',
                helperText: _source == LimitSource.buffer
                    ? '从应急里划出，应急最多可划¥${money(buffer)}'
                    : '从其它零花分类按比例扣，应急吸收零头',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Text(
                  '额度从哪来',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text('从应急划'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: _source == LimitSource.buffer,
                  onSelected: (_) =>
                      setState(() => _source = LimitSource.buffer),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('按比例挤'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: _source == LimitSource.proportional,
                  onSelected: (_) =>
                      setState(() => _source = LimitSource.proportional),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _inWeek,
              onChanged: (v) => setState(() => _inWeek = v),
              title: const Text('计入本周零花'),
              subtitle: const Text('额度 ÷ 4 算进本周还能花'),
            ),
            const SizedBox(height: 2),
            Text('图标', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final key in kPickableIconKeys)
                  _IconChoice(
                    iconKey: key,
                    selected: _iconKey == key,
                    onTap: () => setState(() => _iconKey = key),
                  ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontSize: 12.5, color: cs.error),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('创建')),
      ],
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.iconKey,
    required this.selected,
    required this.onTap,
  });

  final String iconKey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? cs.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Icon(
          iconFor(iconKey),
          size: 20,
          color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TotalsDialog extends StatefulWidget {
  const _TotalsDialog({required this.store});

  final BudgetStore store;

  @override
  State<_TotalsDialog> createState() => _TotalsDialogState();
}

class _TotalsDialogState extends State<_TotalsDialog> {
  late final TextEditingController _transport =
      TextEditingController(text: money(widget.store.transportTotal));
  late final TextEditingController _pocket =
      TextEditingController(text: money(widget.store.pocketTotal));

  @override
  void dispose() {
    _transport.dispose();
    _pocket.dispose();
    super.dispose();
  }

  double? get _transportValue => double.tryParse(_transport.text.trim());
  double? get _pocketValue => double.tryParse(_pocket.text.trim());

  bool get _valid {
    final t = _transportValue;
    final p = _pocketValue;
    // 零花总额度必须 > 0：为 0 时所有零花分类都会被压成 0，
    // 首页/统计/入口图标都会退化成没有意义的空壳。
    return t != null && p != null && t >= 0 && p >= 1;
  }

  void _apply() {
    if (!_valid) return;
    widget.store.setTotals(transport: _transportValue!, pocket: _pocketValue!);
    Navigator.of(context).pop(true);
  }

  Widget _previewRow(CategoryDef category, double next) {
    final cs = Theme.of(context).colorScheme;
    final changed = next != category.limit;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Icon(category.icon, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(category.name, style: const TextStyle(fontSize: 13)),
          ),
          if (changed) ...<Widget>[
            Text(
              '¥${money(category.limit)}',
              style: TextStyle(
                fontSize: 11.5,
                color: cs.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            Text(
              ' →',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
          Text(
            '¥${money(next)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final plan = _valid
        ? widget.store.planTotals(
            transport: _transportValue!,
            pocket: _pocketValue!,
          )
        : const <String, double>{};
    final total = plan.values.fold<double>(0, (a, b) => a + b);

    return AlertDialog(
      title: const Text('设置总额度'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _transport,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: '交通总额度',
                        prefixText: '¥ ',
                        suffixText: '/ 28 天',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _pocket,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: '零花总额度',
                        prefixText: '¥ ',
                        suffixText: '/ 28 天',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                (_pocketValue ?? 0) < 1
                    ? '零花总额度至少 ¥1，否则各分类额度都会变成 0。'
                    : '零花按当前比例自动重算，四舍五入成整数，应急补差额。',
                style: TextStyle(
                  fontSize: 11.5,
                  color: (_pocketValue ?? 0) < 1
                      ? cs.error
                      : cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Text(
                    '合计',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const Spacer(),
                  if (!_valid)
                    Text(
                      '两个额度都要填数字',
                      style: TextStyle(fontSize: 12.5, color: cs.error),
                    )
                  else
                    Text(
                      '¥${money(total)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const Divider(height: 20),
              if (_valid)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: <Widget>[
                      for (final c in widget.store.categories)
                        _previewRow(c, plan[c.id] ?? 0),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _valid ? _apply : null,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 编辑分类：改名、改额度、改「计入本周零花」、删除。
Future<bool> showEditCategoryDialog(
  BuildContext context,
  BudgetStore store,
  CategoryDef category,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _EditCategoryDialog(store: store, category: category),
  );
  return ok ?? false;
}

class _EditCategoryDialog extends StatefulWidget {
  const _EditCategoryDialog({required this.store, required this.category});

  final BudgetStore store;
  final CategoryDef category;

  @override
  State<_EditCategoryDialog> createState() => _EditCategoryDialogState();
}

class _EditCategoryDialogState extends State<_EditCategoryDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.category.name);
  late final TextEditingController _limit =
      TextEditingController(text: money(widget.category.limit));
  late bool _inWeek = widget.category.inWeek;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _limit.dispose();
    super.dispose();
  }

  bool get _canDelete =>
      !widget.category.isTransport && !widget.category.isBuffer;

  void _save() {
    final amount = double.tryParse(_limit.text.trim());
    if (amount == null) {
      setState(() => _error = '额度要填数字');
      return;
    }
    final err = widget.store.updateCategory(
      id: widget.category.id,
      name: _name.text,
      limit: amount,
      inWeek: _inWeek,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final c = widget.category;
    final count = widget.store.recordCountOf(c.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除「${c.name}」？'),
        content: Text(
          '额度 ¥${money(c.limit)} 会加回应急'
          '${count > 0 ? '，它的 $count 笔记录会并入应急' : ''}。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.store.removeCategory(c.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = widget.category;
    return AlertDialog(
      title: const Text('编辑分类'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: '名称',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _limit,
              enabled: !c.isBuffer,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: c.isTransport ? '交通总额度' : '每周期额度',
                prefixText: '¥ ',
                suffixText: '元 / 28 天',
                helperText: c.isBuffer
                    ? '应急由其它分类自动补齐，不能直接改'
                    : (c.isTransport ? null : '差额从应急出/收，总额度不变'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (_canDelete && !c.isTransport) ...<Widget>[
              const SizedBox(height: 2),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _inWeek,
                onChanged: (v) => setState(() => _inWeek = v),
                title: const Text('计入本周零花'),
                subtitle: const Text('额度 ÷ 4 算进本周还能花'),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(fontSize: 12.5, color: cs.error)),
            ],
            if (_canDelete) ...<Widget>[
              const Divider(height: 20),
              TextButton.icon(
                onPressed: _delete,
                style: TextButton.styleFrom(
                  foregroundColor: cs.error,
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('删除这个分类'),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

class AddRecordPage extends StatefulWidget {
  const AddRecordPage({super.key, required this.store});

  final BudgetStore store;

  @override
  State<AddRecordPage> createState() => _AddRecordPageState();
}

class _AddRecordPageState extends State<AddRecordPage> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String _categoryId = 'breakfast';

  /// 空表示"现在"；有值表示补记到过去某个时间点
  DateTime? _time;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String _timeLabel(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    final diff = today.difference(day).inDays;
    final clock = clockLabel(t);
    if (diff <= 0) return '今天 $clock';
    if (diff == 1) return '昨天 $clock';
    if (diff == 2) return '前天 $clock';
    if (t.year == now.year) return '${t.month} 月 ${t.day} 日 $clock';
    return '${t.year} 年 ${t.month} 月 ${t.day} 日 $clock';
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = widget.store.cycleStart;
    final first = start.isAfter(today)
        ? today
        : DateTime(start.year, start.month, start.day);
    final current = _time ?? now;
    final initial = current.isBefore(first)
        ? first
        : (current.isAfter(today) ? today : current);

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
      helpText: '选择消费日期',
      confirmText: '下一步',
      cancelText: '取消',
    );
    if (!mounted || date == null) return;

    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_time ?? now),
      helpText: '选择消费时间',
      confirmText: '确定',
      cancelText: '取消',
    );
    if (!mounted || clock == null) return;

    final picked =
        DateTime(date.year, date.month, date.day, clock.hour, clock.minute);
    if (picked.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('不能选择未来的时间')),
      );
      return;
    }
    setState(() => _time = picked);
  }

  void _save() {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入大于 0 的金额')),
      );
      return;
    }
    widget.store.addExpense(
      categoryId: _categoryId,
      amount: value,
      note: _note.text.trim(),
      time: _time,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final def = widget.store.categoryOf(_categoryId);
    final left =
        def == null ? 0.0 : widget.store.limitOf(def.id) - widget.store.spentOf(def.id);

    return Scaffold(
      appBar: AppBar(title: const Text('记一笔')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          Text('分类', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final c in widget.store.categories)
                ChoiceChip(
                  avatar: Icon(c.icon, size: 16, color: categoryColorOf(c)),
                  label: Text(c.name),
                  selected: _categoryId == c.id,
                  onSelected: (_) => setState(() => _categoryId = c.id),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('金额', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              prefixText: '¥ ',
              hintText: '0',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            left < -0.004
                ? '「${def?.name ?? ''}」本期已超支 ¥${money(-left)}'
                : '「${def?.name ?? ''}」本期还剩 ¥${money(left)}',
            style: TextStyle(
              fontSize: 12.5,
              color: left < -0.004 ? const Color(0xFFC0554B) : cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          Text('消费时间（可选）', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Material(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickTime,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _time == null ? Icons.schedule : Icons.history,
                      size: 20,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _time == null ? '现在' : _timeLabel(_time!),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _time == null
                                ? '不选就按当前时间记录'
                                : '补记 · 这条会算在所选时间',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_time != null)
                      IconButton(
                        tooltip: '改回现在',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.restart_alt, size: 20),
                        onPressed: () => setState(() => _time = null),
                      ),
                    TextButton(
                      onPressed: _pickTime,
                      child: Text(_time == null ? '选择' : '修改'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text('备注（可选）', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLength: 30,
            decoration: const InputDecoration(
              hintText: '比如 包子豆浆',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

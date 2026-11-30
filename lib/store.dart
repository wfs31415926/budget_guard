import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

double _round(double v) => v.roundToDouble();

/// 新增分类时，它的额度从哪来
enum LimitSource {
  /// 默认：直接从应急里划
  buffer,

  /// 从其它零花分类按比例挤出来
  proportional,
}

/// 预算状态：4 周一个周期，交通独立，零花默认 500。
///
/// 分类是动态的：可以新增，额度可以整体按比例重算。
class BudgetStore extends ChangeNotifier {
  BudgetStore._(
    this._prefs,
    this._cycleStart,
    this._categories,
    this._records,
    this._warnPercent,
  );

  static const String _storageKey = 'budget_state_v1';
  static const int cycleDays = 28;

  static const String transportId = 'transport';
  static const String bufferId = 'buffer';

  final SharedPreferences _prefs;
  DateTime _cycleStart;
  final List<CategoryDef> _categories;
  final List<SpendRecord> _records;
  int _warnPercent = kDefaultWarnPercent;

  static Future<BudgetStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    var start = _dateOnly(DateTime.now());
    final categories = <CategoryDef>[...kDefaultCategories];
    final records = <SpendRecord>[];
    var warn = kDefaultWarnPercent;

    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final s = data['cycleStart'] as String?;
        if (s != null) start = DateTime.parse(s);

        final w = data['warnPercent'];
        if (w is num) warn = w.toInt().clamp(10, 100);

        final cl = data['categories'];
        if (cl is List && cl.isNotEmpty) {
          categories
            ..clear()
            ..addAll(cl
                .whereType<Map<String, dynamic>>()
                .map(CategoryDef.fromMap));
        } else {
          // 旧版本只存了 id -> 额度，按默认分类还原
          final lm = data['limits'];
          if (lm is Map) {
            for (var i = 0; i < categories.length; i++) {
              final v = lm[categories[i].id];
              if (v is num) {
                categories[i] = categories[i].copyWith(limit: v.toDouble());
              }
            }
          }
        }

        final rl = data['records'];
        if (rl is List) {
          for (final item in rl) {
            if (item is Map<String, dynamic>) {
              records.add(SpendRecord.fromMap(item));
            }
          }
        }
      } catch (_) {
        // 数据损坏时回退到默认值，不阻塞启动。
      }
    }

    _normalize(categories);
    return BudgetStore._(prefs, start, categories, records, warn);
  }

  /// 预警阈值（百分比）：额度用掉超过这个比例，进度条就切成预警色。
  int get warnPercent => _warnPercent;

  void setWarnPercent(int value) {
    final next = value.clamp(10, 100);
    if (next == _warnPercent) return;
    _warnPercent = next;
    _save();
    notifyListeners();
  }

  /// 保证交通、应急两个关键分类一定存在，且应急排在最后。
  static void _normalize(List<CategoryDef> list) {
    if (list.isEmpty) list.addAll(kDefaultCategories);
    if (!list.any((c) => c.isTransport)) {
      list.insert(0, kDefaultCategories.first);
    }
    if (!list.any((c) => c.isBuffer)) {
      list.add(kDefaultCategories.firstWhere((c) => c.isBuffer));
    }
    final buffer = list.firstWhere((c) => c.isBuffer);
    list
      ..removeWhere((c) => c.isBuffer)
      ..add(buffer);
    _assignColors(list);
  }

  /// 旧数据没有 colorIndex（-1）：按当前位置补一个，之后就不再随位置变。
  static void _assignColors(List<CategoryDef> list) {
    var next = 0;
    for (final c in list) {
      if (c.colorIndex >= next) next = c.colorIndex + 1;
    }
    for (var i = 0; i < list.length; i++) {
      if (list[i].colorIndex >= 0) continue;
      final fixed = list[i].copyWith(colorIndex: next++);
      list[i] = fixed;
    }
  }

  /// 新建分类时用的下一个配色下标
  int get nextColorIndex =>
      _categories.fold<int>(0, (m, c) => c.colorIndex >= m ? c.colorIndex + 1 : m);

  // ---------------------------------------------------------------- 周期信息

  /// 当前周期起点。所有历史记录都保留，周期到点自动向前滚一格，
  /// 所以这里永远是「包含今天」的那个 28 天周期的第一天。
  DateTime get cycleStart {
    final now = DateTime.now();
    var start = _cycleStart;
    while (!now.isBefore(start.add(const Duration(days: cycleDays)))) {
      start = start.add(const Duration(days: cycleDays));
    }
    return start;
  }

  DateTime get cycleEnd => cycleStart.add(const Duration(days: cycleDays));

  List<SpendRecord> get records => List<SpendRecord>.unmodifiable(_records);

  /// 记录是否落在当前周期内
  bool _inCycle(SpendRecord r) => !r.time.isBefore(cycleStart);

  /// 0 起算的当天序号，最大 27
  int get dayIndex =>
      DateTime.now().difference(cycleStart).inDays.clamp(0, cycleDays - 1);

  /// 含今天还剩多少天
  int get dayLeft => cycleDays - dayIndex;

  int get weekIndex =>
      (DateTime.now().difference(cycleStart).inDays ~/ 7).clamp(0, 3);

  DateTime get weekStart => cycleStart.add(Duration(days: weekIndex * 7));

  /// 包含 [time] 的那一期周期的第一天（往前也能算，用于回看往期）
  DateTime cycleStartOf(DateTime time) {
    var start = cycleStart;
    while (time.isBefore(start)) {
      start = start.subtract(const Duration(days: cycleDays));
    }
    while (!time.isBefore(start.add(const Duration(days: cycleDays)))) {
      start = start.add(const Duration(days: cycleDays));
    }
    return start;
  }

  /// 从本期往前数第 [offset] 期的第一天（0 = 本期，1 = 上一期）
  DateTime cycleStartAt(int offset) =>
      cycleStart.subtract(Duration(days: cycleDays * offset));

  /// 第 [cycleOffset] 期的第 [weekIndex] 周（0 起算）的第一天
  DateTime weekStartIn(int cycleOffset, int weekIndex) =>
      cycleStartAt(cycleOffset).add(Duration(days: weekIndex * 7));

  /// 有记录的最早一期到现在一共跨了几期（至少 1），用于周期选择列表
  int get cycleCount {
    if (_records.isEmpty) return 1;
    var earliest = _records.first.time;
    for (final r in _records) {
      if (r.time.isBefore(earliest)) earliest = r.time;
    }
    final diff = cycleStart.difference(cycleStartOf(earliest)).inDays;
    return diff ~/ cycleDays + 1;
  }

  // ------------------------------------------------------------------ 分类

  /// 当前分类（交通在前，应急在最后）
  List<CategoryDef> get categories => List<CategoryDef>.unmodifiable(_categories);

  CategoryDef? categoryOf(String id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  String categoryName(String id) => categoryOf(id)?.name ?? '其他';

  // ------------------------------------------------------------------ 额度

  double limitOf(String id) => categoryOf(id)?.limit ?? 0;

  /// 交通总额度（28 天）
  double get transportTotal => limitOf(transportId);

  /// 零花总额度（28 天，不含交通）
  double get pocketTotal => _categories
      .where((c) => !c.isTransport)
      .fold(0.0, (sum, c) => sum + c.limit);

  double get limitTotal =>
      _categories.fold(0.0, (sum, c) => sum + c.limit);

  /// 按比例把总额度拆到各分类：四舍五入成整数，应急兜底补齐差额。
  ///
  /// 交通按传入值直接给；其余分类沿用「当前额度 / 当前零花总额」的比例，
  /// 应急 = 零花总额 - 其余分类之和，保证除交通外各分类额度之和恰好等于零花总额。
  Map<String, double> planTotals({
    required double transport,
    required double pocket,
  }) {
    final t = transport < 0 ? 0.0 : _round(transport);
    final p = pocket < 0 ? 0.0 : _round(pocket);
    final oldPocket = _categories
        .where((c) => !c.isTransport)
        .fold(0.0, (sum, c) => sum + c.limit);

    final plan = <String, double>{transportId: t};
    var sum = 0.0;
    for (final c in _categories) {
      if (c.isTransport || c.isBuffer) continue;
      final base = oldPocket <= 0 ? 0.0 : c.limit / oldPocket;
      final v = _round(base * p).clamp(0.0, p);
      plan[c.id] = v;
      sum += v;
    }

    var buffer = p - sum;
    // 四舍五入可能让「其余分类」超一点点，从额度最大的分类里扣回来。
    while (buffer < 0) {
      String? maxId;
      var maxValue = 0.0;
      for (final entry in plan.entries) {
        if (entry.key == transportId) continue;
        if (entry.value > maxValue) {
          maxValue = entry.value;
          maxId = entry.key;
        }
      }
      if (maxId == null || maxValue <= 0) {
        buffer = 0;
        break;
      }
      plan[maxId] = maxValue - 1;
      buffer += 1;
    }
    plan[bufferId] = buffer;
    return plan;
  }

  /// 设置两个总额度，其余分类按比例自动重算。
  void setTotals({required double transport, required double pocket}) {
    // 兜底：零花总额度至少 1，避免所有分类被压成 0 之后无法恢复
    final safePocket = pocket < 1 ? 1.0 : pocket;
    final safeTransport = transport < 0 ? 0.0 : transport;
    final plan = planTotals(transport: safeTransport, pocket: safePocket);
    for (var i = 0; i < _categories.length; i++) {
      final next = plan[_categories[i].id];
      if (next != null && next != _categories[i].limit) {
        _categories[i] = _categories[i].copyWith(limit: next);
      }
    }
    _normalize(_categories);
    _save();
    notifyListeners();
  }

  /// 新增分类：总额度不变，新分类的额度从哪来由 [source] 决定。
  ///
  /// - [LimitSource.buffer]：默认，直接从应急里划，应急不够则报错。
  /// - [LimitSource.proportional]：把其余零花分类（含应急）按比例缩一点，
  ///   四舍五入后由应急吸收零头。
  ///
  /// 返回 null 表示成功，否则是给用户看的错误文案。
  String? addCategory({
    required String name,
    required String iconKey,
    required double limit,
    required bool inWeek,
    LimitSource source = LimitSource.buffer,
  }) {
    final n = name.trim();
    if (n.isEmpty) return '请填写分类名称';
    if (_categories.any((c) => c.name == n)) return '已经有叫「$n」的分类了';

    final amount = _round(limit);
    if (amount <= 0) return '额度要大于 0';

    final pocket = pocketTotal;
    if (source == LimitSource.buffer) {
      final buffer = _categories.firstWhere((c) => c.isBuffer);
      if (amount > buffer.limit) {
        return '应急额度只剩 ¥${money(buffer.limit)}，不够划给新分类';
      }
    } else if (amount > pocket) {
      return '零花总额只有 ¥${money(pocket)}，放不下 ¥${money(amount)} 的新分类';
    }

    if (source == LimitSource.proportional) {
      // 零花总额为 0 时没有可挤的额度，直接拒绝，避免出现 0/0
      if (pocket <= 0) return '零花总额度为 0，先把额度设大一点';
      final factor = (pocket - amount) / pocket;
      for (var i = 0; i < _categories.length; i++) {
        final c = _categories[i];
        if (c.isTransport || c.isBuffer) continue;
        _categories[i] = c.copyWith(limit: _round(c.limit * factor));
      }
    }

    final def = CategoryDef(
      id: 'c${DateTime.now().millisecondsSinceEpoch}',
      name: n,
      iconKey: iconKey,
      limit: amount,
      inWeek: inWeek,
      colorIndex: nextColorIndex,
    );
    final at = _categories.indexWhere((c) => c.isBuffer);
    _categories.insert(at < 0 ? _categories.length : at, def);

    if (source == LimitSource.buffer) {
      final buffer = _categories.firstWhere((c) => c.isBuffer);
      _categories[_categories.indexOf(buffer)] =
          buffer.copyWith(limit: buffer.limit - amount);
    } else {
      _rebalanceBuffer(pocket);
    }

    _save();
    notifyListeners();
    return null;
  }

  /// 让应急吸收零头：应急 = 目标零花总额 - 其余分类之和。
  void _rebalanceBuffer(double pocket) {
    final bIndex = _categories.indexWhere((c) => c.isBuffer);
    if (bIndex < 0) return;
    var rest = _categories
        .where((c) => !c.isTransport && !c.isBuffer)
        .fold(0.0, (sum, c) => sum + c.limit);
    var buffer = pocket - rest;
    // 四舍五入偶尔会让其余分类多出几块，从额度最大的分类里扣回来。
    while (buffer < 0) {
      var maxIndex = -1;
      var maxValue = 0.0;
      for (var i = 0; i < _categories.length; i++) {
        final c = _categories[i];
        if (c.isTransport || c.isBuffer) continue;
        if (c.limit > maxValue) {
          maxValue = c.limit;
          maxIndex = i;
        }
      }
      if (maxIndex < 0 || maxValue <= 0) {
        buffer = 0;
        break;
      }
      _categories[maxIndex] =
          _categories[maxIndex].copyWith(limit: maxValue - 1);
      rest -= 1;
      buffer = pocket - rest;
    }
    _categories[bIndex] = _categories[bIndex].copyWith(limit: buffer);
  }

  /// 编辑分类：改名 / 改额度 / 改「计入本周零花」，一次校验、一次落库。
  ///
  /// 非交通分类的额度差额由应急出/收，总额度保持不变。
  String? updateCategory({
    required String id,
    required String name,
    required double limit,
    required bool inWeek,
  }) {
    final n = name.trim();
    if (n.isEmpty) return '名称不能为空';
    if (_categories.any((c) => c.id != id && c.name == n)) {
      return '已经有叫「$n」的分类了';
    }
    final i = _categories.indexWhere((c) => c.id == id);
    if (i < 0) return '分类不存在';
    final c = _categories[i];
    if (c.isBuffer) return '应急由其它分类自动补齐，不能直接改';

    final v = limit < 0 ? 0.0 : _round(limit);
    final delta = v - c.limit;
    final bIndex = _categories.indexWhere((x) => x.isBuffer);
    if (!c.isTransport &&
        delta > 0 &&
        bIndex >= 0 &&
        delta > _categories[bIndex].limit) {
      return '应急只剩 ¥${money(_categories[bIndex].limit)}，不够加这么多';
    }

    _categories[i] = c.copyWith(name: n, limit: v, inWeek: inWeek);
    if (!c.isTransport && bIndex >= 0) {
      _categories[bIndex] =
          _categories[bIndex].copyWith(limit: _categories[bIndex].limit - delta);
    }
    _save();
    notifyListeners();
    return null;
  }

  /// 这个分类有多少笔记录（含退款挂靠的记录）
  int recordCountOf(String id) =>
      _records.where((r) => r.categoryId == id).length;

  /// 删除分类：额度加回应急，原有记录并入应急，保证账目仍然闭合。
  ///
  /// 交通和应急不能删。返回 null 表示成功。
  String? removeCategory(String id) {
    final i = _categories.indexWhere((c) => c.id == id);
    if (i < 0) return '分类不存在';
    final c = _categories[i];
    if (c.isTransport) return '交通是固定分类，不能删除';
    if (c.isBuffer) return '应急是兜底分类，不能删除';

    final bIndex = _categories.indexWhere((x) => x.isBuffer);
    _categories.removeAt(i);
    if (bIndex >= 0) {
      final b = _categories.indexWhere((x) => x.isBuffer);
      _categories[b] = _categories[b].copyWith(limit: _categories[b].limit + c.limit);
    }
    for (var k = 0; k < _records.length; k++) {
      if (_records[k].categoryId == id) {
        _records[k] = _records[k].copyWith(categoryId: bufferId);
      }
    }
    _save();
    notifyListeners();
    return null;
  }

  /// 单独改某个分类的额度（设置页用）。改完总额度会跟着变。
  void setLimit(String id, double value) {
    final i = _categories.indexWhere((c) => c.id == id);
    if (i < 0) return;
    final v = value < 0 ? 0.0 : _round(value);
    _categories[i] = _categories[i].copyWith(limit: v);
    _save();
    notifyListeners();
  }

  // --------------------------------------------------------------- 已花

  /// 本期消费净额，已扣掉退款（只算当前周期）
  double spentOf(String id) => _records
      .where((r) => r.categoryId == id && _inCycle(r))
      .fold(0.0, (a, r) => a + r.signedAmount);

  double get spentTotal =>
      _records.where(_inCycle).fold(0.0, (a, r) => a + r.signedAmount);

  /// 指定时间点之后的记录（含退款），用于统计窗口
  List<SpendRecord> recordsSince(DateTime since) =>
      _records.where((r) => !r.time.isBefore(since)).toList();

  /// 时间窗 [start, end) 内的记录（含退款），用于按周/按周期统计
  List<SpendRecord> recordsBetween(DateTime start, DateTime end) => _records
      .where((r) => !r.time.isBefore(start) && r.time.isBefore(end))
      .toList();

  /// 第 [offset] 期的记录（0 = 本期，1 = 上一期），给首页左右箭头翻页用
  List<SpendRecord> recordsIn(int offset) {
    final start = cycleStartAt(offset);
    return recordsBetween(start, start.add(const Duration(days: cycleDays)));
  }

  /// 第 [offset] 期的消费净额（已扣退款）
  double spentTotalIn(int offset) =>
      recordsIn(offset).fold(0.0, (a, r) => a + r.signedAmount);

  /// 第 [offset] 期某分类的消费净额
  double spentOfIn(String id, int offset) => recordsIn(offset)
      .where((r) => r.categoryId == id)
      .fold(0.0, (a, r) => a + r.signedAmount);

  /// 第 [offset] 期的零花净额（不含交通）
  double pocketSpentIn(int offset) =>
      spentTotalIn(offset) - spentOfIn(transportId, offset);

  /// 第 [offset] 期的退款总额
  double refundTotalIn(int offset) => recordsIn(offset)
      .where((r) => r.refund)
      .fold(0.0, (a, r) => a + r.amount);

  /// 周期内第 [index] 周（0 起算）的第一天
  DateTime weekStartOf(int index) =>
      cycleStart.add(Duration(days: index * 7));

  /// 本期退款总额
  double get refundTotal => _records
      .where((r) => r.refund && _inCycle(r))
      .fold(0.0, (a, r) => a + r.amount);

  /// 某条支出已经退回来的金额
  double refundedOf(String recordId) => _records
      .where((r) => r.refund && r.refundOf == recordId)
      .fold(0.0, (a, r) => a + r.amount);

  /// 某条支出还能退多少（退款记录本身返回 0）
  double refundableOf(SpendRecord record) {
    if (record.refund) return 0;
    final left = record.amount - refundedOf(record.id);
    return left < 0 ? 0 : left;
  }

  double get remaining => limitTotal - spentTotal;

  double get transportRemaining => limitOf(transportId) - spentOf(transportId);

  /// 参与本周零花的分类 id
  Set<String> get weeklyCategoryIds =>
      _categories.where((c) => c.inWeek).map((c) => c.id).toSet();

  /// 本周零花额度（不含交通）
  double get weekLimit => _categories
      .where((c) => c.inWeek && !c.isTransport)
      .fold(0.0, (sum, c) => sum + c.weekly);

  double get weekSpent {
    final start = weekStart;
    final ids = weeklyCategoryIds;
    return _records
        .where((r) => ids.contains(r.categoryId) && !r.time.isBefore(start))
        .fold(0.0, (a, r) => a + r.signedAmount);
  }

  double get weekRemaining => weekLimit - weekSpent;

  /// 今天起每天还能花多少
  double get dailyLeft => dayLeft <= 0 ? 0 : remaining / dayLeft;

  /// 本期已经过去的整天数（第 1 天 = 1），用于算「日均已花」
  int get elapsedDays => (dayIndex + 1).clamp(1, cycleDays);

  /// 平均每天已经花了多少
  double get dailySpent => spentTotal / elapsedDays;

  /// 交通已花（本期，含退款冲抵）
  double get transportSpent => spentOf(transportId);

  /// 零花已花 = 本期总已花 - 交通
  double get pocketSpent => spentTotal - transportSpent;

  /// 零花剩余
  double get pocketRemaining => pocketTotal - pocketSpent;

  /// 零花钱每天还能花多少
  double get dailyPocketLeft => dayLeft <= 0 ? 0 : pocketRemaining / dayLeft;

  /// 交通每天还能花多少
  /// 「日均额度」：把额度平摊到 28 天，和「日均已花」同一量纲，
  /// 两个数相减就能看出今天是不是花快了
  /// 剩下这些天「平均每天还能花多少」，是真正可以照着花的数
  double get dailyAllowance {
    final leftDays = (cycleDays - dayIndex).clamp(1, cycleDays);
    return remaining <= 0 ? 0 : remaining / leftDays;
  }

  double get dailyPocketBudget =>
      cycleDays <= 0 ? 0 : pocketTotal / cycleDays;
  double get dailyTransportBudget =>
      cycleDays <= 0 ? 0 : transportTotal / cycleDays;

  double get dailyTransportLeft => dayLeft <= 0 ? 0 : transportRemaining / dayLeft;

  /// 零花日均已花
  double get dailyPocketSpent => pocketSpent / elapsedDays;

  /// 交通日均已花
  double get dailyTransportSpent => transportSpent / elapsedDays;

  // ------------------------------------------------------------------ 操作

  /// 记一笔支出。[time] 为空表示现在；补记时传入过去的时间，
  /// 未来时间会被压回现在，避免污染统计窗口。
  void addExpense({
    required String categoryId,
    required double amount,
    String note = '',
    DateTime? time,
  }) {
    final now = DateTime.now();
    final at = (time == null || time.isAfter(now)) ? now : time;
    _records.add(SpendRecord(
      id: '${now.microsecondsSinceEpoch}_${_records.length}',
      categoryId: categoryId,
      amount: amount,
      time: at,
      note: note,
    ));
    _save();
    notifyListeners();
  }

  /// 记一笔退款：冲减对应分类的已花，并与原支出关联。
  void addRefund({
    required String categoryId,
    required double amount,
    String note = '',
    String refundOf = '',
  }) {
    final now = DateTime.now();
    _records.add(SpendRecord(
      id: '${now.microsecondsSinceEpoch}_r${_records.length}',
      categoryId: categoryId,
      amount: amount,
      time: now,
      note: note,
      refund: true,
      refundOf: refundOf,
    ));
    _save();
    notifyListeners();
  }

  /// 删除记录；删支出时连带删掉挂在它下面的退款，避免留下无主的退款。
  void deleteRecord(String id) {
    _records.removeWhere((r) => r.id == id || r.refundOf == id);
    _save();
    notifyListeners();
  }

  void setCycleStart(DateTime date) {
    _cycleStart = _dateOnly(date);
    _save();
    notifyListeners();
  }

  void clearRecords() {
    _records.clear();
    _save();
    notifyListeners();
  }

  /// 提前结束本期：把周期起点改成今天，**记录全部保留**。
  ///
  /// 正常情况不需要点它——周期到 28 天会自动向前滚；
  /// 这个按钮只用于「这一期我不想再等了，现在就开始新的一期」。
  void endCycleEarly() {
    _cycleStart = _dateOnly(DateTime.now());
    _save();
    notifyListeners();
  }

  void _save() {
    final data = <String, dynamic>{
      // 存有效起点：周期滚动时把锚点一起推进，避免持久化值越跑越旧
      'cycleStart': cycleStart.toIso8601String(),
      'warnPercent': _warnPercent,
      'categories': _categories.map((c) => c.toMap()).toList(),
      // 旧字段保留，方便回退版本时仍能读到额度
      'limits': <String, double>{
        for (final c in _categories) c.id: c.limit,
      },
      'records': _records.map((r) => r.toMap()).toList(),
    };
    _prefs.setString(_storageKey, jsonEncode(data));
  }
}

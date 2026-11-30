import 'package:flutter/material.dart';

/// 版本号：跟 pubspec.yaml 的 version 保持一致，改版本时两处一起改。
const String kAppVersion = '1.4.0';

/// 预警色：饱和度压低的琥珀色，压在浅色卡片背景上不扎眼。
const Color kWarnColor = Color(0xFFD98E3C);

/// 预警阈值默认值（百分比）
const int kDefaultWarnPercent = 70;

/// 图标目录：分类只能从这里选图标。
///
/// 只允许常量 IconData —— 运行时用 `IconData(codePoint)` 构造会让
/// `flutter build apk` 的图标裁剪失败。
const Map<String, IconData> kIconCatalog = <String, IconData>{
  'label': Icons.label_outline,
  'restaurant': Icons.restaurant_outlined,
  'cafe': Icons.local_cafe_outlined,
  'shop': Icons.shopping_bag_outlined,
  'home': Icons.home_outlined,
  'health': Icons.local_hospital_outlined,
  'study': Icons.menu_book_outlined,
  'fun': Icons.celebration_outlined,
  'game': Icons.sports_esports_outlined,
  'pet': Icons.pets_outlined,
  'gift': Icons.card_giftcard_outlined,
  // 内置分类用到的图标
  'transport': Icons.subway_outlined,
  'breakfast': Icons.free_breakfast_outlined,
  'soap': Icons.soap_outlined,
  'sim': Icons.sim_card_outlined,
  'wifi': Icons.wifi_outlined,
  'savings': Icons.savings_outlined,
};

/// 新建分类时可供挑选的图标（内置专用的不放进来）
const List<String> kPickableIconKeys = <String>[
  'label',
  'restaurant',
  'cafe',
  'shop',
  'home',
  'health',
  'study',
  'fun',
  'game',
  'pet',
  'gift',
];

IconData iconFor(String key) => kIconCatalog[key] ?? Icons.label_outline;

/// 一个分类在一个 4 周周期内的额度定义。
@immutable
class CategoryDef {
  const CategoryDef({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.limit,
    this.inWeek = false,
    this.colorIndex = -1,
  });

  final String id;
  final String name;
  final String iconKey;

  /// 每 4 周（28 天）的额度，始终是整数
  final double limit;

  /// 是否参与「本周零花」：每周可花 = 额度 / 4
  final bool inWeek;

  /// 统计配色在调色板里的下标：建分类时固定下来，之后不再随位置变化。
  /// -1 表示旧数据没有这个字段，加载时会按当前位置补齐。
  final int colorIndex;

  IconData get icon => iconFor(iconKey);

  bool get isTransport => id == 'transport';

  /// 应急分类负责兜底，保证其余分类额度之和正好等于零花总额度
  bool get isBuffer => id == 'buffer';

  /// 每周额度：周期额度的四分之一，四舍五入到整数
  double get weekly => inWeek ? (limit / 4).roundToDouble() : 0;

  CategoryDef copyWith({
    String? name,
    String? iconKey,
    double? limit,
    bool? inWeek,
    int? colorIndex,
  }) {
    return CategoryDef(
      id: id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      limit: limit ?? this.limit,
      inWeek: inWeek ?? this.inWeek,
      colorIndex: colorIndex ?? this.colorIndex,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'name': name,
        'icon': iconKey,
        'limit': limit,
        'week': inWeek,
        'color': colorIndex,
      };

  factory CategoryDef.fromMap(Map<String, dynamic> m) => CategoryDef(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? '未命名',
        iconKey: (m['icon'] as String?) ?? 'label',
        limit: ((m['limit'] as num?) ?? 0).toDouble(),
        inWeek: (m['week'] as bool?) ?? false,
        colorIndex: (m['color'] as num?)?.toInt() ?? -1,
      );
}

/// 首次启动的默认分类：交通 260（独立）+ 零花 500 = 760 / 周期
const List<CategoryDef> kDefaultCategories = <CategoryDef>[
  CategoryDef(
    id: 'transport',
    colorIndex: 0,
    name: '交通',
    iconKey: 'transport',
    limit: 260,
  ),
  CategoryDef(
    id: 'breakfast',
    colorIndex: 1,
    name: '早餐',
    iconKey: 'breakfast',
    limit: 120,
    inWeek: true,
  ),
  CategoryDef(
    id: 'weekend',
    colorIndex: 2,
    name: '周末外食',
    iconKey: 'restaurant',
    limit: 120,
  ),
  CategoryDef(
    id: 'daily',
    colorIndex: 3,
    name: '日用',
    iconKey: 'soap',
    limit: 40,
    inWeek: true,
  ),
  CategoryDef(
    id: 'snack',
    colorIndex: 4,
    name: '零食',
    iconKey: 'cafe',
    limit: 40,
    inWeek: true,
  ),
  CategoryDef(
    id: 'phone',
    colorIndex: 5,
    name: '话费',
    iconKey: 'sim',
    limit: 29,
  ),
  CategoryDef(
    id: 'data',
    colorIndex: 6,
    name: '流量',
    iconKey: 'wifi',
    limit: 10,
  ),
  CategoryDef(
    id: 'game',
    colorIndex: 7,
    name: '游戏',
    iconKey: 'game',
    limit: 49,
    inWeek: true,
  ),
  CategoryDef(
    id: 'buffer',
    colorIndex: 8,
    name: '应急',
    iconKey: 'savings',
    limit: 92,
    inWeek: true,
  ),
];

/// 一条消费记录，或一条冲减支出的退款记录。
@immutable
class SpendRecord {
  const SpendRecord({
    required this.id,
    required this.categoryId,
    required this.amount,
    required this.time,
    this.note = '',
    this.refund = false,
    this.refundOf = '',
  });

  final String id;
  final String categoryId;

  /// 金额永远为正数，方向由 [refund] 决定
  final double amount;
  final DateTime time;
  final String note;

  /// true 表示这是一笔退款（冲减支出）
  final bool refund;

  /// 退款对应的原支出记录 id；空表示是独立退款
  final String refundOf;

  /// 对额度的影响：退款为负
  double get signedAmount => refund ? -amount : amount;

  SpendRecord copyWith({String? categoryId}) => SpendRecord(
        id: id,
        categoryId: categoryId ?? this.categoryId,
        amount: amount,
        time: time,
        note: note,
        refund: refund,
        refundOf: refundOf,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'cat': categoryId,
        'amount': amount,
        'time': time.millisecondsSinceEpoch,
        'note': note,
        if (refund) 'refund': true,
        if (refundOf.isNotEmpty) 'refundOf': refundOf,
      };

  factory SpendRecord.fromMap(Map<String, dynamic> m) => SpendRecord(
        id: m['id'] as String,
        categoryId: m['cat'] as String,
        amount: (m['amount'] as num).toDouble(),
        time: DateTime.fromMillisecondsSinceEpoch((m['time'] as num).toInt()),
        note: (m['note'] as String?) ?? '',
        refund: (m['refund'] as bool?) ?? false,
        refundOf: (m['refundOf'] as String?) ?? '',
      );
}

/// 金额显示：整数不带小数，其余保留两位。
String money(double value) {
  final s = value.toStringAsFixed(2);
  if (s.endsWith('.00')) return s.substring(0, s.length - 3);
  return s;
}

String dayLabel(DateTime d) => '${d.month} 月 ${d.day} 日';

String clockLabel(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// 分类配色：顺序稳定，同一分类在所有界面里颜色一致。
const List<Color> kCategoryPalette = <Color>[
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

/// 分类自己的颜色：跟着 colorIndex 走，新建/删除分类都不会让老分类换色。
Color categoryColorOf(CategoryDef def) {
  final i = def.colorIndex < 0 ? 0 : def.colorIndex;
  return kCategoryPalette[i % kCategoryPalette.length];
}

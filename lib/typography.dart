import 'package:flutter/material.dart';

/// 全局字号与字重。
///
/// 原则：**层级越高，字号越大、颜色越重**。
/// 之前分区标题（13）比条目标题（16）还小，看起来像是「那行不重要」，
/// 现在把分区标题抬到 15 号加粗、条目正文压到 15 号常规，靠字重区分。
class AppType {
  const AppType._();

  /// 分区标题：设置页的「本期 / 额度 / 预警 / 危险操作」
  static const TextStyle section = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    height: 1.3,
  );

  /// 条目主文本（分类名、设置项名）
  static const TextStyle item = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );

  /// 条目副文本（说明、日期区间）
  static const TextStyle subtitle = TextStyle(
    fontSize: 12.5,
    height: 1.35,
  );

  /// 金额、进度数字：等宽数字，纵向能对齐
  static const TextStyle number = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 辅助说明（页脚、提示）
  static const TextStyle caption = TextStyle(fontSize: 12, height: 1.4);
}

/// 分区标题行：大号加粗标题 + 可选右侧说明。
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.danger = false,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 8),
  });

  final String title;
  final Widget? trailing;
  final bool danger;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: AppType.section.copyWith(
              color: danger ? cs.error : cs.onSurface,
            ),
          ),
          if (trailing != null) ...<Widget>[
            const Spacer(),
            trailing!,
          ],
        ],
      ),
    );
  }
}

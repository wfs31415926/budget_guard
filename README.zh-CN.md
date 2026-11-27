# 预算管家 · budget_guard

一个按 **28 天周期**记账的个人预算 App，用 Flutter 写的 Android 应用。

[English](README.md) · [更新记录](CHANGELOG.md)

## 它在解决什么问题

钱是按月发的，花是按周花的。这个 App 把「每月 500 零花 + 每周 65 交通」摊成
**28 天一个周期**，每个分类先定死额度，于是每天都能回答两个问题：
「今天还能花多少」「我是不是花快了」。

交通和零花是**两笔独立账**，永远不混：

| 账本 | 每周期 | 每周 | 说明 |
| --- | --- | --- | --- |
| 交通 | ¥260 | ¥65 | 独立账本，不占零花 |
| 零花 | ¥500 | ¥85 | 早餐 / 日用 / 零食 / 游戏 / 应急 |
| **合计** | **¥760** | | |

零花拆成 9 个分类：早餐 120、周末外食 120、日用 40、零食 40、话费 29、流量 10、
游戏 49、应急 92。分类可以自己增删改：新分类的额度**从应急里划**（默认）或
**从所有零花分类按比例挤**，一律四舍五入成整数，最后由应急兜底，
保证「除交通外各分类之和 = 零花总额度」永远成立。

## 功能

- **首页**：本期剩余 + 进度条（超过预警阈值变琥珀、用满变红）；本周零花与交通余额；
  「日均预算 / 日均已花」两列表（零花、交通分列，并标注分母是 28 天还是已过天数）；
  9 个分类的额度与进度。
- **记一笔**：选分类、填金额、写备注；可选**补记时间**（只能选过去，不选就是现在）。
- **退款**：在明细里对任意一笔支出退款，支持多次部分退款；所有统计都按净额计算，
  全额退掉的那笔会显示删除线。
- **明细**：按周期分组（本期高亮）、组内按天分组；每笔都能退款或删除，
  删支出会连带删掉挂在它下面的退款。
- **统计**：环形图，可按「第 1–4 周 / 整期 28 天 / 上一期 / 往前 N 期」切换；
  点扇区或图例只看一个分类，并展开该分类在这段时间内的明细。
- **设置**：周期开始日期（二次确认，会说明影响范围）；设定总额度（按比例重算、
  四舍五入、应急补差）；新建 / 改名 / 删除分类；预警阈值滑杆；
  单独的「危险操作」区，清空记录要手输「删除」并等 3 秒才能点。

## 构建与安装

```bash
flutter pub get
flutter analyze
flutter test                       # 32 个 widget 测试
powershell -File tool/build_release.ps1
adb install -r dist/budget_guard-<版本>-arm64.apk
```

`tool/build_release.ps1` 会从 `lib/models.dart` 读版本号，只打 arm64 的 release 包
（16.5 MB，三 ABI 通用包要 49 MB），并归档到 `dist/` 下。
32 位设备请自行用 `--target-platform android-arm` 打包。

## 目录结构

```
lib/
  main.dart
  models.dart          # CategoryDef、SpendRecord、调色板、版本号
  store.dart           # 周期、分类、记录与所有汇总口径
  typography.dart      # AppType 字号阶梯
  widgets/section_header.dart
  pages/
    home_page.dart
    add_record_page.dart
    records_page.dart
    stats_page.dart
    settings_page.dart
    budget_dialogs.dart
test/widget_test.dart  # 32 个用例，覆盖口径、边界与交互
tool/build_release.ps1 # arm64 打包 + 归档
tool/make_icon.py      # 生成自适应启动图标
```

## 已知限制

- 数据只存在本机 `shared_preferences` 里，没有导出/备份，卸载即丢。
- 只有浅色主题。
- 金额用 `double` 表示，显示两位小数。

## 授权

暂时没有 LICENSE 文件，未授权即保留所有权利。

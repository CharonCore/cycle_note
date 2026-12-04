# 项目协作约定（yueji / cycle_note）

## 项目是什么

「月记」——经期与减脂双轨健康记录 App。Flutter，78 个 dart 源文件约 23.8k 行，42 个测试文件约 7.2k 行。

## 工具链与验收命令

- Flutter SDK：`D:\flutter`
- 静态检查：`flutter analyze`
- 全量测试：`flutter test`；单文件：`flutter test test/period/period_prediction_test.dart`
- **注意**：本项目里 `flutter` 只有 `flutter.bat`，必须在 CMD 或 PowerShell 中运行，Git Bash 里调不起来

## 任务来源

`docs/tech-debt.md` 是技术债台账，每条格式为「现象 / 影响 / 建议 / 记录时间」。

- 新发现的问题**记入该文件，不要当场顺手修**
- 修完的条目划线保留，不删除（用于回溯当初为什么这么设计）

## 委派 dsh 的额外要求

- 默认排除这些目录，仓库有 2 GB，全量扫描很慢：
  `build/` `dist/` `.dart_tool/` `_mumu_out/` `_shots_new/` `assets/`
- 验收默认跑两条：`flutter analyze` + 对应目录的 `flutter test`
- 改到 drift 数据库 schema 时，必须重新生成 `lib/data/local/database/app_database.g.dart`，否则测试直接失败
- 改动涉及 SQLCipher 时，先读 `pubspec.yaml` 里那段「加密链路」注释，**不要动 `hooks.user_defines`**，否则库会静默变成明文
- 不要在 `test/tools/gen_icons_test.dart` 上做文章，它是生成器不是断言测试，会刷脏 `android/app/src/main/res/`

## 当前可派的候选任务（风险从低到高）

| 编号 | 任务 | 涉及范围 | 验收 |
|---|---|---|---|
| D4 | 周期数 < 2 时隐藏预测的具体日期 | `features/period` 预测逻辑 + 文案 | `flutter test test/period/` |
| U4 | 今日页经量未记录时补一行提示 | `features/today` 单个 widget | widget test + 截图 |
| E4 | 图标生成器改为写临时目录再比对哈希 | `test/tools/` | `flutter test test/tools/` |
| D2 | 餐单支持忌口 / 过敏过滤 | `FoodItem` 模型 + 引擎 + seed 数据 | 需新增测试，影响面最大 |

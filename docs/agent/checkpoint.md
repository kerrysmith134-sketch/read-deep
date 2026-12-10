# Checkpoint

## 2026-12-10 18:1x — baseline

- 仓库初始化（main），基线含 docs v0.5.3、原型截图、v0.5.3 iOS 原型（`prototype/ios-v053`，仅供参考，不参与构建）。
- 新 App 壳：`ios/ReadDeep/App`（最小可编译）。
- `ReadDeepCore` 包：`Contracts.swift`（冻结）、`Engine.swift`（stub）、`Persistence/Stores.swift`（stub）、
  `Generated/CoachMoves.generated.swift`（110 招，脚本生成）。
- 验证通过：`swift test`（占位 2 条）、`xcodebuild build`、模拟器安装启动截图。

## 进行中

三个子 agent 并行：
- backend：`feat/backend` → 实现 Engine/Persistence/AI
- frontend：`feat/frontend` → ReadDeep 界面
- test：`feat/tests` → Swift Testing 套件

## 下一步（lead）

1. 收三个分支 → 逐个 review diff → 按 theme 合并。
2. 合并后 `swift test` + `xcodebuild build` + 启动截图。
3. test agent 复跑并出报告；不绿则路由修复。
4. 全绿后 push main。

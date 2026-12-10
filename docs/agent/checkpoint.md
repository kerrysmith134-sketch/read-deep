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

## 2026-12-10 18:35 — 三线合并完成（本地 main）

- 合并 `backend`（Core P0 + P1 Core Data）、`tests`（224 合同测试 + 141 后端自有测试）、
  `frontend`（SwiftUI 全链路 Demo）。
- 证据：`swift test` 224 + 141 全绿；`scripts/verify.sh build` BUILD SUCCEEDED；
  模拟器安装启动，`build/screens/{onboarding,shelf,session,card,settings}.png` 人工目检通过。
- 验收门：G1/G2/G3/G4/G6 通过；G5 仅允许的 `SSEParser.event` 函数体差异。
- 合并时修了 3 处测试自身缺陷（internalize 终点、internalize→transfer、卡片 fixture 每次重建 UUID），
  test agent 正在独立复核这些修正是否削弱断言。
- 已知缺口（下一里程碑）：`AppContainer` 仍注入 Demo 仓库（Core 已在测试中验证，但未在运行时接线）；
  `OpenAICompatibleClient` 未实现（无真实 BYOK 网络）；CloudKit/语音/周复盘未动。

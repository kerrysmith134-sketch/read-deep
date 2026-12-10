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

## 2026-12-10 19:45 — v0.2 合并（BYOK 网络层 + App 真接线）

- 合并 `backend`（`URLSessionTransport` / `OpenAICompatibleClient` / `KeychainAPIKeyStore`）
  与 `tests`（52 条网络层测试，含跨块 UTF-8、取消转发、状态码/URLError 映射）。
- 合并 `frontend`：会话主链路改为真 `CoachService`（`ContextBuilder` → `CoachMoveLibrary` →
  `CoachService` → `StageMachine`），`DemoCoachClient` 只替换 LLM；搜索走 `SearchRanker`；
  Key 走 `KeychainAPIKeyStore`（失败回退内存）。`DemoCoachService`/`DemoCoachLLM` 已删除。
- 测试：**276 + 161 = 437 全绿**；`scripts/verify.sh build` BUILD SUCCEEDED；session/settings 截图目检通过。
- 剩余缺口：
  1. Shelf/Session/Card 仓库仍是 App 内 Demo 实现，`ReadDeepStore` 未接运行时；
  2. Keychain 写路径在本机测试进程被沙箱拒绝（EPERM/-34018），仅读语义被测；模拟器内未自动化验证；
  3. catalog 的中文 subgenre 与题库英文 subgenre 标签不一致，当前按 nil 跳过（候选变少）；
  4. CloudKit 同步、语音、周复盘仍未做。

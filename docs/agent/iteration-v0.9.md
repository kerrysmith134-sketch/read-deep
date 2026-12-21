# v0.9 迭代台账 — 控制权 + L1 修复 + 对比反馈 + 防回声

> 2026-12-21。把 v0.7/v0.8 的 ReaderCase / 偏好提议闭环里仍缺的四块补齐：
> 「用户可看、可删、可关」、L1 即时修复、会话结束对比式反馈、防回声探索。

## 1. ReaderCase 可看 · 可删 · 可关

- 设置 →「本读者案例」（`settings.readerCases`）→ `ReaderCaseListView`：
  每条显示 signal / 你说的话 / 日期 · stage · moveID，44pt 删除按钮（`readerCases.delete`）。
- 顶部开关「用过去的反馈帮助陪读」(`readerCases.toggle`)；AppSettings
  `readdeep.readerCases.enabled`（默认开）。关掉后 `buildContext` 不再检索注入，
  偏好提议也暂时不刷新。
- `-screen readerCases` 截图路由 + 设置页 NavigationStack 路径绑定（`settingsPath`）。
- 证据：`docs/screens/v0.9/reader-cases.png`（6 条种子案例）；清空/重装行为沿用既有断言。

## 2. L1 即时修复（feedback-learning-loop §4.2）

- `RepairRequest` / `RepairPolicy`：只有 `missed` / `lecture` 触发；上一招为空不触发。
- 反馈后下一轮 `sendTurn`：
  - Prompt `[Context]` 增加「上一轮反馈：没接住（你刚用了 X）。先简短承认「刚才那句没接住，换一个。」，然后换一个不同的招式；不要重复 X。」
  - 候选招式过滤掉上一招；若过滤后为空则回退原列表（不把候选清空）。
  - `pendingRepair` 只生效一次；新会话/新反馈覆盖。
- `CoachContext.repair`（白名单 6→7→8 字段，测试同步）。
- 证据：`RepairTests` 9 条（含 prompt 文案、候选过滤、回退、无 repair 无块）。

## 3. 会话结束对比式反馈（feedback-learning-loop §3.2，MVP M0）

- `SessionComparison.candidates`：只取 assistant、非空、最后 5 句；至少 2 句才弹。
- `endSession` 结束时把上下文存进 `pendingComparison`（在清空 sessionTurns 之前），
  RootView 先展示 `SessionComparisonView` → 「记下」→ 才到卡片草稿；「这次不用」直接到草稿。
- 两个可选问题：「真的帮到你了」/「最像废话的一句」；`记下` 需至少选一句。
- 提交写入 2 条 `FeedbackRecord`（best → helped，worst → missed；
  `reasonTags: ["session_comparison"]`，note 标明来源），sessionID/turnID 正确；
  不上传，不改对话/卡片。
- 证据：`docs/screens/v0.9/session-comparison.png`；`-comparisonProbe` 实测
  feedback 0→2（missed/helped，session_comparison）。
- 验证测试 `SessionComparisonTests` 3 条。

## 4. 防回声探索（feedback-learning-loop §5）

- `ReaderCaseInjectionPolicy`: 每 5 个用户轮（userTurnCount % 5 == 0，且 >0）
  本轮 `readerCases` 置空，不让旧案例越用越窄。
- `ReaderCaseExplorationTests` 2 条；`buildContext` 接入（关掉开关同样置空）。

## 测试

- **518 + 227 = 745 全绿**（v0.8 为 504 + 227 = 731，+14：Repair 9 + Comparison 3 + Exploration 2）。
- 新增文件：`Learning/RepairPolicy.swift`、`Learning/SessionComparison.swift`、
  `Features/Session/SessionComparisonView.swift`、`Features/Settings/ReaderCaseListView.swift`、
  三个测试文件。
- 构建：BUILD SUCCEEDED；截图靠 `-screen comparison` / `-screen readerCases`
  （后者配合 `-seedPreference` 造数据）。
- 沙箱限制未变：App 单测/UI 测试执行仍 PTY 失败，模拟器无 GUI app；用 QA 钩子 + SQLite 核对。

## 仍未做（有意）

- 会话级对比反馈还没有和 ReaderCase 的反向回填打通（只记 FeedbackRecord）。
- 提议「同意/拒绝」的操作审计单独落库（当前认可=CoachNote，拒绝=AppSettings）。
- 真实供应商 Key / CloudKit 双机 / 真机语音。

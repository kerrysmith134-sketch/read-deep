# Changelog

All notable changes to ReadDeep. The product design is frozen at PRD v0.5.3;
this file records the engineering slices built on top of it.

## v0.9.0 — 2026-12-21 · 控制权 + L1 修复 + 对比反馈 + 防回声

- **本读者案例管理**：设置 →「本读者案例」列表（signal/情境/日期/stage/move），逐条删除，
  全局开关「用过去的反馈帮助陪读」（AppSettings `readdeep.readerCases.enabled`）；关掉后不检索、不提议。
- **L1 即时修复**：`RepairPolicy` → `ContextBuilder`/Prompt「上一轮反馈：没接住…换一个不同的招式；
  不要重复 <move>」+ 候选过滤（仅一次）；`CoachContext.repair`（白名单 7→8）。
- **会话结束对比式反馈**：`SessionComparison.candidates`（assistant 非空、最后 5 句、≥2 句才弹）；
  `SessionComparisonView` 选「真帮到你了」「最像废话」；提交记 2 条 FeedbackRecord
  （reasonTags `session_comparison`），然后照旧到卡片草稿；跳过直达草稿。
- **防回声**：`ReaderCaseInjectionPolicy` 每第 5 个用户轮不注入 readerCases。
- 测试 **518 + 227 = 745 全绿**（+14）；截图 `docs/screens/v0.9/`；台账 `docs/agent/iteration-v0.9.md`。
- QA（12-22）：移除对比页容器 identifier 对子按钮的覆盖；偏好提议卡出现时自动滚入视野；
  新增 Learning UI 用例（对比提交/跳过、提议接受/拒绝、案例库开关/删除）。

## v0.8.0 — 2026-12-21 · L2 偏好提议（6 轮 TDD）

- **PreferenceProposalEngine**：最近 3 条 ReaderCase 信号一致 + 14 天 lookback + 偏好未满 5 条
  + 无同文偏好 + 未被拒绝（evidence-based id）→ 提议一条偏好。
- **App**：会话页提议卡「要记下这个偏好吗？」[加入]/[这次不用]；加入写 enabled CoachNote，
  拒绝写 `readdeep.preference.dismissed`、重启不重复；clearAllData 一起清。
- **证据**：**504 + 227 = 731 测试全绿**（+10）；模拟器 QA 钩子 `-seedPreference` /
  `-acceptPreference` / `-dismissPreference` 验证：notes 3→4（文本正确、enabled），dismiss 后重启不出现。
- 台账：`docs/agent/tdd-v0.8-preference-proposal.md`。

## v0.7.0 — 2026-12-21 · ReaderCase 本读者案例库（23 轮 TDD）

- **ReaderCase**（PRD 学习闭环 L2）：反馈 → 「情境 → 招式 → 反应」案例 → 下次检索。
  - `ReaderCaseBuilder`：skipped 不入库；trim + 80 字上限；换行折叠；空 move/空情境拒绝。
  - `ReaderCaseRetriever`：同 genre 过滤，同 stage > 同 move > 新近；同一 turn 只取最新反馈；
    每侧 ≤2 条；空情境防御。
  - `ReaderCaseLogging`：Core Data / 内存 / Demo；newest-first、删除、清空；200 条上限。
- **注入**：`CoachContext.readerCases`（白名单 6→7）→ `ContextBuilder` 透传 →
  `PromptAssembler` 在 `[Context]` 写「这个读者过去类似情境（是偏好，不是事实）」。
- **App 接线**：反馈落库同时生成案例；`lastCoachMoveID` 记录上一招；每轮 `buildContext`
  检索并注入；`clearAllData` 一并清空；`-readerCaseProbe` QA 钩子。
- **证据**：**494 + 227 = 721 测试全绿**（+26）；旧库迁移 `ZREADERCASE` 表出现、书架 4 本未丢；
  QA 钩子实测 `practical | transfer | prac_action | helped` 落库 1 条，clearAll 归零。
- 台账：`docs/agent/tdd-v0.7-reader-case.md`（23 轮 red→green 逐轮记录）。

## v0.6.0 — 2026-12-21 · Visual iteration（纸与墨 v2）

- **Section 刻度**：`RDSectionHeader` 与设置、周复盘的小节标题统一加 3pt 朱砂刻度，
  把每一节变成印刷章节的起笔；刻度对 VoiceOver 隐藏。
- **标签栏活跃胶囊**：当前 Tab 得到 `accentSoft` 胶囊底（`matchedGeometryEffect` 滑动），
  仍然 44pt 命中、标签封顶 Dynamic Type。
- **卡片描边**：`RDCard` 与周复盘统计/卡片/问题块增加 0.8pt 纸色 hairline，
  和白底形成清晰边界而不堆叠阴影。
- **主按钮**：墨底按钮增加 8% 内描边与柔投影，按下仍是原来的 0.982 缩放。
- **书架**：问候语降为衬线 aside，页面主标题只留「今天读到哪儿了？」；顶部日期加朱砂短线。
- **周复盘**：大号衬线小节标题加刻度，保持与档案/书架同一视觉语言。
- 版本：0.6.0（build 7）。
- 验证：Core `swift test` 全绿；`xcodebuild build` 成功；浅色/深色/默认字号截图复核
  （`docs/screens/v0.6/`）。

## Unreleased (v0.5.0)

### Added
- Local feedback ledger (`FeedbackEvent`): four-state turn feedback with
  session/turn/model/move, a settings list and per-row deletion.
- Safety: conservative first-person detector, a plain boundary-and-next-step
  response, coaching stops (no feedback row, no further sends, no card draft)
  and a local `SafetyEvent` kept for 180 days.
- Local diagnostics: whitelisted `AnalyticsEvent` storage, 13-month retention
  and a diagnostics export row.
- Weekly review (P1): local aggregation of seven days of cards, four-state
  calls, book list, feedback counts, rule-driven questions and Markdown.
- Card review history read path; stances survive relaunch and appear in the
  card detail sheet.
- Automatic lightweight migration for existing SQLite stores; adding entities
  no longer falls back to an in-memory store.
- CI workflow (Core tests, app build, privacy manifest) and
  `scripts/cloudkit_ready.sh` readiness report.
- Per-card memory consent (2026-12-15): a persistent "AI 记得什么" switch
  list in Settings; the session's "本次发送" sheet now lists the exact old
  cards and enabled preferences that will be sent and can toggle each one.
  New sessions default to the two newest allowed cards, capped at three.
- Card trash (2026-12-15): delete a confirmed card from its detail; it stays
  in 档案 → 最近删除 for 30 days with its versions and review history, can be
  restored, and is hard-deleted (reviews too) after the retention cutoff.
- Chapter management (2026-12-16): reader-managed chapter titles stored on the
  book (optional `chaptersJSON`, seeded once from catalog defaults); rename,
  delete and append up to 200; deleting a chapter adjusts reading progress.
- Session history (2026-12-16): book detail lists past 陪读 records with their
  goal and turn count; deleting one removes its transcript only. "直接离开"
  now really deletes that in-progress session.
- Delete-all now clears Book rows and their chapter titles too, not just
  shelf/card/session rows.
- Settings preference switches use a 51×44 `RDSwitch` (label/value preserved)
  instead of a 51×31 native switch, clearing the hit-area audit complaint for
  the Toggle; one unattributed audit note remains (see checkpoint).

### Fixed
- Feedback-ledger delete was a dead tap target (10×12pt stroked icon); it is
  now a 44×44 control with a rectangle content shape and actually deletes the
  row from SQLite.
- After a safety stop the session composer still invited another turn; input,
  mic and send are now disabled and the end dialog no longer promises a card.
- The About row hard-coded `0.2 · Demo`; it now reads the bundle version, and
  the app is bumped to 0.5.0 (build 6).
- UI suites are isolated: `-clearKey` test hook, key cleanup in the BYOK and
  settings cases, destructive delete-all checks moved to a last-running class.

## v0.4.1 — CloudKit readiness without entitlements
- `ReadDeepStore.Mode.cloudKit` with a fail-closed entitlement check (macOS
  `SecTask`, iOS build flag) so an unsigned build cannot crash on `CKContainer`.
- `SyncStatus` and the CloudKit boot attempt with a local fallback toast.
- Entitlements template + dual-device acceptance manual.

## v0.4.0 — Voice input
- Pure voice capture state machine (permission, on-device/online consent,
  60 s cap, review-before-send) with 65 contract tests.
- Apple Speech transcriber, recording bar and editable confirmation sheet.

## v0.3.1 — Persistence polish
- `setProgress` / `setGoal` writers, `editCard` book guard, resumable seeding.

## v0.3.0 — SQLite runtime
- `AppStore`/`ReadDeepStore` wiring, one-shot seeding through protocols,
  genre-tag mapping, `-keychainProbe`, card book association.

## v0.2.0 — BYOK networking + real core wiring
- `OpenAICompatibleClient`, `URLSessionTransport`, `KeychainAPIKeyStore`.
- Session now runs the real `CoachService` pipeline; export moved to a tested
  `ExportService` (Markdown + JSON).

## v0.1.0 — Vertical slice
- Deterministic coach pipeline (stage machine, guardrails, prompt assembly,
  JSON parse/retry/fallback), catalog ranking, in-memory + Core Data stores,
  SwiftUI shelf/session/cards/settings, 224-test contract suite.

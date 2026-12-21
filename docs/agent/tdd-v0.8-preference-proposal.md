# TDD 台账 — L2 偏好提议（v0.8）

> 2026-12-21。接 `docs/coach/feedback-learning-loop-v0.1.md` §4.3：
> 「连续 3 次同类反馈，才提议一条偏好；[加入] [这次不用]」。
> 依赖 v0.7 的 `ReaderCase` 库。**6 轮 red→green**，新增 10 条测试。

## 行为

```
最近 3 条 ReaderCase（skipped 不计、不算断）信号一致
  + 最新一条在 lookback 14 天内
  + 偏好少于 5 条、没有同文偏好、没被拒绝过
  → PreferenceProposal（id 由 signal + 三条 evidence 的 UUID 组成）
  → 会话页底部卡片「要记下这个偏好吗？」[加入] [这次不用]
     加入  → 写一条 enabled 的 CoachNote（文本即偏好）→ 下次 prompt 自动带上
     不用  → 把 proposal.id 存进 AppSettings（readdeep.preference.dismissed）
```

三个模板：

| signal | 文本 |
|---|---|
| helped | 你更喜欢先接住你的话，再问一个具体问题。 |
| missed | 没接住时先换一个角度，不要重复同一种问法。 |
| lecture | 少解释，多问一个具体的问题；一次只问一件事。 |

## 新代码

| 文件 | 内容 |
|---|---|
| `Packages/ReadDeepCore/Sources/ReadDeepCore/Learning/PreferenceProposal.swift` | `PreferenceProposal`、`PreferenceProposalEngine`（lookbackDays 14、maxNotes 5、template(for:)） |
| `ios/ReadDeep/App/AppContainer.swift` | `dismissedPreferenceIDs`, `preferenceProposal`, `refreshAll` 计算；`acceptPreferenceProposal` / `dismissPreferenceProposal`；`AppSettings` 持久化；clearAllData 清除；QA 钩子 `-seedPreference` / `-acceptPreference` / `-dismissPreference` |
| `ios/ReadDeep/Features/Session/SessionView.swift` | `preferenceProposalCard`（加入 / 这次不用，44pt 命中，identifier `session.preferenceProposal` / `session.preferenceAccept` / `session.preferenceDismiss`） |
| `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/PreferenceProposalTests.swift` | 10 条测试 |

## 逐轮记录（6 轮 red→green）

| # | 测试（先红） | 实现要点 |
|---|---|---|
| 1 | `needsThreeCases` | 少于 3 条永不提议 |
| 2 | `helpedProposal` | 3 条 helped → proposal；evidence 新→旧、createdAt=最新；id 稳定 |
| 3 | `mixedSignals` | 最近三条信号不一致 → nil |
| 5 | `dismissed` | `dismissedIDs` 含 proposal.id → nil |
| 6 | `existingNote` | 已有同文偏好 → nil |
| 7 | `notesFull` | 已有 5 条偏好 → nil |

补充说明（如实）：

- **第 4 轮 `staleStreak` 是 green-first**：14 天 lookback 检查随第 3 轮一起写进实现，
  写测试时已经通过，不计入 6 轮 red→green。
- 验证测试 3 条（同样 green-first）：`skippedIgnored`（skipped 不计数、不断连）、
  `latestStreakOnly`（只取最近 3 条，旧 streak 不影响）、`templates`（三种模板互不相同、skipped 无模板）。

## App 级证据（模拟器 iPhone 17 / iOS 27）

- `-screen session -seedPreference` → 3 条 ReaderCase → 会话页出现提议卡（截图）。
- `-dismissPreference`：toast「这次先不记」、卡片消失；`ZCOACHNOTE=3` 不变；
  `readdeep.preference.dismissed` 写入；**重启后同一批案例不再显示**（截图）。
- `-acceptPreference`：`ZCOACHNOTE 3→4`，新行文本= helped 模板、`ZENABLED=1`；
  会话顶部「本次发送」偏好数 `2→3`；卡片消失（截图）。
- `-clearAll`：`ZCOACHNOTE=0`、`ZREADERCASE=0`、`ZSHELFENTRY=0`，
  dismissed 数组清空；重装后书架 4 本、偏好 3 条回来。
- 截图：`docs/screens/v0.8/preference-proposal.png` / `-dismissed.png` / `-accepted.png`。

## 验证

- `swift test --package-path Packages/ReadDeepCore --disable-sandbox` → **504 + 227 = 731 全绿**
  （v0.7 为 494 + 227 = 721，+10 条）。
- `xcodebuild build` / `build-for-testing` 成功。
- 沙箱限制未变：App 单测/UI 测试执行仍 `Pseudo Terminal Setup Error`；
  模拟器也无 Simulator.app GUI，无法鼠标点按——以 QA 启动钩子 + SQLite 检查验证。

## 有意不做

- 不做提议的历史列表 / 撤销入口（`我的 → 陪读偏好` 里可看到、可关、可删这条偏好）。
- 不做「同意后也把同意记录写库」——认可体现在新 CoachNote 上。
- 不做自定义偏好文本编辑（现有偏好管理沿用）。

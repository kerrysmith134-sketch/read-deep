# TDD 台账 — ReaderCase 本读者案例库（v0.7）

> 2026-12-21。对应 `docs/coach/feedback-learning-loop-v0.1.md` 的「读者自己的库」。
> 每一轮：**先写失败测试 → 看它红 → 最小实现 → 看它绿**。
> 共 **23 轮 red→green**，另 3 条锁定/验证测试（非 red-first）。Core 新测试 **26 条**。

## 交付的闭环

```
反馈（帮到了 / 没接住 / 太像讲课）
  → ReaderCaseBuilder 生成一条「情境 → 招式 → 反应」的 ReaderCase
  → ReaderCaseLogging 落本机（Core Data / 内存 / Demo）
  → 下一轮：ReaderCaseRetriever 按 genre / stage / move / 时间 选 ≤2 正例 + ≤2 负例
  → ContextBuilder → CoachContext.readerCases
  → PromptAssembler 在 [Context] 写入「这个读者过去类似情境（是偏好，不是事实）」
  → 模型真正收到的 prompt（CoachService 直通）
```

新增 / 修改：

| 文件 | 内容 |
|---|---|
| `Packages/ReadDeepCore/Sources/ReadDeepCore/Learning/ReaderCase.swift` | `ReaderCase`, `ReaderCaseBuilder`, `ReaderCaseSelection`, `ReaderCaseRetriever`, `ReaderCaseLogging`, `ReaderCaseLimit` |
| `.../Persistence/ReadDeepModel.swift` | 新实体 `ReaderCase`（12th entity）；字段 id/turnID/sessionID/profile/stage/moveID/signal/situation/createdAt |
| `.../Persistence/Stores.swift` | `ReadDeepStore` 读写删清；`InMemoryReaderCaseLog`；写入时应用 200 条上限 |
| `.../Contracts.swift` | `CoachContext.readerCases`（默认空；白名单从 6 → 7 字段） |
| `.../Engine.swift` | `ContextBuilder.build(..., readerCases:)` 透传；`PromptAssembler.render` 写读者库块，并硬性 `prefix(2)` |
| `ios/ReadDeep/App/AppStore.swift` | `StoreHandle.readerCases`，4 条 store 构造路径（cloud / persistent / ephemeral / demo） |
| `ios/ReadDeep/App/AppContainer.swift` | 反馈 → builder → log；`lastCoachMoveID`；`buildContext` 检索注入；`clearAllData` 清案例；`-readerCaseProbe` QA 钩子 |
| `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/ReaderCaseTests.swift` | 26 条 ReaderCase 测试（8 suites） |
| `Tests/ReadDeepCoreTests/ContextBuilderTests.swift` | 白名单更新为 7 字段，并断言 ReaderCase 不带 title/author/bookID |

## 逐轮记录（23 轮 red→green）

| # | 测试（先红） | 实现要点 |
|---|---|---|
| 1 | `ReaderCaseValueTests.roundTrip` | `ReaderCase` Codable/Equatable 值类型 |
| 2 | `ReaderCaseBuilderTests.skippedIsNotACase` | skipped 不生成 case |
| 3 | `...helpedMakesCase` | helped → case，带 profile/stage/move/turn/session/createdAt |
| 4 | `...negativeSignalsMakeCases` | missed / lecture 保留负向 signal |
| 5 | `...situationTrimming` | 去首尾空白 + 80 字符上限（Character 安全） |
| 6 | `...moveIDRequired` | moveID 去空后不能为空 |
| 7 | `ReaderCaseRetrieverTests.sameProfileOnly` | 只取同 genre |
| 8 | `...partition` | helped → positives；missed/lecture → negatives |
| 9 | `...prefersSameStage` | 同 stage 优先 |
| 10 | `...prefersSameMove` | 同 stage 内同 move 优先 |
| 11 | `...recencyTieBreak` | 同分取新 |
| 12 | `...defaultLimit` | 默认每侧最多 2 条 |
| 13 | `...negativeLimit` | 负 limit 夹到 0（红：`prefix` 直接 fatal error） |
| 14 | `...duplicateTurnDeduped` | 同一 turn 改口只取最新反馈 |
| 15 | `ReaderCaseStorageTests.inMemoryNewestFirst` | 内存 log newest-first |
| 16 | `...inMemoryDelete` | 内存删除一条 / eraseAll 返回条数 |
| 17 | `...storePersists` | ReaderCase 实体 + ReadDeepStore 持久化，重开仍在 |
| 18 | `ReaderCaseContextTests.defaultEmpty` | `CoachContext.readerCases` 默认空 |
| 19 | `ReaderCaseContextBuilderTests.passesSelection` | ContextBuilder 透传选择 |
| 20 | `ReaderCasePromptTests.rendersCases` | Prompt 写入正/负例块，标注「是偏好，不是事实」 |
| 21 | `ReaderCaseBuilderTests.blankSituationRejected` | 空白情境不生成 case |
| 22 | `...situationWhitespaceCollapsed` | 换行/制表折叠为单空格（保留正文原有空格） |
| 24 | `ReaderCaseRetrieverTests.blankSituationNotRetrieved` | 检索侧再防御空白情境 |

> 17 轮里的 Core Data entity 加入后，原有 `ContextBuilderTests.noBookMetadataFields`
> 因白名单从 6 变 7 而红过一次；同步把白名单改为 7 并新增「ReaderCase 无 title/author/bookID」断言。

## 非 red-first 的锁定 / 验证测试（3 条）

| 测试 | 说明 |
|---|---|
| `ReaderCaseStorageTests.libraryCap` | 200 条上限：测试与实现同一步落地（red-first 未观察到，不计入 23 轮） |
| `ReaderCaseStoreDeleteTests.storeDeletes` | Store 删除/清空 + 重开仍空（守住已实现行为） |
| `ReaderCaseEndToEndTests.promptReachesLLM` | CoachService 真实路径发出的 prompt 含读者库块（Mock LLM 捕获） |

## 验证

- `swift test --package-path Packages/ReadDeepCore --disable-sandbox` → **494 + 227 = 721 全绿**
  （之前 468 + 227 = 695；ReaderCase 净增 26 条）。
- `xcodebuild build` → BUILD SUCCEEDED；`xcodebuild build-for-testing` → TEST BUILD SUCCEEDED。
- 模拟器（iPhone 17 / iOS 27）旧库升级：`ZREADERCASE` 新表出现，`ZSHELFENTRY=4`、`ZBOOK=4` 未丢。
- App 级 QA 钩子 `-screen session -readerCaseProbe`（真实 `sendTurn` → demo coach → 反馈）：
  `ZREADERCASE=1`，`practical | transfer | prac_action | helped | 「我想试着用自己的话说说差序格局。」`。
- 删除全部数据：`ZREADERCASE → 0`、`ZFEEDBACKEVENT → 0`、`ZTHOUGHTCARD → 0`、`ZSHELFENTRY → 0`；重装后书架 4 本回来。
- App 单元测试仍受沙箱 PTY 限制（`Pseudo Terminal Setup Error`），只能编译不能执行；UI 测试同理。

## 有意不做的

- 不做全量「案例库」界面与检索解释面板（本轮只打核心闭环）。
- 不发任何案例出设备；不做跨读者案例。
- 不把未确认的推断写进 prompt；没有「系统方法库」自动更新。

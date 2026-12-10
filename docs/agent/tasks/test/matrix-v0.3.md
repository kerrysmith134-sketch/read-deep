# test matrix v0.3 — bookID 持久化 × 正常 / 边界 / 对抗

> 依据 `SPEC-v0.3.md` §1/§5（不参考 backend 实现）。每行 = `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/`
> 中一个 `@Test`（name 为字面量）。共 **30 条**：6 Codable + 9 InMemory + 10 ReadDeepStore(in-memory)
> + 5 ReadDeepStore(on-disk)。零网络、零 App 依赖、零真实用户数据。

## 1. 契约矩阵

| # | 组件 | 正常 | 边界 | 对抗 / 负面 |
|---|---|---|---|---|
| 1 | **`CardSnapshot` Codable** `CardSnapshotBookIDCodableTests` | `a card with a book id round-trips through JSON unchanged`（含 `bookID`，`==` 全等） | `every card field survives the round trip`（9 个字段逐一比对，防"换位"）；`an explicit null bookID decodes the same as a missing one`（`null` 与缺键同义） | `a legacy payload without bookID decodes with a nil book id`（v0.2 JSON → nil，非零值 UUID）；`a version snapshot with a legacy card body decodes with a nil book id`（历史版本快照同样 nil） |
| 2 | **编码回写兼容** | `a book-less card is written in a shape old readers still decode`（无书卡重编码后仍可解析，键值未丢） | 同上（`JSONSerialization` 复核为对象而非数组/字符串） | — |
| 3 | **`cards(nil)` 全量** `InMemoryCardBookIDTests` / `StoreCardBookIDTests` | `cards(nil) returns confirmed cards from every book`（2 书 2 卡，id 集合相等） | `an empty store returns no cards for nil, any book, or drafts`（Store 专属：空库三路全空） | — |
| 4 | **`cards(bookID:)` 过滤** | `cards(bookID:) returns only that book's confirmed cards`（A 书只得 A 卡；A 卡 `bookID == A`） | `cards(bookID:) for a book with no cards is empty`（未知书 → 空，不是全量） | `cards(bookID:)` 不得把 nil-bookID 的历史卡混进 A 书（`!forB.contains { $0.id == legacy.id }`）；`cards(nil)` 仍须含该历史卡（count == 3） |
| 5 | **`drafts()` 不过滤** | `drafts() is not filtered by book and keeps each draft's book id`（A/B 两书草稿都在，各自 bookID 正确） | 同一测试：`cards(bookID:)` 此时必须为空（草稿不得泄漏进已确认列表） | `an unconfirmed draft is never returned by cards(bookID:)`（同书下"已确认 + 草稿"共存） |
| 6 | **草稿 → 确认** | `confirmDraft keeps the draft's book id`（确认后 `bookID` 不变、`version == 1`、`cards(A)` 可见） | — | — |
| 7 | **草稿 → 确认 → 编辑 → 版本** | `draft to confirm to edit bumps the version and keeps the book id everywhere`（版本号 `[1,2]`、`bookID` `[A,A]`、判断值 `[初判,改判]`、`parentVersionID` 链、`deviceID`） | InMemory 版同时断言 `versions.count`、`stored.version == 2` | `editCard keeps the stored book id when the edited snapshot omits it`（编辑快照 `bookID == nil` 时不得清空——SPEC §1 "写入路径必须保留 bookID"） |
| 8 | **软删** | `a soft-deleted card leaves cards() but keeps its versions and book id`（`cards(nil)`/`cards(A)` 均空；版本仍可读且 bookID 正确） | 同测试：另一张草稿仍在 `drafts()` 且 bookID 正确（软删不得殃及草稿） | Store 版连删两次（幂等，不抛） |
| 9 | **on-disk 重开：书架/会话/笔记** `StoreOnDiskWiringTests` | `shelf, sessions and coach notes survive a reopen`（2 条目 + 状态/书名/作者/题材/subgenre；会话 goal/profile/stage/turnCount/isFinished；3 Turn 的 id/内容/角色/stage 顺序；3 条笔记含 `enabled == false`） | 同一测试：重开后**继续写**（删 1 条笔记 → 2 条），证明不是只读快照 | 数据库文件在临时目录，用例间零共享 |
| 10 | **on-disk 重开：卡片/版本/过滤** | `card bookID, versions and per-book filtering survive a reopen`（A 卡编辑到 v2、B 卡 v1、A 草稿；`cards(nil)=2`、`cards(A)=1`、`cards(B)=1`、`cards(未知)=空`、`drafts=[A 草稿]`；版本 `[1,2]`、`bookID [A,A]`、判断 `[初判,改判]`、parent 链、deviceID） | 同测试：`version == 2` 与 `judgment == 改判` 在重开后仍在（编辑不是内存态假象） | — |
| 11 | **2 本在读上限** | `the two-active-reading limit is still enforced after a reopen`（重开后第 3 本抛 `activeReadingLimitReached(limit: 2)`） | 同测试：拒绝后**未落库**（仍 2 在读 + 第 3 本 `wantToRead`）；置一本 `.finished` 后第 3 本可置 `.reading` | 错误值用 `#expect(throws:)` 精确比对，不是"抛了就行" |
| 12 | **软删跨重启** | `a soft delete survives a reopen and leaves drafts and versions intact`（重开后 `cards(nil)`/`cards(A)` 仍空；草稿在；版本 2 条 bookID `[A,A]`） | 同测试：重开后确认草稿 → 落入 `cards(A)` 与 `cards(nil)`，bookID 正确 | 两版 `deleteCard` 幂等 |
| 13 | **真落盘** | `the on-disk store writes a SQLite file at the given URL`（文件存在且 size > 0） | — | 用 `NSSQLiteStoreType` 路径而非内存库，防止"假重开" |

## 2. 双实现一致性

`InMemoryCardRepository` 与 `ReadDeepStore(mode: .inMemory)` 由**镜像用例**分别断言（#3–#8 共 9 + 10 条），
任何一侧偏离 SPEC 都会单点变红，避免"double 对了、真库错了"或反之。

## 3. 覆盖缺口（有意）

- **排序**（`newest-first`）：不新增断言。`saveDraft` 用 `Date()` 打点，同毫秒并列会让 Core Data 的
  `createdAt DESC` 与内存的插入序反转产生 flaky；既有 v0.1 用例也不断言卡序。
- **`progressChapter` 写入**：协议无 setter（只有 `add` 置 0），只断言状态与书目字段，不改契约。
- **升级既有 v0.2 库**：`ReadDeepThoughtCard.bookID` 在 main 的模型里**已存在**（v0.3 未新增属性），
  故不需要迁移用例；若 backend 真的改动模型，须另加"旧库打开"用例（本报告 §5 提醒 lead）。
- **`ReadDeepCoreBackendTests`**：backend 自有套件，本轮不改、不重复计分（161 条仅做回归证据）。

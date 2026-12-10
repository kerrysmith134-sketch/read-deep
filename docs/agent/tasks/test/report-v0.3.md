# test report v0.3 — 卡片 ↔ 书目持久化契约

> 分支 `tests` / worktree `.agents/worktrees/tests`，基线 `ab614fb`（main：v0.2 全绿 + `CardSnapshot.bookID`）。
> 验收依据：`SPEC-v0.3.md` §1（bookID 契约）、§5（测试要求）、§6（验收门 G1）。
> **只新增 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/**` 3 个文件与 `docs/agent/tasks/test/**` 3 个文件；
> 既有测试/源码一字未改；未 commit / 未 push。**

## 1. 摘要

| 项 | 值 |
|---|---|
| 新增 `@Test` | **30 条**（6 Codable + 9 InMemory + 10 ReadDeepStore-inMemory + 5 ReadDeepStore-on-disk） |
| 新增套件 | 4 个 + 1 个共享夹具文件 |
| 旧用例回归 | **276 + 161 = 437 全绿，0 issue**（未动任何既有断言） |
| 当前 stub 态 | 306 tests / 38 issues：**12 条失败全部来自新套件**，旧 437 条 0 失败 |
| 参考实现下 | **30/30 通过**（整套 306 + 161 全绿）→ 断言可满足，非空转 |
| 真实断言失败（B 类） | **0 条**（38 issues 全部归因到 SPEC §1 未实现的 5 个缺口，见 §4） |
| 结论 | 套件可用；backend 合并后预期 **306 + ≥161 tests / 0 issue** |

## 2. 交付

| 文件 | `@Test` | 覆盖 |
|---|---|---|
| `CardPersistenceTests.swift` | 25 | `CardSnapshot` Codable（缺键/null/往返/全字段/历史版本 JSON）；`cards(nil)` 全量、`cards(bookID:)` 过滤、未知书为空；`drafts()` 不过滤且带 bookID；草稿→确认→编辑（版本 +1）→版本快照 bookID 全程保留；软删后版本与草稿不受影响 |
| `StoreWiringTests.swift` | 5 | 临时目录 on-disk：书架/会话/Turn/笔记重开仍在；卡片 bookID/版本/按书过滤重开仍在；2 本在读上限重开后仍精确抛 `activeReadingLimitReached(limit: 2)` 且拒绝未落库；软删跨重启；真写出 SQLite 文件 |
| `PersistenceTestSupport.swift` | — | `makeBookCard(bookID:)`、每个用例独立临时目录、`withOnDiskStore`（作用域结束显式 ARC 释放，下一次调用即"重开"） |
| `docs/agent/tasks/test/plan-v0.3.md` | — | 只读探索结论、方案取舍、止损 |
| `docs/agent/tasks/test/matrix-v0.3.md` | — | 30 条 × 正常/边界/对抗 矩阵 + 覆盖缺口 |

## 3. 证据

### 3.1 基线（改动前，`ab614fb`）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 276 tests in 22 suites passed after 0.051 seconds.
✔ Test run with 161 tests in 20 suites passed after 0.024 seconds.
```

### 3.2 当前工作区（stub 态，新增 30 条）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✘ Test run with 306 tests in 26 suites failed after 0.078 seconds with 38 issues.
✔ Test run with 161 tests in 20 suites passed after 0.029 seconds.

✘ Suite "ReadDeepStore bookID (in-memory mode)" failed with 18 issues.
✘ Suite "ReadDeepStore on-disk wiring"          failed with 12 issues.
✘ Suite "InMemoryCardRepository bookID"         failed with  8 issues.
✔ Suite "CardSnapshot bookID (Codable)"         passed with   6 tests / 0 issue.
```

- 30 条新用例：**18 通过 / 12 失败**；`CardSnapshot` Codable 6 条全绿（该契约已在 main 满足）。
- **38 个 issue 全部落在 `CardPersistenceTests.swift`（26）+ `StoreWiringTests.swift`（12）**，
  用 `grep "recorded an issue at" | grep -v 新文件` 复核为空 → 旧 437 条无一被波及。
- on-disk 重开机制实测可用（无 `database is locked`）：5 条里 3 条在 stub 下即通过
  （书架/会话/笔记、2 本上限、SQLite 文件落盘），失败的 2 条只差 bookID。

### 3.3 可满足性验证（关键：防止"写给自己看的断言"）

把 stub 按 SPEC §1 最小改造成参考实现（**只动 6 处**，见 §5），跑全套：

```bash
✔ Test run with 306 tests in 26 suites passed after 0.086 seconds.   # 276 旧 + 30 新
✔ Test run with 161 tests in 20 suites passed after 0.032 seconds.
```

→ **30/30 新用例通过**，且旧 276 条依旧全绿 → 每条断言都能被一个合规实现满足，无一条是空话。

### 3.4 还原（源码逐字节回到 stub）

| 文件 | 改造前 / 还原后 SHA-256 | 一致 |
|---|---|---|
| `Sources/ReadDeepCore/Persistence/ReadDeepModel.swift` | `7339611a71e3421b1987a1611ce8c71cd07057d6f45e52e2f43d2af179891b4e` | ✅ |
| `Sources/ReadDeepCore/Persistence/Stores.swift` | `fd3fb41b8007fa6ef102985fb95279769d077cb600fe62f6dceccb8621680d7c` | ✅ |

`git status --short` 只剩 3 个新测试文件与 `docs/agent/tasks/test/plan-v0.3.md`（matrix/report 随后写入），
`Sources/**`、`Contracts.swift`、`Package.swift`、`ios/**`、既有 16 个测试文件均未改动。

## 4. 预期失败清单（stub 态，12 条 / 38 issues）

分类口径：**A = SPEC §1 尚未实现**；**B = 实现存在但行为不符 SPEC（真实断言失败）**。

| 套件 | 失败用例 | issues | 归因 |
|---|---|---|---|
| `InMemoryCardBookIDTests` | `cards(bookID:) returns only that book's confirmed cards` | 4 | 缺口 3：内存实现忽略 `bookID` 参数 → 返回全量 |
| | `cards(bookID:) for a book with no cards is empty` | 1 | 缺口 3（同上） |
| | `editCard keeps the stored book id when the edited snapshot omits it` | 3 | 缺口 4：`editCard` 不保留原 bookID |
| `StoreCardBookIDTests` | `cards(bookID:) returns only that book's confirmed cards` | 4 | 缺口 1（非 nil bookID 全变 nil）+ 缺口 2（不过滤） |
| | `cards(bookID:) for a book with no cards is empty` | 1 | 缺口 2 |
| | `drafts() is not filtered by book and keeps each draft's book id` | 2 | 缺口 1：`snapshot` 不读 `bookID` → 草稿读出 nil |
| | `confirmDraft keeps the draft's book id` | 2 | 缺口 1（映射）+ 缺口 2（过滤空结果） |
| | `draft to confirm to edit bumps the version and keeps the book id everywhere` | 4 | 缺口 1（映射）+ 缺口 4（编辑保号） |
| | `editCard keeps the stored book id when the edited snapshot omits it` | 3 | 缺口 1 + 缺口 4 |
| | `a soft-deleted card leaves cards() but keeps its versions and book id` | 2 | 缺口 1（版本快照 bookID 为 nil） |
| `StoreOnDiskWiringTests` | `card bookID, versions and per-book filtering survive a reopen` | 9 | 缺口 1（映射）+ 缺口 2（过滤）；版本号/判断值/父子链在 stub 下**已通过**，证明持久化本身没坏 |
| | `a soft delete survives a reopen and leaves drafts and versions intact` | 3 | 缺口 1（映射）+ 缺口 2 |

**B 类：0 条。** 依据：§3.3 参考实现下 30 条全绿；§3.2 旧 437 条 0 issue；38 个 issue 全部只出现在新文件。

## 5. 给 backend 的缺陷清单（按"最容易被漏"排序）

改这 6 处即可让 38 issues 归零（参考实现已实测）：

1. **`ReadDeepModel.swift:199-211` `ReadDeepThoughtCard.snapshot` 丢 `bookID`**（影响最大，约 20 条断言）
   ```swift
   // CardSnapshot 初始化末尾补：
   bookID: bookID.flatMap(UUID.init(uuidString:))
   ```
2. **`ReadDeepModel.swift:213-221` `apply(_:)` 不写 `bookID`** → 即使模型有列，`saveDraft` 也永远存 nil
   ```swift
   bookID = card.bookID?.uuidString
   ```
3. **`Stores.swift:232-243` `ReadDeepStore.cards(bookID:)` 完全忽略参数**
   ```swift
   var format = "status == %@ AND deletedAt == nil"
   var arguments: [Any] = [Self.confirmedStatus]
   if let bookID { format += " AND bookID == %@"; arguments.append(bookID.uuidString) }
   // NSPredicate(format: format, argumentArray: arguments)
   ```
   同时删掉函数上方"bookID cannot be honoured yet"的过期注释，别让它继续误导。
4. **`Stores.swift:655-660` `InMemoryCardRepository.cards(bookID:)` 同样忽略参数**
   ```swift
   .filter { bookID == nil || $0.bookID == bookID }
   ```
5. **`Stores.swift:303-333` / `:698-719` 两个 `editCard` 都会清空 bookID**
   编辑快照由 UI 从卡片复制而来，`bookID` 很可能为 nil；SPEC §1 要求"写入路径必须保留 bookID"：
   ```swift
   updated.bookID = content.bookID ?? card.snapshot.bookID       // Core Data
   updated.bookID = content.bookID ?? existing.bookID            // In-memory
   ```
6. **版本快照无需单独改**：`Stores.swift:293/326` 的 `encodeSnapshot(card.snapshot)` 在 #1、#2 修好后自然带
   bookID。不要改成手拼 JSON，否则历史版本仍会丢号。

补充（非硬性，但建议）：

- `saveDraft` 走 `existing.apply(card)` 时若调用方传 nil bookID 会清空既有归属；若前端有"再存一次草稿"路径，
  建议同样用 `card.bookID ?? existing.bookID` 兜底。
- SPEC §3.5 的"旧库升级"在本轮**实际不存在**：`ReadDeepThoughtCard.bookID` 属性在 main 的模型里已经存在
  （v0.3 未新增属性），所以不产生迁移。若 backend 顺手加了别的属性/改了 `ReadDeepStore` 的 store 选项，
  旧库打开可能因无迁移策略而失败——这一点本轮没有覆盖，需要时再补"旧库打开"用例。

## 6. 合并后复跑（lead 用）

```bash
cd /Users/kerrychu/read-together              # 合并后的主工作区
swift test --package-path Packages/ReadDeepCore --disable-sandbox
# 期望：306 tests / 0 issue（ReadDeepCoreTests） + ≥161 tests / 0 issue（Backend 自有新增）

# 只看新增套件（30 条）
swift test --package-path Packages/ReadDeepCore --disable-sandbox \
  --filter "CardSnapshotBookIDCodableTests|InMemoryCardBookIDTests|StoreCardBookIDTests|StoreOnDiskWiringTests"
# 期望：30 tests / 0 issue；套件耗时 < 0.1s（on-disk 5 条合计约 0.1s，临时库用后即删）
```

红灯分诊顺序：① `cards(bookID:)` 是否真的加了 `AND bookID == %@`；② `snapshot`/`apply` 是否带 `bookID`
（这一条会让"写入成功但读回 nil"以最迷惑的形式出现）；③ `editCard` 是否保号；④ 才怀疑断言本身
（先按 §3.3 复跑参考实现对照）。

## 7. 风险 / 未做

- **排序不断言**：`newest-first` 在 Core Data 用 `createdAt DESC`，与内存插入序在"同毫秒"下可能不一致，
  断言会 flaky；PROTOCOL 的排序语义留给 backend 自有测试，本套件只断言"集合/过滤"。
- **`progressChapter` 无 setter**（协议只有 `add` 置 0），书架进度写入未覆盖。
- **旧库迁移未覆盖**：见 §5 补充说明，本轮 schema 无变化故不适用。
- **未新增 XCTest/XCUITest**，未碰 `ios/**`；磁盘用例只用系统临时目录，不写仓库。
- 既有 Keychain 套件在本机以 skip 呈现（v0.2 report §6 已记录的环境限制），与 v0.3 无关，非回归。
- **无 v0.1/v0.2 遗留缺陷需要上报**：旧 437 条复跑 0 issue，未改其任何断言。

## 8. 变更文件清单

```
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CardPersistenceTests.swift    (25 @Test)
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/StoreWiringTests.swift        ( 5 @Test)
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/PersistenceTestSupport.swift  (夹具)
新增  docs/agent/tasks/test/plan-v0.3.md
新增  docs/agent/tasks/test/matrix-v0.3.md
新增  docs/agent/tasks/test/report-v0.3.md
```

建议 commit message：

```
test(core): v0.3 card/book persistence contract

- CardPersistenceTests: bookID Codable compatibility (legacy JSON -> nil),
  per-book filtering, unfiltered drafts, draft/confirm/edit version snapshots
  keeping bookID, soft delete leaving versions intact; mirrored in-memory and
  Core Data assertions
- StoreWiringTests: on-disk reopen (shelf, sessions, turns, cards + versions,
  coach notes), two-active-reading limit after reopen, soft delete across
  restart, real SQLite file
- 30 new cases; existing 437 untouched and green
```

# test plan v0.3 — 持久化契约（bookID）

> 分支 `tests` / worktree `.agents/worktrees/tests`，基线 `ab614fb`（main：v0.2 全绿）。
> 依据：`SPEC-v0.3.md` §1（bookID 契约）、§5（测试要求）、§6（验收门）。
> 只写 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/**` 与 `docs/agent/tasks/test/**`。

## 1. 探索结论（Plan 模式，只读）

| 事实 | 位置 | 对本轮的影响 |
|---|---|---|
| `CardSnapshot.bookID: UUID?` 已在 main，`init(..., bookID: nil)` 为默认参数 | `Contracts.swift:218-256` | 可直接构造带/不带 bookID 的卡；Codable 为合成实现（Optional → `decodeIfPresent`） |
| `ReadDeepThoughtCard.bookID: String?` 属性**已存在**于模型 | `ReadDeepModel.swift:81` | 迁移风险 = 0；缺的只是映射与过滤 |
| `snapshot` / `apply` **未**读写 `bookID` | `ReadDeepModel.swift:199-222` | Core Data 往返会丢 bookID → 预期失败点 1 |
| `cards(bookID:)` 完全忽略参数，注释仍写 v0.1 | `Stores.swift:228-243` | 按书过滤无效 → 预期失败点 2 |
| `InMemoryCardRepository.cards(bookID:)` 同样忽略参数 | `Stores.swift:655-660` | 两实现一致地"错"；过滤断言在两侧都会红 |
| `drafts()` 返回整卡快照 | 两侧 | 草稿带 bookID 取决于 `saveDraft` 是否落库 → 预期失败点 3 |
| `editCard` 只强制 `updated.id`，不强制 `bookID` | `Stores.swift:303-333` | 编辑丢书风险 → 预期失败点 4 |
| `versions(of:)` 读 `snapshotJSON` | 两侧 | 版本快照 bookID 取决于 `encodeSnapshot` 的源对象 → 预期失败点 5 |
| `onDisk` 用 `NSSQLiteStoreType`，无 close API | `Stores.swift:23-46` | 重开测试必须依赖 coordinator 释放；先做探针验证 |
| 既有 437 = 276（`ReadDeepCoreTests`）+ 161（`ReadDeepCoreBackendTests`） | 实跑 | 回归基线 |

## 2. 方案取舍

| 决策 | 选项 A | 选项 B | 采用 |
|---|---|---|---|
| 测试落点 | 新文件 `CardPersistenceTests` / `StoreWiringTests` | 在 `CoreDataStoreTests` 里加 | **A**：既有文件一字不动，回归风险 0，报告可逐文件计用例 |
| 双实现一致性 | 写一份通用 helper 跑两遍 | 两套镜像用例 | **A（helper 记账 + 镜像断言）**：helper 只造数据与返回观测，`#expect` 留在套件里，失败点是测试名而非 helper |
| 重开验证 | 同一进程内释放 store 后再开 | 子进程写/读 | **A**：不依赖额外可执行文件；探针失败则降级并在报告写清 |
| bookID 编辑语义 | 只测"带 bookID 编辑后仍在" | 另测"编辑快照省略 bookID 也不丢" | **A + B**：SPEC §1 字面为"写入路径必须保留 bookID"，B 单列一条并在报告注明解读 |
| 排序 | 断言 newest-first | 不断言 | **不断言**：`saveDraft` 用 `Date()` 秒级精度可能并列，会 flaky；矩阵列为有意缺口 |
| 时长 | 每个 on-disk 用例新开临时库 | 共享一个库 | **A**：`<1s/套件`，互不污染 |

## 3. 交付文件与用例预算

| 文件 | 套件 | `@Test` |
|---|---|---|
| `PersistenceTestSupport.swift` | —（夹具：`makeBookCard`、临时目录、双书播种） | 0 |
| `CardPersistenceTests.swift` | `CardSnapshot bookID (Codable)` / `InMemoryCardRepository bookID` / `ReadDeepStore bookID` | 6 + 9 + 10 = 25 |
| `StoreWiringTests.swift` | `ReadDeepStore on-disk wiring` | 5 |

## 4. 成功判据

1. 新增用例在 **backend 合并后** 0 issue；当前 stub 下的失败**全部**可归因到 §1 的 5 个预期失败点。
2. 既有 276 + 161 条 **0 issue**（不改任何既有断言）。
3. 用一份临时参考实现（仅 `ReadDeepModel` 映射 + 两处 `cards(bookID:)` + `editCard` 保号）证明 25 条断言可满足，然后逐字节还原 stub。
4. `swift test --package-path Packages/ReadDeepCore --disable-sandbox` 的 `Test run with` 行作为证据贴进报告。

## 5. 风险 / 止损

- **on-disk 重开被锁**：若 `SQLITE_BUSY`/`database is locked`，先尝试显式释放 + 短暂重试；仍失败则记录为环境缺陷、把重开用例改为 `#expect` 前打印原因，并在报告单列，不静默跳过。
- **过度约束**：编辑时 bookID 必须保留属于 SPEC 字面要求；若 backend 认为不可行，由 lead 裁决，不在测试侧放宽。
- **越界**：不碰 `Sources/**`（除临时参考实现，测后逐字节还原）、`ios/**`、`Package.swift`、既有测试文件。

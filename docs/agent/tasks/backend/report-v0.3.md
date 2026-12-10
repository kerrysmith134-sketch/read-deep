# backend report v0.3 — 卡片与书的关联（bookID 持久化）

日期：2026-12-10 · 分支 `backend` · 工作区 `.agents/worktrees/backend`
契约：[SPEC-v0.3.md](../../../../SPEC-v0.3.md) §1 / §3 / §6 · 前置：SPEC-v0.1 §3.9、SPEC-v0.2

## 交付

| 文件 | 内容 |
|---|---|
| `Sources/ReadDeepCore/Persistence/ReadDeepModel.swift` | `snapshot` 读回 `bookID`；`apply` 条件写入；文件头 **MIGRATION RULE**（只许新增 optional 属性）+ `bookID` 属性就地注释 |
| `Sources/ReadDeepCore/Persistence/Stores.swift` | `ReadDeepStore.cards(bookID:)` 按书过滤（predicate 追加 `AND bookID == %@`）；`editCard` 继承原书；`InMemoryCardRepository` 的 `cards(bookID:)` / `saveDraft` / `editCard` 三条同语义 |
| `Tests/ReadDeepCoreBackendTests/CardBookFixtures.swift` | 三个 bookID + 卡片构造器（新增） |
| `Tests/ReadDeepCoreBackendTests/ReadDeepStoreBookAssociationTests.swift` | 7 个用例：草稿 → 确认 → 编辑 → 版本 → 删除 → on-disk 重开（新增） |
| `Tests/ReadDeepCoreBackendTests/InMemoryCardBookAssociationTests.swift` | 6 个用例：与 Core Data 逐条对齐（新增） |

不改 public 签名；`Contracts.swift` / `Transport.swift` / `AI/**` / `Package.swift` / `ios/**` 零改动。

## bookID 在三处的处理

**1) 模型（`ReadDeepThoughtCard`）**
`bookID` 列自 v0.1 起就在（`@NSManaged var bookID: String?`，模型里 `optionalString("bookID")`），
只是**从未被赋值**——写入全走默认 nil。本轮把它接上，并且**不改列类型**：

```swift
/// UUID string of the owning book; optional because rows written before the
/// card/book association existed have no value (see MIGRATION RULE above:
/// the type is frozen, the UUID conversion lives in `snapshot`/`apply`).
@NSManaged var bookID: String?
```

文件头补了迁移约束（SPEC §3.5）：

```swift
// MIGRATION RULE — a store file is created on the first launch and SQLite only
// gets Core Data's *lightweight* migration. That migration can add attributes;
// it cannot drop them, rename them, make an optional attribute required, or
// change an attribute's type. So, for this model:
//   * ONLY ADD NEW OPTIONAL ATTRIBUTES (or optional/new relationships).
//   * NEVER delete, rename, retype or tighten an existing property.
//   * NEVER add a uniqueness constraint (CloudKit does not support it either).
```

**为什么不改成 `UUID?`**：SPEC §3.1 字面写「UUID，optional」。但把已有 `String` 列改成
`.UUIDAttributeType` 就是「改旧字段类型」，与 §3.5 的「不删改字段」冲突，且 Core Data 轻量迁移
**不支持**类型变更——frontend 本轮正在写的 `readdeep.sqlite` 会直接打不开。故：列保持 `String?`
（存 UUID 字符串），UUID 语义在快照层完整，零 schema 变更、旧库可直开。若 lead 认为必须列级 UUID，
这是本轮唯一需要拍板的点（见「风险」）。

**2) 映射（写读双向）**

```swift
var snapshot: CardSnapshot {
    CardSnapshot(..., version: Int(version),
                 bookID: bookID.flatMap(UUID.init(uuidString:)))   // 读：非法/缺失 → nil
}

func apply(_ card: CardSnapshot) {
    ... five fields + version ...
    if let bookID = card.bookID { self.bookID = bookID.uuidString }  // 写：nil 不清空
}
```

- `saveDraft`：走 `apply`，草稿的 bookID 落库；重复保存不带书也不清空。
- `confirmDraft`：状态翻转，`bookID` 原样留在行上；v1 版本快照由 `card.snapshot` 序列化，自带 bookID。
- `editCard`：**两处**保留——① 行上 `apply` 不清空；② 若调用方只带五字段（`bookID == nil`），
  先用 `card.bookID` 补齐 `updated`，所以**新版本快照 JSON 与返回值都带书**：

```swift
var updated = content
updated.id = cardID
updated.version = nextVersion
if updated.bookID == nil {
    updated.bookID = card.bookID.flatMap(UUID.init(uuidString:))
}
card.apply(updated)
```

`CardVersion` 的 `snapshotJSON` 用合成 Codable，`bookID` 自动进出，无需改编码器。
In-memory 侧 `saveDraft` / `editCard` 用同样的两条规则（`draftsByID[card.id]?.card.bookID`、
`existing.bookID`）。

**3) 查询（两实现同语义）**

```swift
public func cards(bookID: UUID?) async throws -> [CardSnapshot] {
    var format = "status == %@ AND deletedAt == nil"
    var arguments: [Any] = [Self.confirmedStatus]
    if let bookID {
        format += " AND bookID == %@"
        arguments.append(bookID.uuidString)
    }
    // fetch(..., predicate: NSPredicate(format: format, argumentArray: arguments),
    //       sort: [NSSortDescriptor(key: "createdAt", ascending: false)])   ← 排序不变
}
```

- `nil` → 全部已确认未删卡（与旧行为逐字节一致，437 条旧测试无一改动）；
- 非 nil → 同一 fetch 加 `AND bookID == %@`，排序仍是 newest-first；
- 旧行 `bookID == nil` 只出现在 `cards(nil)`（用例 `legacy cards without a book stay out of book filters`）。
- In-memory 等价实现：`.filter { bookID == nil || $0.bookID == bookID }`，顺序仍是 `confirmedOrder.reversed()`。

## on-disk 证据

用例 `ReadDeepStoreBookAssociationTests/onDiskReopen`：临时目录建 `.onDisk(url:)` 库 → 存草稿（带书）→
确认 → 编辑成 v2 → 关闭 → **重开同一 URL** → 断言：

```
cards(nil)      == [card]                且 bookID == firstBookID、version == 2
cards(first)    == [card]
cards(second)   == []                    （没有卡的书；若列不存在，predicate 会直接抛 "no such column"）
versions(of:)   == 2 条，两条 snapshot.bookID 均为 firstBookID，
                   judgment 依次为 ["判断", "落盘后的判断"]
```

过滤断言在重开后的库上执行并通过，即证明 `bookID` 列**物理存在且值随文件持久化**（Core Data
遇到未知列会在 fetch 时抛异常，不会静默返回空）。旧库无需迁移：该列本就在 v0.1 模型里。

## 测试证据（真实输出）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 276 tests in 22 suites passed after 0.029 seconds.
✔ Test run with 174 tests in 22 suites passed after 0.027 seconds.
$ grep -c '✘' /tmp/backend3-test-v03.log
0
```

- 450 = 旧 437 + 新 13，**0 failure**（G1）。旧 437 一条没改：本轮的测试全在新文件里。
- 新 suite 单跑：`✔ Test run with 13 tests in 2 suites passed after 0.020 seconds.`
- 红→绿灵敏度：实现前同一批用例 `failed ... with 22 issues`（过滤恒全量、快照恒 nil、编辑丢归属），
  实现后全绿；断言里放了「一本没有任何卡的书」+ 集合比较，不是空转。

```bash
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **        # exit=0（G2）

$ grep -rn "try!\|fatalError" Packages/ReadDeepCore/Sources Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests
# (无匹配)

$ git diff --stat
 .../Persistence/ReadDeepModel.swift | 25 +++++++++++++++++-
 .../Persistence/Stores.swift        | 32 ++++++++++++++++++++----
 2 files changed, 50 insertions(+), 7 deletions(-)
```

冻结文件确认（G5）：`git status --short` 只有上述 2 个 Persistence 源文件 + 3 个新测试 + 本轮 3 篇 docs；
`Contracts.swift` / `Transport.swift` / `AI/**` / `Package.swift` / `ios/**` 无改动。Swift 6 编译通过。

## 风险与后续

- **列类型**：若坚持 `bookID` 为 `.UUIDAttributeType`，需在 store 对外发布前改；代价是已有 on-disk 库
  不能轻量迁移（需删除重来或写自定义迁移）。当前实现选「零迁移」。
- **编辑可换书**：`editCard` 若入参显式带了**另一本**书的 bookID，会采用入参（未拦截）。当前无调用方
  这么做；若产品要禁止跨书搬家，下一轮在 `editCard` 加校验并抛 `CoreError.invalidContext`。
- **历史脏行**：`bookID` 非 UUID 字符串 → 映射为 nil，按历史行处理，不崩、不进任何按书过滤。

## 变更文件清单

```
M Packages/ReadDeepCore/Sources/ReadDeepCore/Persistence/ReadDeepModel.swift
M Packages/ReadDeepCore/Sources/ReadDeepCore/Persistence/Stores.swift
A Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/CardBookFixtures.swift
A Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/ReadDeepStoreBookAssociationTests.swift
A Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/InMemoryCardBookAssociationTests.swift
A docs/agent/tasks/backend/plan-v0.3.md
A docs/agent/tasks/backend/progress-v0.3.md
A docs/agent/tasks/backend/report-v0.3.md
```

（`build/DerivedData`、`ios/ReadDeep.xcodeproj` 由 `verify.sh build` 生成，已被 .gitignore 忽略。）

## 建议 commit message

```
feat(core): persist the card's book through save, confirm and edit

Wire CardSnapshot.bookID into the storage layer. The ThoughtCard.bookID column
already existed but was never written, so every card read back as nil and
cards(bookID:) ignored its argument.

- snapshot reads the column back as UUID?; apply, saveDraft and editCard only
  overwrite it when the incoming card names a book, so a five-field editor
  cannot orphan a card; editCard backfills the id into the new version snapshot.
- cards(bookID:) narrows the existing newest-first fetch with an additional
  predicate; InMemoryCardRepository matches it.
- The column keeps its optional-String type (zero schema change): retyping to
  UUID would break the lightweight migration of stores created this round.
- Document the model's migration rule (additive optional attributes only).
- 13 new tests in ReadDeepCoreBackendTests: draft->confirm, filtering, edit
  version snapshots, legacy nil rows, deletion and on-disk reopen. 437 existing
  tests unchanged and green (450 total).
```

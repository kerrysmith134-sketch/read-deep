# backend plan v0.3 — 卡片与书的关联（bookID 持久化契约）

日期：2026-12-10 · 分支：`backend` · 工作区：`.agents/worktrees/backend`
契约：[SPEC-v0.3.md](../../../../SPEC-v0.3.md) §1 / §3 / §6 · 前置：SPEC-v0.1 §3.9、SPEC-v0.2

## 目标（可验收）

`CardSnapshot.bookID` 已由 lead 落到 main（`Contracts.swift`，public 签名冻结）。本轮只做
**持久化层的接线**，让 bookID 真的能存下去、读回来、按书过滤：

1. `ReadDeepThoughtCard` 持久化 `bookID`（UUID，optional；CloudKit 兼容，不加唯一约束）。
2. 映射与写入路径保留 bookID：`snapshot`、`apply`、`saveDraft`、`confirmDraft`、`editCard`
   （新版本快照也保留）。
3. `ReadDeepStore.cards(bookID:)`：`nil` → 全部已确认未删卡；非 nil → 该书的卡；排序不变（newest-first）。
4. `InMemoryCardRepository.cards(bookID:)` 行为一致。
5. 自有测试（`Tests/ReadDeepCoreBackendTests/`）：往返、过滤、草稿→确认、编辑版本快照、on-disk 重开。
6. 在模型文件写明迁移约束：只允许新增 optional 字段。

不改 public 签名；不改 `Contracts.swift` / `Transport.swift` / `AI/**` / `Package.swift` / `ios/**`。

## 现状与根因

读 `Persistence/ReadDeepModel.swift` + `Persistence/Stores.swift`（HEAD `ab614fb`）：

| 位置 | 现状 | 后果 |
|---|---|---|
| `ReadDeepThoughtCard.bookID` | **已存在**，`@NSManaged var bookID: String?`，模型里已是 `optionalString("bookID")` | 列已存在，不需要 schema 变更；但**从没被赋值**，全是 nil |
| `ReadDeepThoughtCard.snapshot` | 构造 `CardSnapshot` 时不传 `bookID`（走默认 nil） | 读回来丢书 |
| `ReadDeepThoughtCard.apply` | 不写 `bookID` | 写入路径丢书 |
| `ReadDeepStore.cards(bookID:)` | 参数完全被忽略，注释写明「cannot be honoured yet」 | 按书过滤永远是全量 |
| `InMemoryCardRepository.cards(bookID:)` | 同样忽略参数 | 两个实现都不满足契约 |

根因一句话：字段躺在 DB 里，但**映射层没接**，所以写入是 nil、读出是 nil、过滤是空转。

## 选项与取舍

| 决策点 | 选项 | 取舍 | 选择 |
|---|---|---|---|
| 存储类型 | A 把 `bookID` 属性改成 `UUID?`（`.UUIDAttributeType`） / B 保持已有 `String?` 列存 UUID 字符串，映射层转 `UUID?` | A 属**改旧字段类型**：Core Data 轻量迁移不支持类型变更，已有 on-disk 库（frontend 本轮就在写）会打不开；且违反 §3.5「不删改字段」。B 零 schema 变更，UUID 语义在快照层完整 | **B** |
| 过滤位置 | A 内存里 `filter` / B `NSPredicate` | A 把整表拉回再筛，O(n) 且浪费 SQLite；B 走 SQL、与排序同一条 fetch | **B**（`InMemory` 侧必然 A） |
| 编辑时 bookID 为 nil | A 照抄 nil（清空归属） / B 新内容有值则用新值，无值则保留原值 | A `editCard` 的调用方通常只改五字段，传 nil 会把书归属抹掉，属数据丢失；B 幂等、向后兼容 | **B** |
| 版本快照 | A 只存五字段 / B 存含 bookID 的完整 `CardSnapshot` | 现有实现已 `JSONEncoder` 存整卡；CodingKeys 合成后自动带 `bookID` | **B**（无需改编码，只要 `updated.bookID` 先补齐） |
| 迁移约束写法 | 文件头注释 + `bookID` 属性处就地注释 | 让下一个改模型的人第一眼看到 | **采用** |

## 计划步骤（TDD：先红后绿）

1. **Red**：新增 `Tests/ReadDeepCoreBackendTests/CardBookAssociationTests.swift`
   - `ReadDeepStore`：草稿带 bookID → `drafts()` 可见；确认后 `cards(bookID: X)` 命中、
     `cards(bookID: Y)` 为空、`cards(nil)` 全量；`saveDraft` 二次写入（nil bookID）不清空归属；
     `editCard` 返回卡与两个版本快照都保留 bookID；旧卡（bookID nil）不出现在任何按书过滤里；
     on-disk 重开后 bookID/version/版本快照仍在。
   - `InMemoryCardRepository`：同一组语义逐条对齐（往返、过滤、编辑版本、nil 不清空）。
   - 先跑，预期红：Core Data 侧 `snapshot` 恒 nil、过滤恒全量；InMemory 侧过滤恒全量。
2. **Green**：
   - `ReadDeepModel.swift`：`snapshot` 传 `bookID: bookID.flatMap(UUID.init(uuidString:))`；
     `apply` 仅在入参非 nil 时覆盖；文件头 + 属性处写迁移约束。
   - `Stores.swift`：`cards(bookID:)` 按参数追加 `AND bookID == %@`；`editCard` 补 `updated.bookID`
     兜底；`InMemoryCardRepository.cards(bookID:)` 加同一过滤；`editCard` 同样的兜底。
3. **Verify**：`swift test --package-path Packages/ReadDeepCore --disable-sandbox`
   （旧 437 全绿 + 新增）→ `bash scripts/verify.sh build` → `try!`/`fatalError` grep → `git status`。
4. **Review**：自审 diff；确认 `Contracts.swift` / `Transport.swift` / `Package.swift` / `ios/**` 未动；
   写 `progress-v0.3.md` / `report-v0.3.md`。不 commit/push。

## 成功判据（引用验收门）

- **G1** `swift test` 全绿：437 旧 + 新增，0 failure（SPEC §6）。
- **G2** `bash scripts/verify.sh build` → `** BUILD SUCCEEDED **`。
- **G5** `Contracts.swift` / `Transport.swift` / `Package.swift` / `ios/**` 无新改动。
- **硬性** Swift 6；无 `try!` / `fatalError`；public 签名零变更。
- 行为判据：`cards(nil)` 与 `cards(bookID:)` 的并集/交集关系有断言，不再靠注释解释。

## 风险

- on-disk 库是 frontend 本轮新建的；本方案零 schema 变更，旧库可直接打开。
- `bookID` 若写成非法 UUID 字符串（历史脏行）→ 映射为 nil，按「历史行」处理，不崩。
- 与 `tests` agent（`Tests/ReadDeepCoreTests`）不重叠：各自只加自己套件的文件。

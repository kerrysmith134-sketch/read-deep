# backend progress v0.3 — 卡片与书的关联（bookID 持久化）

分支 `backend` · 工作区 `.agents/worktrees/backend` · 2026-12-10

## 阶段记录

| 阶段 | 动作 | 结果 |
|---|---|---|
| Plan | 读 SPEC-v0.3 §1/§3/§6、`Contracts.swift` 的 `CardSnapshot.bookID`、`ReadDeepModel.swift`、`Stores.swift`、上一轮 plan/report | `plan-v0.3.md` 落盘；发现 `ReadDeepThoughtCard.bookID` 列**已存在**（`String?`），缺的是映射与过滤 |
| Baseline | `swift test` | 双方 target 全绿：`161 tests in 20 suites`（Backend）+ 另一 target 276 → 基线 437，与 lead 口径一致 |
| Build (red) | 先写 13 个用例（两个 suite：Core Data / In-memory） | 红：`13 tests in 2 suites failed ... with 22 issues`，全部是 bookID 断言（过滤恒全量、快照恒 nil、`editCard` 丢归属） |
| Build (green) | `ReadDeepModel`：`snapshot` 读 bookID、`apply` 条件写；`ReadDeepStore.cards(bookID:)` 加 `AND bookID == %@`；`editCard` 补 nil 继承；`InMemoryCardRepository` 三处对齐 | 定向跑：`13 tests in 2 suites passed` |
| Verify | 全量 `swift test` → `276` + `174` = **450**（437 + 13），0 failure；`scripts/verify.sh build` → `** BUILD SUCCEEDED **`；`grep try!/fatalError` 无匹配 | 见 report |
| Review | 自审 diff：源码 2 文件 `+50 / −7`；测试拆成按实现分界的 3 文件（fixtures / Core Data / In-memory），单文件 ≤163 行；`Contracts.swift`/`Transport.swift`/`AI/**`/`Package.swift`/`ios/**` 零改动 | 无回退 |

## 关键取舍（详 plan-v0.3.md）

1. **存储仍是 `String?`，不改成 `UUID?` 列**：该列自 v0.1 模型就在，改类型属「改旧字段」，与 §3.5
   「只允许新增 optional 属性」直接冲突，且 Core Data 轻量迁移不支持类型变更——frontend 本轮新建的
   on-disk 库会打不开。UUID ↔ String 的转换放在 `snapshot` / `apply`。
2. **nil 不覆盖已有归属**：`apply` / `saveDraft` / `editCard` 三处都只在入参非 nil 时写 bookID，
   所以只带五字段的编辑器不会把卡从书里摘出去。
3. **过滤下沉到 predicate**：`cards(bookID:)` 用同一条 fetch 追加 `AND bookID == %@`，排序不变；
   In-memory 用等价 `filter`。

## 红→绿证据（灵敏度）

```
# 实现前
✘ Test "confirmation keeps the book and books filter confirmed cards" recorded an issue ... :86:9
✘ Suite "Backend/ReadDeepStore book association" failed after 0.020 seconds with 14 issues.
✘ Suite "Backend/InMemoryCardRepository book association" failed after 0.003 seconds with 8 issues.
✘ Test run with 13 tests in 2 suites failed after 0.020 seconds with 22 issues.

# 实现后
✔ Test run with 13 tests in 2 suites passed after 0.020 seconds.
```

断言不是空转：过滤断言里放了「一本没有任何卡的书」（`absentBookID`），全量断言用集合比较，
旧行（bookID nil）单独一条用例证明它只出现在 `cards(nil)`。

## 阻塞 / 风险

- 无阻塞。
- 与 SPEC 字面的唯一偏差：§3.1 写「`bookID`（UUID，optional）」，落地为「存储 `String?`（UUID 字符串）
  + 快照 `UUID?`」。原因见上；若 lead 坚持列类型为 UUID，需趁 store 未对外发布时改，并同步接受
  on-disk 库不兼容（本报告 §风险 已写明）。
- 未 commit/push（按分工由 lead 统一处理）。

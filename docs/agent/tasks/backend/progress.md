# backend progress

## 2026-12-10 18:0x — 开工

- 已加载 `mimo-code-workflow`；已进入 worktree `.agents/worktrees/backend`（分支 `backend`）。
- 已读：SPEC-v0.1 §1–§3、MEMORY、ADR-0001、Contracts.swift、Engine.swift、Stores.swift、
  docs/04 §4、docs/01 §4.1–4.7/§3.7/§9.2、question-bank.yaml schema、scripts/verify.sh。
- 基线：`swift test` 通过（2 条 scaffold）。
- 发现契约内部冲突 2 处（genre `math` vs `mathematics`；`count(for:)` 是否含 `any`），已报 lead。

## 2026-12-10 18:1x–18:2x — P0 TDD

逐组件先写失败测试再实现（每个组件跑一次 `swift test`）：

- [x] StageMachine（9 tests）
- [x] Guardrails（20 tests；8 类违规、stop 时只查 3 类）
- [x] ContextBuilder（10 tests；6/3/3 上限、goal 首行 120）
- [x] PromptAssembler（14 tests；六段顺序、候选 ≤5、CryptoKit SHA-256、确定性）
- [x] SSEParser + LLMHTTPErrorMapper（9 tests）
- [x] CoachMoveLibrary（11 tests；110 条、过滤/排序/limit）
- [x] CoachService（14 tests；流式拼接、围栏/花括号提取、一次重生成、`uni_example` 兜底）
- [x] CardDraftValidator（14 tests；五字段规范顺序、来源校验、contentHash）
- [x] SearchRanker（11 tests；5 档、hotScore/title、归一化）
- [x] 六个 InMemory 双（17 tests；2 本上限、CardVersion 不可变、软删、props 白名单）

## 2026-12-10 18:2x — P1 Core Data

- [x] `ReadDeepModel.swift`：代码构造 NSManagedObjectModel，8 实体 + 反向关系 + sortIndex。
- [x] `ReadDeepStore`：`.inMemory`（NSInMemoryStoreType）/ `.onDisk`（SQLite），
      Shelf/Session/Card/CoachNote 全实现；版本链、软删、2 本上限。
- [x] `ReadDeepStoreTests`（8 tests，含 on-disk 重开）。临时目录 + defer 清理。

## 裁决记录（lead）

1. `SSEParser.event` 允许只改函数体（Contracts.swift 例外）。
2. 数学 genre 由 main 生成器归一化，backend 不再加别名；本地旧资产下数学测试自动跳过。
3. `count(for:)` 保持 35（专属 15 + any 20）。
4. review versionID 不可观测，不改契约，报告注明。
5. 沙箱禁止 git 写操作 → 不 commit，由 lead 代提交。

## 最终验证

```bash
swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 143 tests in 17 suites passed after 0.040 seconds.

bash scripts/verify.sh build
** BUILD SUCCEEDED **
```

- `grep -rn "STUB\|notImplemented"` 仅剩冻结 `CoreError.notImplemented` 枚举 case（零调用）。
- `ios/ReadDeep.xcodeproj/project.pbxproj` 构建后已还原，`ios/**` 无改动。
- 未 push / 未 merge / 未 rebase / 未碰其他 worktree。

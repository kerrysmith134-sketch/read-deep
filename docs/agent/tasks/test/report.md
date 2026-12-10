# test report — ReadDeep 核心权威测试套件

> 分支 `tests`（worktree `.agents/worktrees/tests`），基线 `2a7dc24`（main，backend/frontend 尚未合并）。
> 唯一验收依据：`SPEC-v0.1.md` §3 行为契约、§5 测试范围、§6 验收门。
> 未修改 `Sources/**`、`Contracts.swift`、`Package.swift`、`ios/project.yml`、`ios/ReadDeep/**`。

## 交付

### 测试套件（Swift Testing，macOS，无网络 / 无 Key / 无 XCTest）

| 文件 | `@Test` | 覆盖 |
|---|---|---|
| `StageMachineTests.swift` | 13 | 全 36 对转移真值表（测试侧独立实现 §3.1 规则）、前进/后退/收束/越界、`resolve` 合法与非法全组合 |
| `GuardrailsTests.swift` | 36 | 8 类违规逐条、`stop=true` 豁免内容检查但保留 3 项结构检查、details 同长同序、去重、`isSingleQuestion` |
| `ContextBuilderTests.swift` | 19 | goal 首行 + 120 Character 截断、6 轮/3 卡/3 偏好上限、enabled 过滤、无书名字段（Mirror） |
| `PromptAssemblerTests.swift` | 17 | 六段顺序、profile 短标签、候选 ≤5 与不补造、SHA-256 64 位小写且等于 text 摘要、确定性、JSON 键、Guard 四条 |
| `SSEParserTests.swift` | 13 | data/data无空格/[DONE]/空载荷/注释/event/id/retry/未知前缀/trim/无状态 |
| `LLMHTTPErrorMapperTests.swift` | 8 | 401/402/429/5xx、2xx/4xx/600/0/-1 → nil |
| `CoachMoveLibraryTests.swift` | 18 | 110 条、id 唯一、6×15、候选过滤与独立 oracle 全 profile×stage 对齐、limit、any/orient 永不入选 |
| `CoachServiceTests.swift` | 19 | mock `LLMClient`（actor + AsyncThrowingStream）：正常、```json 围栏、prose 包裹、usage 忽略、多问号重生成、坏 JSON 重生成、两次违规兜底逐字断言、非法 stage 重生成、stop 一次返回、空候选 `invalidContext`、流错误透传、空流 |
| `CardDraftValidatorTests.swift` | 17 | 五字段规范顺序、文本不改写、empty/no_source/invalid_source/duplicate、dropped 与 reasons 一一对应、contentHash 形状/稳定/五字段敏感 |
| `SearchRankerTests.swift` | 20 | 空查询 hotScore、5 档优先级、拼音/首字母、标点/空白/大小写归一化、同档 hot→标题、去重、排除、limit |
| `InMemoryRepositoryTests.swift` | 28 | shelf 幂等/默认 wantToRead/2 本在读上限/释放名额/软删；session 往返；card 草案与确认分离、v1、编辑 v+1 且 parent 正确、旧版不可变、并发两版保留、review、软删；notes；analytics 白名单/64 截断/写入顺序 |
| `CoachAssetsTests.swift` | 7 | 110 条、6×15+any20、id 唯一、stage ∈ 六阶+any/orient、move 非空、重复解码稳定 |
| `CoreDataStoreTests.swift` | 5 | P1：`try? await ReadDeepStore(mode:)` 为 nil 时直接 return；实现后测 Book/Shelf/Turn/Card 往返与 2 本上限 |
| `TestSupport.swift` | — | 共享夹具 + 测试侧 SPEC 规则实现（转移表、多问规则、SHA-256） |
| `ScaffoldTests.swift` | 2 | 既有占位，保留未改 |

合计 **224 个 `@Test`**（目标 ≥70）。`ios/ReadDeepTests`、`ios/ReadDeepUITests` 保持原最小占位，未新增（PTY 被禁，不可运行）。

### 文档

- `docs/agent/tasks/test/plan.md`：Plan 输入、方案取舍、影响面、停止条件。
- `docs/agent/tasks/test/matrix.md`：组件 × 正常/边界/对抗矩阵。
- 本文件。

## 证据

```bash
$ swift build --package-path Packages/ReadDeepCore --disable-sandbox
Build complete! (6.96s)

$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✘ Test run with 224 tests in 19 suites failed after 0.035 seconds with 306 issues.
```

- 测试运行 **0.035s**，整套（含编译）远低于 30s 预算；无网络、无真实 Key。
- 306 条 issue 分类：**271 条 `Expectation failed`（真实断言失败）+ 34 条 `Caught error: .notImplemented(...)`（stub 直接抛错，被测函数未执行到断言）+ 1 条显式 `Issue.record`（六段标题缺失）**。
- **0 个 crash / 0 个编译错误 / 0 个超时**；所有失败均来自 stub 行为，不是环境或测试自身问题。
- 失败均可在 `Engine.swift` / `Stores.swift` 的 STUB 处解释（见下表）；`Scaffold`（2）与 `ReadDeepStore (P1)`（5，按设计跳过）通过。

### 按组件的当前结果（stub 基线）

| 组件 | @Test | 通过 | 失败 | 预期失败根因 |
|---|---|---|---|---|
| StageMachine | 13 | 5 | 8 | `canTransition` 恒 false、`resolve` 恒 current；失败的正是"应该为真"的转移与合法 resolve |
| Guardrails | 36 | 14 | 22 | `inspect` 恒空报告、`isSingleQuestion` 恒 true；8 类违规全不触发 |
| ContextBuilder | 19 | 5 | 14 | `build` 返回空上下文（goal/turns/cards/notes 全丢） |
| PromptAssembler | 17 | 3 | 14 | `render` 返回空 text / 空 sha |
| SSEParser | 13 | 0 | 13 | `event` 恒 `.json("")` |
| LLMHTTPErrorMapper | 8 | 3 | 5 | `map` 恒 nil |
| CoachMoveLibrary | 18 | 11 | 7 | `builtIn()` 空库、`count` 0、`candidates` 空（部分"should be empty"负断言因此暂时为绿） |
| CoachService | 19 | 0 | 19 | `respond` 直接 `throw notImplemented` |
| CardDraftValidator | 17 | 2 | 15 | `validate` 空结果、`contentHash` "" |
| SearchRanker | 20 | 4 | 16 | `rank` 恒 [] |
| InMemory 仓库 + Analytics | 28 | 1 | 27 | 全部方法 stub |
| CoachAssets | 7 | 6 | 1 | **非 stub**：资产 genre 用 `math`，契约 `GenreProfile.mathematics` 为 `mathematics`（main 已修正生成器，合并后转绿；见裁决记录） |
| CoreDataStore（P1） | 5 | 5（跳过） | 0 | 未实现，按 §3.12 条件跳过 |
| Scaffold | 2 | 2 | 0 | 既有占位 |
| MockLLMClient（测试替身自检） | 2 | 2 | 0 | 不依赖被测实现，已实证 mock 能吐事件/记录请求/透传错误 |

> 说明：stub 下若干**负向断言**（如"非法转移不通过""多问号不触发"）暂时为绿，属预期；每个组件都另有正向断言为红，因此合并后不会漏检。

## 契约裁决与观察（lead 已裁决）

> **裁决记录（lead，2026-12-10）**：以下 1–3 已裁决；测试保持现状，不改断言、不接受别名。
>
> 1. **`math` vs `mathematics`（已在 main 修正）**：lead 已把生成器里的 `genre: math` 改为
>    `mathematics` 并重新生成资产（110 = 6×15 + any20）。合并 origin/main 后
>    `CoachAssetsTests."genre distribution ..."` 与 `CoachMoveLibraryTests."every genre has 15 moves"`
>    应转绿；测试**不**改断言、**不**接受 `math` 别名。
> 2. **`review` 的 versionID**：不改冻结契约；保持"可调用、不改卡片版本"的断言，并记录
>    "versionID 绑定不可观测"。
> 3. **播种语义、`candidates` limit、`contentHash` 范围、排序**：按测试当前处理（不臆测未定义行为）。
> 4. **`count(for:)` 口径（SPEC 裁决，2026-12-10）**：`count(for:)` 按字面公式含通用 `any`，
>    内置库每个 profile = 15 + 20 = **35**；「6×15 分布」只由 `CoachAssetsTests` 断言。
>    `CoachMoveLibraryTests` 中该断言已改为 `== 35`（仅此一处，其余断言未动）。

### 裁决前提交的原始观察（归档）

1. **`math` vs `mathematics`（阻塞 G1，非 backend 代码 bug，需 lead 裁决）**
   - `GenreProfile.mathematics.rawValue == "mathematics"`，但 `CoachMoveAssets.json` 中数学 15 条的 `genre == "math"`。
   - 按 SPEC §3.6 字面实现（`move.genre == profile.genre.rawValue`）：
     - `CoachMoveLibraryTests."every genre has 15 moves"` 对 `.mathematics` 会得 0（其余 5 个 profile 得 15）；
     - `CoachAssetsTests."genre distribution ..."` 报 `expected 15 mathematics, got 0`；
     - 数学 profile 的候选集永远为空 → 产品上"数学"读法不可用。
   - 该问题已由 lead 在 main 修正生成器并重新生成资产；见上方裁决记录。

2. **`review` 的 `versionID` 绑定不可观测（已裁决：不改契约）**：`CardRepository.review(cardID:versionID:stance:note:)` 无任何读取接口。测试只断言"传合法 versionID 不崩且不改卡片版本"；"绑定"本身在 v0.1 冻结契约下无法验证，记录在此，不新增读取接口。

3. **`InMemoryShelfRepository(books:)` 的播种语义未在 §3.11 逐字定义**：测试只断言"传入 2 本 → `entries()` 2 条且 id 一致"，不断言初始 `status`；若 backend 另有语义（例如默认全部 `.reading`），该断言仍成立。

4. **`candidates(for:stage:limit:)` 的硬上限**：`Engine.swift` 注释写"Returns at most 5"，SPEC §3.6 写"返回前 limit 条"。测试只使用不会产生分歧的取值（内置库单阶段可用数 ≤5；自定义库 limit=10 时可用数为 5），未强制"limit>5 必须返回 >5"。

5. **`contentHash` 只覆盖五字段**：测试断言 id/title/version 不同不影响 hash、五字段任一变化（含尾随空格）即变化——依据 §3.7"对五字段按规范顺序 JSON 编码"。

6. **`drafts()`/`cards()` 的 "newest first"** 仅出现在 `Contracts.swift` 注释，SPEC §3.11 未定义时间排序；测试不断言顺序，避免无依据失败。

## 合并后复跑

```bash
cd /Users/kerrychu/read-together/.agents/worktrees/tests   # test worktree（合并后）
swift build --package-path Packages/ReadDeepCore --disable-sandbox
swift test  --package-path Packages/ReadDeepCore --disable-sandbox 2>&1 | tail -40
```

期望：`swift test` 全绿（G1，0 failure）。合并 main 后在 `.agents/worktrees/tests` 执行
`git merge origin/main`（main 已含生成器修正与重新生成的资产）；若 `.git` 只读导致 merge
失败，回报 lead 由主工作区代跑 merge，不绕过。若上述两条 `mathematics` 断言仍红，说明合并
未带上重新生成的资产，回报 lead——测试保持原断言，不改、不加别名。

定位单个组件：

```bash
swift test --package-path Packages/ReadDeepCore --disable-sandbox --filter Guardrails
swift test --package-path Packages/ReadDeepCore --disable-sandbox --filter CoachService
```

## 合并后复跑结果与测试修正复核（2026-12-10）

worktree 已 fast-forward 到 main（`fb85c80`，含 backend 实现、前端 App、测试修正 `8165473`）。
两个 test target 全绿：

```text
✔ Test run with 224 tests in 19 suites passed after 0.025 seconds.   # ReadDeepCoreTests（本套件）
✔ Test run with 141 tests in 16 suites passed after 0.024 seconds.   # ReadDeepCoreBackendTests
```

- 0 failure、0 crash、0 实际 skip（日志里的 "skipped" 均为测试名称）；总耗时 0.05s。
- 合并前 stub 基线的 161 条预期失败已全部转绿；`ReadDeepStore (P1)` 5 条现在**真实执行**
  （不再早退跳过），仍通过。
- `CoachAssetsTests` 数学分布转绿（资产已为 `mathematics` 15 条，110 = 6×15 + any20）；
  `CoachMoveLibraryTests.count(for:)` 按裁决断言 35（15 + any 20）并通过。

### 对 lead 合并时 3 处测试修正的独立复核（`git show 8165473`）

| 修正 | 结论 | 理由 |
|---|---|---|
| `TestSupport.specTransitionAllowed` 增加 rule 0（`from == .internalize` 时只有 self） | **同意** | SPEC §3.1 已补 rule 0；原 oracle 的 rule 4 会把 `internalize→transfer` 判为合法，与本套件 `internalizeCannotLeave`（断言 5 条出边全非法）自相矛盾。加上 rule 0 后真值表更严格（5 条出边由"期望真"变"期望假"），不是放宽。 |
| `StageMachineTests` 后退列表移除 `(.internalize, .transfer)` | **同意** | 是 rule 0 的必然结果；该转移仍被真值表与 `internalizeCannotLeave` 两处断言为非法，覆盖率未降。 |
| `CardDraftValidatorTests` 3 个 fixture 由 computed 改 stored | **同意** | 原 computed 每次访问重跑 `makeTurn`，`sessionTurns` 与 payload `sourceTurnIDs` 的 UUID 永不相等，正确实现也会被判 `invalid_source`。改为存储属性只是修测试身份，断言一字未改。 |

结论：3 处均未削弱断言；第 1、2 处是 SPEC 补充后的必要一致性修正，第 3 处是测试自身缺陷。

### 假绿抽查

- 各组件均有正向断言托底（真值表、110 条资产、oracle 候选对比、兜底文案、2 本上限等），
  单纯"返回空/恒 false"的实现无法通过，未发现组件级假绿。
- 仅记录两处**描述性瑕疵**（非断言问题，暂不改）：
  1. `CoachMoveLibraryTests` 测试名仍为 "every genre has 15 moves" 但断言为 35（按裁决只改了第 73 行）。
  2. `PromptAssemblerTests."the prompt never mentions book metadata keys"` 只查 4 个 token，属弱负向断言，
     由六段/上限/候选等正向测试承担主要强度。

## 已知缺口 / 风险

- `ios/ReadDeepTests`、`ios/ReadDeepUITests` 仍不可运行（PTY 被禁），未写 UI 验收测试，符合 SPEC §5。
- P1 Core Data 未实现：`CoreDataStoreTests` 当前全部早退通过；实现后自动生效，不需要改测试。
- 测试断言来自 SPEC，不与 backend 实现对齐；若 backend 认为某条断言与 SPEC 冲突，以 SPEC 为准并回报 lead，而不是改测试。
- 负向断言（"不应触发"）在 stub 下暂时为绿，属测试矩阵的正常现象；正向对偶断言同时存在。

## 给 lead 的验收建议

1. 先看 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/` 是否只动了 `Tests/**`（`git status` 已确认：全部为新增未跟踪文件）。
2. 合并 backend 后先跑 `swift test`：`CoachAssetsTests` 与 `CoachMoveLibraryTests` 的 `mathematics` 断言在 main 已修正生成器/资产后应转绿；若仍红，说明合并未带上重新生成的资产，回报 lead，不要改测试或加别名。
3. 抽查 `CoachServiceTests` 的兜底断言是否逐字匹配 §3.5 第 7 步（`uni_example` /「我听到你说的了。」/「你能举一个具体的例子吗？」）。
4. `CoreDataStoreTests` 的 5 条在 P1 未做时应显示通过（早退），不要误判为已实现。

## 变更文件清单

```text
docs/agent/tasks/test/plan.md
docs/agent/tasks/test/matrix.md
docs/agent/tasks/test/report.md
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/TestSupport.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/StageMachineTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/GuardrailsTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/ContextBuilderTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/PromptAssemblerTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/SSEParserTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/LLMHTTPErrorMapperTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CoachMoveLibraryTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CoachServiceTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CardDraftValidatorTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/SearchRankerTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/InMemoryRepositoryTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CoachAssetsTests.swift
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/CoreDataStoreTests.swift
```

## 建议 commit message（按主题拆 3 个，或合并为 1 个）

```text
test(core): add stage machine, guardrails, context, prompt and SSE contract suites

test(core): add coach service, move library, card draft and search ranker suites

test(core): add in-memory repository, analytics, asset integrity and P1 CoreData suites
```


## 复跑与复核（2026-12-10 18:40，main fb85c80）

- `swift test`：ReadDeepCoreTests 224 / ReadDeepCoreBackendTests 141，全绿，0 failure，总耗时 0.05s。
- 3 处合并期测试修正复核：**全部同意**（rule 0 更严格；移除 internalize→transfer 由真值表与 internalizeCannotLeave 双重覆盖；
  CardDraft fixture 改存储属性是修测试自身 UUID 缺陷，断言未动）。
- 假绿抽查：无组件级假绿；数学分布 15、`count(for:) == 35` 生效；`ReadDeepStore` 5 条已真实执行。
- `Contracts.swift` 改动：lead 已在 SPEC §1 与 G5 显式授权（仅 `SSEParser.event` 函数体，签名不变），非违规。

# backend report

## 交付

ReadDeepCore 全部 P0 行为 + P1 Core Data 存储：

| 组件 | 位置 |
|---|---|
| `StageMachine` / `Guardrails` / `ContextBuilder` / `PromptAssembler` / `CoachService` / `CoachMoveLibrary` / `CardDraftValidator` / `SearchRanker` / `LLMHTTPErrorMapper` | `Sources/ReadDeepCore/Engine.swift` |
| `SSEParser.event`（仅函数体，见例外） | `Sources/ReadDeepCore/Contracts.swift` |
| 六个 `InMemory*`（Shelf/Session/Card/CoachNote/Analytics） | `Sources/ReadDeepCore/Persistence/Stores.swift` |
| P1：`ReadDeepStore`（Core Data，`.inMemory` / `.onDisk`） | 同上 + `Persistence/ReadDeepModel.swift` |
| SHA-256 小写 hex | `Support/Hashing.swift` |
| coach-v1 人格/禁问句/护栏文案 | `Prompts/CoachPrompt.swift` |
| 自有 TDD 套件（14 文件，143 tests） | `Tests/ReadDeepCoreTests/Backend/` |

P0 十项全部实现；P1 已实现（不是 stub）。

## 证据

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 143 tests in 17 suites passed after 0.040 seconds.

$ bash scripts/verify.sh build
** BUILD SUCCEEDED **

$ grep -rn "STUB\|notImplemented" Packages/ReadDeepCore/Sources
Packages/ReadDeepCore/Sources/ReadDeepCore/Contracts.swift:17:    case notImplemented(String)

$ grep -rn "fatalError\|try!\|print(" Packages/ReadDeepCore/Sources
（空）
```

- `verify.sh build` 会由 xcodegen 重写 `ios/ReadDeep.xcodeproj/project.pbxproj`（仓库里该文件原本被跟踪）；
  构建后已用 `git show HEAD:...` 还原，`git status` 中 `ios/**` 无改动。
- `notImplemented` 仅剩冻结 `Contracts.swift` 里的 `CoreError` 枚举 case，**零调用点**；
  G4 因此无法完全为空，已在「已知例外」说明。
- on-disk 测试使用 `FileManager.default.temporaryDirectory`（系统临时目录），
  测试结束用 `defer` 删除 `.sqlite/-wal/-shm`，不写工作区外常驻文件。

## 关键决策

1. **`internalize` 是终点**：SPEC §3.1 括注「`internalize` 不能回到任何阶段，除自身」优先于第 4 条
   公式；`truthTable` 测试同时按该语义断言。
2. **`count(for:)` = 35**（lead 已裁决：专属 15 + 通用 any 20），与 `candidates` 的可用口径一致；
   6×15 分布由资产测试负责。
3. **不再做 math 别名**（lead 已在 main 归一化资产）。本地资产仍是旧版（`genre: "math"`），
   因此 `mathematicsCandidates` 在旧资产下自动跳过；合并 main 新资产后该测试会真正执行。
4. **`cards(bookID:)` 的 bookID 过滤不可实现**：`CardSnapshot` 无 bookID，`saveDraft` 也不接收；
   两个实现都返回全部已确认卡，代码注释已写明，避免静默丢卡。
5. **`InMemoryShelfRepository(books:)` 解释为「预置书架」**：按传入顺序生成 `.wantToRead` 条目。
6. **未知 entry**：`setStatus` 抛 `ShelfError.entryNotFound`；`remove` / 未知 session 的 append 宽容处理。
7. `Guardrails` 的多问判定按 SPEC 的「协调词 + ≥2 个疑问词（去重）」；`\d` 用 `[0-9]`
   （`String.range(of:options:.regularExpression)` 会把「第十二页」误判为页码，已改用 NSRegularExpression）。
8. `multipleQuestions` / `emptyQuestion` 等 5 项在 `stop == true` 时跳过；3 项结构检查始终执行。
9. Prompt 六段固定顺序、候选 ≤5、卡 ≤3、偏好 ≤3、goal 首行 120 字符；sha 为 UTF-8 SHA-256 小写 hex。
10. `CoachService`：delta 拼接 → 去 ``` 围栏 → 首 `{` 到末 `}` → decode → 护栏 → 一次修正
    （追加 `\n[Correction]\n上一次输出不对：…。只输出合法 JSON。`）→ `uni_example` 安全兜底。
11. P1 存储：代码构造 8 实体（Book/ShelfEntry/ReadingSession/Turn/ThoughtCard/CardVersion/
    ReviewEvent/CoachNote），关系均 optional + 反向，to-many 用 `sortIndex` 排序；
    CardVersion 只追加、`editCard` 生成 parent 链；软删用 `deletedAt`；2 本在读上限在 `add/setStatus` 校验。
12. 未新增 `OpenAICompatibleClient`：不在冻结契约内，前端 Demo 用 App target 的 `DemoCoachLLM`；
    真实流式客户端留待后续里程碑（SSE 解析/错误映射已就绪，接入成本很低）。

## 已知例外与缺口

- **Contracts.swift 例外（lead 已授权 B）**：只改 `SSEParser.event(from:)` 函数体（+12/−1 行），
  签名/类型/注释未动。G5 需按 lead 更新的口径检查。
- **G4 非空一项**：`CoreError.notImplemented` 是冻结枚举 case，无法删除；没有生产代码调用它。
- **review 的 versionID 不可观测**：协议无读取入口；自有测试只验证可调用且不改变卡片版本。
- **数学候选本地跳过**：旧资产 `genre: "math"`，合并 main 新资产后自动执行。
- **on-disk 测试**：系统临时目录 + defer 清理（非工作区外常驻写入）。
- **Guardrails 多问启发式**：「什么」是「为什么」的子串，协调词场景可能重复计数；
  SPEC 本就定义为启发式，语义单问由 120 评测保证。
- **无法 git commit**：本会话沙箱只允许写 `.agents/worktrees/backend`，`.git/worktrees/backend`、
  `.git/objects`、`.git/refs` 只读且无法提权；所有改动留在 backend worktree，由 lead 代提交。

## 给 lead 的验收建议

- 重点看 `Engine.swift` 的 `Guardrails.inspect`、`PromptAssembler.render`、`CoachService.respond`
  三段（契约语义最密集）。
- `Persistence/Stores.swift` 的六个 InMemory 双（前端直接依赖）与 `ReadDeepStore` 的
  CardVersion/软删/2 本上限。
- `Persistence/ReadDeepModel.swift` 的实体/关系是否与 PRD §9.2 的 v0.1 子集一致（未做 CloudKit）。
- `Contracts.swift` 的 diff 应只有 `SSEParser.event` 函数体。
- 合并 main 新资产后复跑 `swift test`，确认 `mathematicsCandidates` 从跳过变为真实通过。

## 变更文件清单

修改：
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Contracts.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Engine.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Persistence/Stores.swift`

新增：
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Persistence/ReadDeepModel.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Prompts/CoachPrompt.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/Support/Hashing.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/TestFixtures.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/MockLLM.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/StageMachineTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/GuardrailsTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/ContextBuilderTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/PromptAssemblerTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/SSEParserTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/CoachMoveLibraryTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/CoachServiceTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/CardDraftValidatorTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/SearchRankerTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/InMemoryRepositoriesTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/Backend/ReadDeepStoreTests.swift`
- `docs/agent/tasks/backend/plan.md`
- `docs/agent/tasks/backend/progress.md`
- `docs/agent/tasks/backend/report.md`

## 建议 commit message

1. `feat(core): implement stage machine, guardrails and context builder`
2. `feat(core): render deterministic coach-v1 prompts`
3. `feat(core): add SSE parsing, move library and coach pipeline`
4. `feat(core): validate card drafts and rank catalog search`
5. `feat(core): add in-memory repositories and whitelisted analytics`
6. `feat(core): implement Core Data ReadDeepStore with programmatic model`
7. `test(core): cover backend engine with Swift Testing suite`
8. `docs(agent): record backend plan, progress and report`

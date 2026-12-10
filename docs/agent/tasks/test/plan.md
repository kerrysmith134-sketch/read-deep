# test agent plan — ReadDeep 核心测试套件

> 分支 `tests`（worktree `.agents/worktrees/tests`），只改
> `Packages/ReadDeepCore/Tests/**`、`ios/ReadDeepTests/**`、`ios/ReadDeepUITests/**`。
> 唯一真相：`SPEC-v0.1.md` §3 / §5 / §6。不读 backend 实现反推断言。

## 1. 根因 / 目标

backend（`feat/backend`）正在把 `Engine.swift`、`Persistence/Stores.swift` 的 STUB 换成真实实现。
在它合并前，`swift test` 会大面积失败——这是**预期**。测试的职责是把 SPEC §3 的每一条行为
固化成可执行断言，让合并时任何偏离契约的实现立刻变红，并把失败按组件归类给 backend。

成功标准：测试套件可在 macOS 上确定性运行（无网络、无真实 Key、无 XCTest、<30s），
`@Test` 数量 ≥70，每个组件独立文件；stub 下失败全部是真实断言失败（不是编译/环境问题）。

## 2. 现状（Plan 输入）

| 项 | 事实 |
|---|---|
| Core 包 | `swift-tools 6.0`，Swift 6 语言模式，零依赖，`platforms macOS 14 / iOS 18` |
| 实现状态 | `Engine.swift` / `Stores.swift` 全 STUB；`Contracts.swift` 冻结且已完整 |
| 生成资产 | `Generated/CoachMoves.generated.swift` 内嵌 110 条 JSON（`CoachMoveAssets.json`） |
| 现有测试 | `Tests/ReadDeepCoreTests/ScaffoldTests.swift` 2 条占位（保留） |
| 环境 | `swift test` 必须 `--disable-sandbox`；XCTest/XCUITest 不可运行（PTY 被禁） |
| 工具链 | Swift 6.4.2（arm64 macOS） |

**已知契约/数据不一致（Plan 阶段发现，需 lead 裁决）**：

- `GenreProfile.mathematics.rawValue == "mathematics"`，但 `CoachMoveAssets.json` 里数学招式的
  `genre` 字段是 `"math"`（15 条）。SPEC §3.6 规定 `count(for:)` / 候选过滤按
  `move.genre == profile.genre.rawValue` 比较，因此按字面实现时数学 profile 会匹配 0 条，
  与「6 个 profile 各 15」冲突。测试按 SPEC 断言 `count(for: .mathematics) == 15`，
  失败即暴露该数据/契约不一致。修法二选一（属 lead/backend 权限）：资产改 `"mathematics"`，
  或 `builtIn()` 解码时归一化 `math → mathematics`。测试不迁就任一方。

## 3. 方案选项与取舍

| 选项 | 说明 | 取舍 |
|---|---|---|
| A. 每题一个 `@Test`，按组件分文件 | 失败信息定位到组件/场景，报告可直接映射 backend 缺陷 | **选 A**：粒度合适，224 个测试，整套 0.04s |
| B. 每组件一个 `@Test` 循环全部断言 | 文件少 | 一条失败会掩盖后续断言，报告无法定位 |
| C. 依赖真实 LLM 的集成测试 | 更"真" | 违反 §5（无网络/Key）与确定性，排除 |

mock `LLMClient` 用 `actor` + `AsyncThrowingStream`（`nonisolated func stream` 起 Task 消费
actor 内的脚本化响应），记录每次 `ChatRequest` 供断言；不引入第三方依赖。

## 4. 影响面 / 交付文件

```
Packages/ReadDeepCore/Tests/ReadDeepCoreTests/
  TestSupport.swift              # 共享构造器（turn/card/move/output/context、spec 真值表、SHA-256）
  StageMachineTests.swift
  GuardrailsTests.swift
  ContextBuilderTests.swift
  PromptAssemblerTests.swift
  SSEParserTests.swift
  LLMHTTPErrorMapperTests.swift
  CoachMoveLibraryTests.swift
  CoachServiceTests.swift
  CardDraftValidatorTests.swift
  SearchRankerTests.swift
  InMemoryRepositoryTests.swift
  CoachAssetsTests.swift
  CoreDataStoreTests.swift      # P1，未实现则直接 return（不算失败）
docs/agent/tasks/test/{plan.md,matrix.md,report.md}
```

不动：`Sources/**`、`Contracts.swift`、`Package.swift`、`ios/project.yml`、`ios/ReadDeep/**`。
`ios/ReadDeepTests` 与 `ios/ReadDeepUITests` 保留现有最小占位，不新增（PTY 被禁，不可运行）。

## 5. 执行步骤（Build → Verify）

1. 写 `TestSupport.swift` + 组件测试文件（Red：对 stub 全红）。
2. `swift build --package-path Packages/ReadDeepCore --disable-sandbox` 确保只编译通过、
   断言失败而非编译失败。
3. `swift test ... --disable-sandbox` 全量跑，记录通过/失败计数；逐条确认失败来自断言
   （`Expectation failed`）而非编译/运行时崩溃。
4. 按组件把预期失败分类写进 `report.md`，附合并后复跑命令。
5. 改动留在 worktree（沙箱下 `.git` 只读）；由 lead 在主工作区代提交，不 push / 不 merge / 不碰其他 worktree。

## 6. 停止条件 / 可逆性

- 停止：≥70 `@Test`、每组件有文件、`swift build` 通过、`swift test` 输出可归类且失败均为断言失败。
- 反向证据：任何失败若是「测试自身编译错误 / 环境错误 / 断言写错」，先修测试；
  若是实现偏离 SPEC，保留断言并在 report 里列为 backend 缺陷。
- 可逆：全部改动集中在 `Tests/**` 与 `docs/agent/tasks/test/**`，`git revert` 单 commit 即可。

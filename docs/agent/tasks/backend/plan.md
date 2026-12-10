# backend plan — ReadDeepCore 领域引擎

日期：2026-12-10 · 分支：`backend` · 工作区：`.agents/worktrees/backend`

## 目标（可验收）

按 `SPEC-v0.1.md` §3 实现 Core 领域引擎全部 P0 行为，先红后绿：

1. `StageMachine`（§3.1）
2. `Guardrails`（§3.2）
3. `ContextBuilder`（§3.3）
4. `PromptAssembler`（§3.4）
5. `SSEParser` + `LLMHTTPErrorMapper`（§3.9/§3.10）
6. `CoachMoveLibrary`（§3.6）
7. `CoachService.respond`（§3.5）
8. `CardDraftValidator`（§3.7）
9. `SearchRanker`（§3.8）
10. 五个 `InMemory*` 仓库 + `InMemoryAnalytics`（§3.11）
11. P1：`ReadDeepStore`（§3.12，代码构造 `NSManagedObjectModel`）

## 根因与现状

- `Engine.swift`、`Persistence/Stores.swift` 全部是 `STUB`：StageMachine 恒 false、
  Guardrails 恒干净、Assembler 输出空文本、CoachService 直接 `notImplemented`。
- 因此 App 只能跑 Demo 假数据，无法走真实阶段机 / 护栏 / Prompt / 解析 / 仓库；
  验收 G1/G4 均无法通过。
- `Contracts.swift`（942 行）已冻结，实现必须精确落进现有签名，不得改契约。

## 选项与取舍

| 选项 | 做法 | 取舍 |
|---|---|---|
| A | 全部写在 `Engine.swift` / `Stores.swift` | 文件膨胀到 1000+ 行，review 困难 |
| B | 公共类型留在原文件，私有算法拆到 `Support/`，P1 拆 `Persistence/ReadDeepModel.swift` | 签名位置不变、diff 可读、职责清晰 |

**选择 B。** 另加 `Prompts/CoachPrompt.swift` 存放 profile 禁问句等纯数据，
`AI/OpenAICompatibleClient.swift`（P1 之后，时间允许）复用 SSE/错误映射。

## 契约内部冲突（按 SPEC 字面实现，并在 report 标注）

1. **genre 别名**：题库 JSON 用 `genre: "math"`，而 `GenreProfile.mathematics.rawValue == "mathematics"`。
   若逐字 `move.genre == profile.genre.rawValue`，数学 profile 候选恒为 0、`count` 为 20，
   与「6 个 profile 各 15」矛盾。实现：匹配时把 `math` 归一为 `mathematics`。
2. **`count(for:)` 口径**：SPEC 公式含 `genre == "any"`，即包含通用招；
   字面实现返回 15+20=35，括注「各 15」按题库构成理解。按字面（35）实现并标注。

## 成功标准（自检门）

```bash
swift test --package-path Packages/ReadDeepCore --disable-sandbox   # 0 failure
grep -rn "STUB\|notImplemented" Packages/ReadDeepCore/Sources       # 空
bash scripts/verify.sh build                                        # App 可编译
```

外加：无 `fatalError`/`try!`/强制解包（常量 URL 除外）；无 `print`；不 import UIKit/SwiftUI；
不依赖 `Bundle.module`；`Contracts.swift`/`Package.swift`/`ios/**` 不变。

## 受影响文件

- 改：`Sources/ReadDeepCore/Engine.swift`、`Sources/ReadDeepCore/Persistence/Stores.swift`
- 增：`Sources/ReadDeepCore/Support/*.swift`、`Sources/ReadDeepCore/Prompts/CoachPrompt.swift`、
  `Sources/ReadDeepCore/Persistence/ReadDeepModel.swift`（P1）、
  `Sources/ReadDeepCore/AI/OpenAICompatibleClient.swift`（时间允许）
- 测试：`Tests/ReadDeepCoreTests/Backend/*.swift`（自有 TDD 套件）

## 执行顺序

Plan → Build（每个组件：失败测试 → 实现 → 全绿）→ Verify（三命令）→ Self-review（读 diff）→ report。

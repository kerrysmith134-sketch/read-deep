# frontend plan v0.2 — 把 App 接到真 Core

> 分支 `frontend`，worktree `.agents/worktrees/frontend`。
> 依据：SPEC-v0.2 §3/§5、SPEC-v0.1 §2（环境坑）、第一轮 plan.md。

## 1. 现状（读代码确认）

- Core 运行时已就绪：`CoachService`（真 Prompt / 真护栏 / 真重生成 / 真兜底）、
  `CoachMoveLibrary.builtIn()`（110 条）、`ContextBuilder`（App 手攒 context，未调用它）、
  `StageMachine`、`SearchRanker`、`InMemory*` 仓库全部是真实现。
- App 仍在用 Demo：`AppContainer.coach = DemoCoachService()`（`AppContainer.swift:148`），
  候选来自 `DemoMoveLibrary()`（`:483`），搜索走 `DemoCatalog.search` 自写排序，
  Key 只存在内存 `apiKey`。
- `AI/{OpenAICompatibleClient,KeychainAPIKeyStore,URLSessionTransport}.swift` 仍是 backend 的
  stub（抛 `notImplemented`）。本轮 App 只接线、不实现，合并后自动可用。

## 2. 真实接线点（必须改）

| 位置 | 现状 | 目标 |
|---|---|---|
| `AppContainer.swift:148` | `DemoCoachService()` | `CoachService(llm:model:)`，llm 为 `DemoCoachClient()`（演示）或 `OpenAICompatibleClient`（BYOK） |
| `AppContainer.swift:483` | `DemoMoveLibrary()` | `CoachMoveLibrary.builtIn()` |
| `AppContainer.sendTurn` | 吃 `StreamingCoach.progress` | `coach.respond(context:candidates:)` → 拿到 `CoachTurnResult` → 逐字展示 → 落 Turn |
| `AppContainer.completeCoachTurn` | 直接 `output.stage` | `StageMachine.resolve(current:proposed:)` |
| `DemoCatalog.search` | 自写 tier 排序 | `SearchRanker().rank(_:query:limit:)` |
| `AppContainer.saveKey` | 纯内存 | `KeychainAPIKeyStore(service: "com.readdeep.llm.dev")`，失败回退内存 + 提示 |

## 3. 三个设计决策（关键，需在报告中交代）

### 3.1 阶段推进：候选招式取「下一阶」

`CoachMoveLibrary.candidates(for:stage:)` 只返回 `move.stage == stage` 的招式，且
`uni_*` 通用招式的 `stage == "any"`，被该过滤器排除。若候选取当前阶，模型输出
`stage == 当前阶`，`StageMachine.resolve` 永远不推进，会话主链路就演示不出「阶段胶囊推进」。

做法：`context.stage` 仍是当前阶（prompt 的 `[Methodology] 当前阶段`、护栏
`.illegalStageTransition` 都用它），候选招式取**下一个有候选的阶**（前进 1 步优先，其次 2 步，
两者都是 `canTransition` 允许的）。这样 `CoachOutput.stage` 落在合法目标阶，
`resolve(current:proposed:)` 必然接受。

为什么不是简单 `DemoPacing.next`：招式库分布有洞——`practical` 没有 `clarify` 招式，
`science` 没有 `clarify`，`mathematics` 没有 `challenge`。跨到空阶会得到
`CoachService throws invalidContext("no candidates")`。因此按阶顺序找**第一个非空**候选阶
（≤2 步）。

### 3.2 profile.subgenre 传 nil

招式库的 `subgenre` 是英文方法标签（`fiction/poetry/drama/any`），catalog 的 `subgenre`
是中文题材标签（`当代小说/社会学/…`），两套不同源。把中文标签传进 `ProfileContext.subgenre`
会让 `candidates` 的 subgenre 过滤器把该题材的招式全部滤掉（如 literature + 当代小说 → 0 条）。
本轮给 coach 的 profile 只带 `genre`，`subgenre` 置 nil（= 不按子类型收窄）。
书本自己的 subgenre 仍在书详情/章节标题里显示，不受影响。这是**已知集成缺口**，
建议下一轮由 lead 统一 catalog 与招式库的标签域（Core 的过滤器不动）。

### 3.3 流式展示：基于 `CoachTurnResult` 的打字机

`CoachService.respond` 是一次性返回（内部自己吃流、要重生成、要护栏），没有中间事件。
SPEC-v0.2 §3 允许「基于返回结果做打字机效果，但数据必须来自 `CoachTurnResult`」。
因此 `sendTurn` = 真 `respond` → 把 `acknowledgment + question` 逐字写进 `streamingText`
（10ms/2 字；`reduceMotion` 时直接整段）→ 落 Turn。`DemoCoachClient` 仍以
30–60ms 分块吐 JSON 字节，让 LLM 层的流式是真的（等 key 换成真 provider 时无需改 UI）。

### 3.4 Demo / BYOK 切换

- 无 Key（本分支 Keychain 是 stub，保存必失败）→ `CoachService(llm: DemoCoachClient())`。
- `saveKey` 时先 `KeychainAPIKeyStore.save`；**成功**才算 BYOK 可用，`rebuildCoach()` 换成
  `CoachService(llm: OpenAICompatibleClient(baseURL: provider.baseURL, apiKey:, transport: URLSessionTransport()))`。
- 失败 → Key 只留内存并标记「仅本次运行有效（内存）」，coach 仍是 Demo（否则会打到 stub
  的 `OpenAICompatibleClient` 让会话报错）。backend 落地后同一段代码自动切真。

## 4. 选项与取舍

| 选项 | 取舍 |
|---|---|
| A. 保留 `StreamingCoach`，包一层假 stream | 假进度与真结果不同源，易漂移；**否决** |
| B. `respond` 后打字机（选） | 数据唯一来源是 `CoachTurnResult`，与 SPEC v0.2 §3 一致 |
| C. 改 Core 让 `candidates` 含 `any` 阶 | 改冻结的 Core 语义；**否决** |

## 5. 成功标准

1. `bash scripts/verify.sh build` → `BUILD SUCCEEDED`。
2. `bash scripts/verify.sh ui` → 安装启动，`build/screens/launch.png` 非空白。
3. `-screen session` 启动后发一轮：真 `CoachService` 返回、逐字出现、Turn 落库、
   阶段胶囊从 `retell` 前进一阶；`build/screens/session.png` 与 `session-stream-done.png` 目检通过。
4. `-screen settings`：Key 状态文案正确（Keychain 或回退提示）、只显示后 4 位；目检通过。
5. `grep -rn DemoCoachService ios/ReadDeep` 只在 `#Preview` / Demo 文件自身出现。
6. `CoachService`/`CoachMoveLibrary.builtIn`/`SearchRanker`/`OpenAICompatibleClient`/
   `KeychainAPIKeyStore` 在 App 代码里都有真实调用点（grep 证据入报告）。
7. 不改 `Packages/**`、`project.yml`、`Contracts.swift`、`Transport.swift`；无 `fatalError`、
   无强制解包、无打印 Key、无启动联网。

## 6. 文件清单（计划）

新增：
- `ios/ReadDeep/Demo/DemoCoachClient.swift`（`LLMClient`，合法 JSON + 30–60ms 分块 + 读真 prompt）
- `ios/ReadDeep/Demo/DemoCoachScript.swift`（从 DemoCoachLLM 拆出的文案/招式逻辑，供新 client 用）
- `ios/ReadDeep/App/CoachWiring.swift`（Demo/BYOK 选择与 `rebuildCoach`，保持 AppContainer 可读）

修改：
- `AppContainer.swift`（coach 注入、真候选、打字机、StageMachine、Key 走 Keychain、搜索接线）
- `DemoCatalog.swift`（`SearchRanker`）
- `SettingsView.swift`（Key 状态文案 / 提示）
- `DemoCoachService.swift`（降级为 `#Preview` 专用，不再进会话）

删除：无（`DemoCoachLLM.swift` 保留脚本；`DemoMoveLibrary` 若无人使用则移进 `#Preview` 文件）。

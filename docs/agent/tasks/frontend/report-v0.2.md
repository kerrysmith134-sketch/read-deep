# frontend report v0.2 — App 接到真 Core

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 计划 → [plan-v0.2.md](plan-v0.2.md)，过程 → [progress-v0.2.md](progress-v0.2.md)。
> **未 commit / 未 push**，改动全部留在工作区。

## 1. 交付（一句话）

会话主链路已从 `DemoCoachService` 换成真 `CoachService`（真 Prompt、真护栏、真 JSON 解析、
真重生成/兜底、真 110 条招式库、真 `ContextBuilder`、真 `StageMachine`）；书目搜索换成真
`SearchRanker`；BYOK Key 走 `KeychainAPIKeyStore(service: "com.readdeep.llm.dev")` 并有内存回退；
`DemoCoachService` 与 `DemoMoveLibrary`/`DemoPacing` 已**整体删除**（不是仅从主链路摘掉）。

## 2. 真实接线点（文件 + 行号）

| Core API | 调用点 | 说明 |
|---|---|---|
| `CoachService` | `ios/ReadDeep/App/AppContainer.swift:197-205` | `coach` 是计算属性，每次发送按 Key 状态返回 Demo 或 BYOK 两种 `CoachService` |
| `CoachMoveLibrary.builtIn()` | `AppContainer.swift:163`、`Demo/DemoCoachScript.swift:92` | 容器持有招式库；Demo 客户端用它查「候选 id → 阶段」（阶段查表） |
| `CoachMoveLibrary.candidates(for:stage:limit:)` | `AppContainer.swift:594/597/599` | `candidatePlan` 里取 1–2 步之后第一个非空阶的候选（≤5 条） |
| `CoachService.respond(context:candidates:)` | `AppContainer.swift:567` | 唯一一次调用，结果就是 UI 的全部文本来源 |
| `ContextBuilder()` + `.build(goal:profile:stage:turns:cards:notes:)` | `AppContainer.swift:165`、`657-665` | 最近 6 轮 / ≤3 卡 / ≤3 条 enabled 偏好 / goal 截断，全由 Core 决定 |
| `StageMachine()` + `.resolve(current:proposed:)` | `AppContainer.swift:164`、`637` | 模型给的 proposed 过阶段机校验后才落库、才更新胶囊 |
| `SearchRanker().rank(_:query:limit:)` | `Demo/DemoCatalog.swift:9/46-48` | `DemoCatalog.search` 现在就是一行 `ranker.rank`，本地 tier 排序已删 |
| `KeychainAPIKeyStore(service:)` | `AppContainer.swift:162` | `.save`/`.key`/`.removeKey` 在 `863`/`228`/`875`；失败只回退内存 |
| `OpenAICompatibleClient(baseURL:apiKey:transport:)` | `AppContainer.swift:190-194` | BYOK 分支，`transport: URLSessionTransport()`（见 §3） |
| `LLMClient`（Demo 实现） | `Demo/DemoCoachClient.swift:9-59` | 被注入 `CoachService(llm:model:)`，仍在 AppContainer 之外只做「模型那一层」 |
| `CoachTurnResult.usedSafeFallback` | `AppContainer.swift:652-654` | 兜底时给「模型这次没按格式回…」提示；`regenerated` 不额外打扰用户 |

辅助：`CoachOutput` 的展示文本统一走 `AppContainer.displayText(_:)`（`:625`），
打字机 `reveal(_:)`（`:605`）只决定出现节奏，不改内容。

### 一轮的完整时序（`sendTurn`，`AppContainer.swift:548-577`）

1. 追加 user Turn（仓库）→ 刷新 `sessionTurns`；
2. `buildContext` → `ContextBuilder.build`（goal / profile / **当前** stage / 最近 6 轮 / ≤3 卡 / ≤3 偏好）；
3. `candidatePlan(for:from:)` → `CoachMoveLibrary.candidates`（目标阶 = 1–2 步后第一个非空阶）；
4. `coach.respond(context:candidates:)` → 真 `CoachService`：PromptAssembler → `llm.stream`（Demo 客户端 30–60ms 分块吐 JSON）→ 解析 → Guardrails → 违规重生成一次 → 仍坏则安全兜底；
5. `reveal(result)` 把 `acknowledgment` + `question` 逐字写进 `streamingText`（2 字/12ms，`reduceMotion` 时整段）；
6. `completeCoachTurn`：`StageMachine.resolve` → 落 assistant Turn（带 stage）→ `advanceStage` → 更新 `sessionStage`（胶囊）；
7. `usedSafeFallback` 时补一句 toast；抛错时按 `CoreError`/`LLMError` 给下一步动作（`message(for:)`，`:670`）。

## 3. Demo 与真实的切换逻辑

```
keyStatus == .keychain 且 apiKey 非空
  → CoachService(llm: OpenAICompatibleClient(baseURL: provider.baseURL,
                                             apiKey: apiKey,
                                             transport: URLSessionTransport()),
                 model: modelName)          // 真网络，backend 落地后自动生效
否则
  → CoachService(llm: DemoCoachClient(), model: modelName)   // 零网络
```

- Key 状态的三种取值（`KeyStatus`，`AppContainer.swift:56-73`）：
  - `.missing` →「还没配置」
  - `.keychain` →「已保存（Keychain）」
  - `.memoryOnly` →「仅本次运行有效（内存）」
- `saveKey`（`:852-867`）：先 `keyStore.save`；成功 → `.keychain` + toast「Key 已保存（Keychain）」；
  Keychain 抛错（当前 stub 必抛）→ 只留内存 + `.memoryOnly` + toast「Keychain 现在不可用：Key 仅本次运行有效」。
- 只有 `.keychain` 才切 BYOK。这是有意的：**本分支 `OpenAICompatibleClient` 还是 stub**，
  若内存回退也切真 client，会话会立刻变成 `notImplemented` 报错，演示就断了；
  backend 合并后 `save` 成功即自动走真链路，UI 与 `AppContainer` 无需再改。
- 启动时 `loadStoredKey()`（`:226-234`）读取当前 provider 的 Key；Keychain 不可用则保持 Demo。
  切供应商时重新读取（`:843-847`），避免把 A 家的 Key 用在 B 家。
- Key 的展示：`maskedKey`（`:394`）只给「•••••••• 后4位」；写入路径没有 `UserDefaults`、
  没有 `print`、没有日志；启动路径没有网络请求（`bootstrap` 只读 Keychain + 装演示数据）。
- Onboarding 的 BYOK 文案（「记在本机（演示）」「只存在内存里」）与「已记在本机」状态同步改成
  Keychain 语义，并用 `keyStatus.isSaved` 取代本地 `@State savedKey`，避免「Keychain 写失败却显示已记」。

## 4. 验证证据（真实执行）

```text
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **            # 0 Swift warning（仅 appintents 元数据提示）

$ bash scripts/verify.sh ui
screenshot: .../build/screens/launch.png   # onboarding，非空白

$ bash scripts/verify.sh core        # 只为回归证据（Core 未改）
✔ Test run with 224 tests in 19 suites passed
✔ Test run with 141 tests in 16 suites passed

$ xcrun simctl launch <UDID> com.readdeep.app -screen session|sessionStream|settings
$ xcrun simctl io <UDID> screenshot ...
```

### 截图（均已用 `read_image` 目检）

| 文件 | 目检结论 |
|---|---|
| `build/screens/session.png` | 会话首屏：书「乡土中国·第 4 章」、本次发送范围「3 张旧卡 + 2 条偏好」、阶段胶囊「这一步 · 挑战」、七轮对话、输入区与反馈条都在，无空白/报错 |
| `build/screens/session-stream-done.png` | **走完一轮**：新 user 气泡（我表哥那次借钱…）之后出现真管线返回的 assistant 气泡（「你把它挪到自己身上了…」+「这件事，你会怎么用到自己身上？」），阶段胶囊已从 **挑战 → 迁移**，反馈条重新出现 |
| `build/screens/settings.png` | Key 行显示「仅本次运行有效（内存）」+ 掩码「•••••••• 0004」+ 按钮「已保存」，与当前 Keychain stub 的真实结果一致；其余设置项与 v0.1 一致 |
| `build/screens/launch.png` | 无 `-screen` 时正常进 onboarding |
| `build/screens/addBook.png` | 全部书目 sheet：空查询按热度（乡土中国 98 → 活着 96 → 三体 94 → 红楼梦 92 → 置身事内 90），即 `SearchRanker` 空查询分支 |

阶段推进不是脚本写死的：胶囊取的是
`StageMachine.resolve(current: .challenge, proposed: .transfer) == .transfer`。

## 5. 仍未接 Core / 已知缺口（建议下一轮处理）

1. **仓库层仍是 Demo**：Shelf/Session/Card/CoachNote 四个 `Demo*Repository` 未换成 Core
   `InMemory*`（SPEC v0.2 §3.5 允许「做不完不阻塞」）。会话数据因此仍按 App 的 Demo actor 存，
   接口已按 Core 协议，换实现即可。
2. **卡片草稿仍由 `DemoDraftBuilder` 生成**，未接 `CardDraftValidator`（本轮未要求）。
3. **Keychain / OpenAICompatibleClient 仍是 backend stub**：BYOK 分支代码真实存在且可编译，
   但本分支无法跑通真网络（截图里显示的是回退态，不是「已保存（Keychain）」）。
4. **`DemoCatalog` 仍是书目来源**（Core 没有书目仓库）。排序已真 `SearchRanker`；
   但 `SearchRanker` 不支持作者匹配，故搜索占位符从「书名、作者或拼音」改为「书名、拼音或首字母」。
5. **profile.subgenre 传 nil（集成缺口）**：招式库 `subgenre` 是英文方法标签
   （fiction/poetry/drama/any），catalog 用中文题材标签（当代小说/社会学/…）。把中文标签传进
   `ProfileContext.subgenre` 会触发 `candidates` 的 subgenre 过滤器，把该题材招式全滤掉
   （literature + 当代小说 → 0 条）。本轮 coach 只用 genre，书详情仍显示 subgenre。
   **建议 lead 统一两套标签域**（Core 过滤器不动）。
6. **招式库分布有洞**：`practical`/`science` 没有 `clarify` 招式、`mathematics` 没有 `challenge`
   招式，且 `uni_*` 通用招式 `stage == "any"` 被 `candidates` 的 `move.stage == stage` 过滤，
   进不了候选。App 侧用「取 1–2 步后第一个非空阶」绕过（仍是合法阶段跳转），
   表现为 `practical` 会从复述直接到推理。**建议下一轮把 `any` 阶通用招式纳入候选**。
7. **截图路由的 Key 态是复现态**：`-screen settings` 用
   `prepareSettingsScreenshot()`（`AppContainer.swift:180-188`）直接摆出
   「Keychain 不可用」的界面态，不向任何存储写 Key（避免 backend 合并后把演示 Key 写进
   模拟器钥匙串、让后续启动走真网络）。
8. `-screen session` 仍是「已聊到挑战阶」的种子会话（v0.1 行为），不是全新会话；
   新会话从复述阶开始，链路相同。

## 6. 硬性约束自检

- `git diff --stat -- Packages ios/project.yml` → **空**（Core、`project.yml` 未改）。
- `grep -rn "DemoCoachService" ios/ReadDeep` → **none**（服务已删除，未保留 Preview 版；
  原因：`SessionView`/`RootView` 的 `#Preview` 都走 `AppContainer(screenshot:)`，不需要它）。
- `grep -rn "fatalError|try!|as!" ios/ReadDeep` → none；`print(` → none；`UserDefaults` → none。
- `grep -rn "import ReadDeepCore" ios/ReadDeep` → none（同模块）。
- `grep -rn "OpenAICompatibleClient|CoachService|CoachMoveLibrary|SearchRanker|KeychainAPIKeyStore|ContextBuilder|StageMachine" ios/ReadDeep` → 全部有真实调用点（见 §2）。
- `accessibilityIdentifier` 共 62 处，v0.1 的会话/设置标识未改，新增 `settings.keyStatus`、
  `settings.keyMasked`。
- 未引入第三方依赖；启动路径无网络请求。

## 7. 变更文件清单

```text
M  ios/ReadDeep/App/AppContainer.swift            # coach 注入/候选/ContextBuilder/StageMachine/打字机/Keychain/错误文案
M  ios/ReadDeep/Demo/DemoCatalog.swift            # search → SearchRanker，删本地排序
M  ios/ReadDeep/Features/Settings/SettingsView.swift   # Key 三态文案、掩码标识、提示语
M  ios/ReadDeep/Features/Onboarding/OnboardingView.swift  # BYOK 文案与「已记在本机」状态改读 keyStatus
M  ios/ReadDeep/Features/AddBook/AddBookView.swift     # 搜索占位符（不再承诺作者搜索）
D  ios/ReadDeep/Demo/DemoCoachLLM.swift
D  ios/ReadDeep/Demo/DemoCoachService.swift       # Demo 教练与 DemoMoveLibrary/DemoPacing 整体移除
A  ios/ReadDeep/Demo/DemoCoachClient.swift        # LLMClient：合法 CoachOutput JSON，30–60ms 分块
A  ios/ReadDeep/Demo/DemoCoachScript.swift        # 读真 prompt 的 Demo 教练文案 + 招式→阶段查表
A  docs/agent/tasks/frontend/plan-v0.2.md
A  docs/agent/tasks/frontend/progress-v0.2.md
A  docs/agent/tasks/frontend/report-v0.2.md
```

统计：7 个已有文件变更（+245 / −491），4 个新文件（含本报告）。

## 8. 建议 commit message

```text
feat(ui): 会话接真 CoachService、搜索接 SearchRanker、BYOK Key 走 Keychain

- AppContainer: coach 改为 CoachService(llm:model:)，Demo 走 DemoCoachClient(BYOK 就绪后切 OpenAICompatibleClient)
- 会话: ContextBuilder 组装 L0 → CoachMoveLibrary.builtIn() 候选 → respond → 逐字展示 → StageMachine.resolve 推进
- 新增 DemoCoachClient/DemoCoachScript（合法 CoachOutput JSON，30–60ms 分块，读真 prompt）
- 删除 DemoCoachService/DemoCoachLLM/DemoMoveLibrary/DemoPacing，主链路不再有 Demo 服务
- DemoCatalog.search 改调 SearchRanker；空查询按热度
- Key 走 KeychainAPIKeyStore(com.readdeep.llm.dev)，失败回退内存并提示「仅本次运行有效」，仅显示后 4 位
- 截图: session / session-stream-done / settings 目检通过；build 0 warning；core 365 tests 绿
```

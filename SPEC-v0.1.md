# SPEC v0.1 — ReadDeep 垂直切片（并行开发契约）

> 状态：**冻结**（2026-12-10）。Owner：lead。
> 依据：[PRD v0.5.3](docs/01-PRD.md)、[架构 v0.2](docs/02-ARCHITECTURE.md)、[方法论 v0.2](docs/04-METHODOLOGY.md)、[类型化方法论](docs/05-GENRE-METHODOLOGY.md)。
> 本文件是三个子 agent 的唯一施工图。与本文冲突的旧文档以本文为准；需要改契约 → 停下来报告 lead。

---

## 0. 本轮目标

打通一条**可运行、可测试的竖直切片**：

```
Onboarding(BYOK) → 书架(≤2 本在读) → 加书/搜索 → 陪读会话(六阶+JSON 教练输出+流式)
→ 思考卡草稿/确认/版本 → 回看四态 → 设置(Key/导出/隐私)
```

核心逻辑（阶段机、上下文、Prompt、护栏、JSON 解析/重试/兜底、卡片校验、检索、仓库）放在
`ReadDeepCore`，用 Swift Testing 在 macOS 上跑；界面在 iOS App 里，用模拟器编译 + 真机级截图验证。

**不做**：CloudKit 真实同步、语音真机、周复盘、真实模型联网测试、App Store/TestFlight、公共库分析。
这些留到后续里程碑。

---

## 1. 所有权与工作区

| Agent | 分支 | worktree | 只能改 |
|---|---|---|---|
| backend | `backend` | `.agents/worktrees/backend` | `Packages/ReadDeepCore/Sources/**`、`scripts/generate_coach_assets.rb` 的调用（不改脚本本体） |
| frontend | `frontend` | `.agents/worktrees/frontend` | `ios/ReadDeep/**`（App/Features/DesignSystem/Resources） |
| test | `tests` | `.agents/worktrees/tests` | `Packages/ReadDeepCore/Tests/**`、`ios/ReadDeepTests/**`、`ios/ReadDeepUITests/**` |
| lead | `main` | 主工作区 | `ios/project.yml`、`Package.swift`、`Contracts.swift`、`SPEC-v0.1.md`、`docs/**`、`scripts/**`、合并与推送 |

**冻结文件（只读；唯一例外：backend 可替换 `SSEParser.event(from:)` 的函数体，签名不变——lead 已授权，G5 同步豁免）**

- `Packages/ReadDeepCore/Sources/ReadDeepCore/Contracts.swift`
- `ios/project.yml`、`Packages/ReadDeepCore/Package.swift`
- `docs/**`（除自己的 `docs/agent/tasks/<role>/**`）

Core 源码同时被 App target 直接编译（见 `ios/project.yml`），因此：

- Core **不得** `import UIKit/SwiftUI`，不得依赖 `Bundle.module`（App 内没有该 bundle）；
- Core 平台 = iOS 18 / macOS 14，Swift 6 严格并发；用 `actor` 或 `Sendable` 值类型；
- App target 的 Swift 语言版本是 5（`SWIFT_VERSION 5.0`），但同一份 Core 源码在包内以 Swift 6 编译——
  **以 `swift build` 通过为准**。

---

## 2. 环境事实（先读，能省两小时）

1. 文件沙箱 = workspace-write；**不要写工作区外**，不要改 `~/Library`。
2. SwiftPM 的嵌套 sandbox 被禁 → 所有 SwiftPM 命令必须加 `--disable-sandbox`。
3. Swift 宏插件宿主也要 sandbox → 编译含 `@State/@Observable/#expect` 的代码必须
   `-Xfrontend -disable-sandbox`。`ios/project.yml` 已全局设置，不要删。
4. SwiftPM 用户缓存不可写 → 忽略 `~/Library/...swiftpm ... not writable` 警告，正常。
5. **XCTest/XCUITest 跑不起来**（PTY 被禁：`out of pty devices`）。不要用 `xcodebuild test`
   作为验收；验收是 `swift test` + `xcodebuild build` + 模拟器启动截图。
6. Xcode DerivedData 不能写默认位置 → 统一 `-derivedDataPath <worktree>/build/DerivedData`。
7. 模拟器：`ReadDeep-17`，UDID `278C8585-8633-4061-B856-9F7CC235C5C0`（已 booted）。
   其他可用设备见 `xcrun simctl list devices available`。
8. 构建统一走 `ios/project.yml` + `xcodegen generate`；**不要提交 `ReadDeep.xcodeproj`**（已 ignore）。
9. 网络可用但很慢；不要引入第三方依赖（零依赖是本项目的硬约束）。

### 验证命令（在各自 worktree 根目录执行）

```bash
# Core 编译 + 测试（快，主力反馈）
swift build --package-path Packages/ReadDeepCore --disable-sandbox
swift test  --package-path Packages/ReadDeepCore --disable-sandbox

# iOS 编译（约 1–3 分钟）
cd ios && xcodegen generate
xcodebuild -project ReadDeep.xcodeproj -scheme ReadDeep \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ../build/DerivedData \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build

# 安装 + 启动 + 截图（frontend 自检用）
xcrun simctl install 278C8585-8633-4061-B856-9F7CC235C5C0 \
  build/DerivedData/Build/Products/Debug-iphonesimulator/ReadDeep.app
xcrun simctl launch 278C8585-8633-4061-B856-9F7CC235C5C0 com.readdeep.app
xcrun simctl io 278C8585-8633-4061-B856-9F7CC235C5C0 screenshot build/screens/launch.png
```

`scripts/verify.sh core|build|ui|all` 封装了上述命令。

---

## 3. 行为契约（backend 实现，test 断言）

除非特别说明，所有方法的**精确语义**如下。测试用这些规则当唯一真相。

### 3.1 `StageMachine`

六阶：`retell(0) → clarify(1) → reason(2) → challenge(3) → transfer(4) → internalize(5)`。

`canTransition(from:to:)` 为真当且仅当：

0. **`from == .internalize` 时，只有 `to == .internalize` 为真**（内化是终点）；或
1. `from == to`；或
2. `to == .internalize`（任何阶段可直接收束）；或
3. `to.order - from.order ∈ {1, 2}`（前进 1–2 步）；或
4. `from.order - to.order == 1`（后退 1 步）。

其他一律 false。

`resolve(current:proposed:)`：合法返回 `proposed`，非法返回 `current`。

### 3.2 `Guardrails.inspect`

输入 `CoachOutput`、`CoachContext`、`[CoachMove]`。按顺序检查，命中即追加到 `violations`
（同一项只加一次），并在 `details` 写一句人类可读的话（与 violations 等长、同序）：

| 违规 | 判定 |
|---|---|
| `.emptyQuestion` | `output.stop == false` 且 `question.trimmed.isEmpty` |
| `.multipleQuestions` | `output.stop == false` 且（`question` 中 `?`/`？` 计数 > 1，**或** 同时含协调词 `["并且","同时","以及","另外","还有","and","or"]` 之一 **和** ≥2 个疑问词 `["什么","为什么","怎么","如何","哪","是否","多少","吗"]`） |
| `.bannedPhrase` | 对 `question` + `acknowledgment` 做不区分大小写匹配：`作者认为`、`作者想表达`、`这一章`、`这一节`、`原文`、`你已经理解了`、`你已经正确理解`，或正则 `第\s*\d+\s*页` |
| `.profileMismatch` | `output.profile != context.profile.genre` |
| `.illegalStageTransition` | `!stageMachine.canTransition(from: context.stage, to: output.stage)` |
| `.moveNotInCandidates` | `candidates` 中不存在 `output.moveID` |
| `.missingAcknowledgment` | `output.stop == false` 且 `acknowledgment.trimmed.isEmpty` |
| `.questionTooLong` | `output.stop == false` 且 `question.count > 120` |

`stop == true` 时只检查 `.profileMismatch`、`.illegalStageTransition`、`.moveNotInCandidates`，
其余 5 项跳过（停止指令优先）。

`isSingleQuestion(_:)` = 非空且不含上述 `.multipleQuestions` 触发条件。

### 3.3 `ContextBuilder.build`

- `goal`：取第一行、trim；超过 120 个字符截断到 120（Character 计数）；全空 → `nil`。
- `recentTurns`：按传入顺序取**最后** `limits.recentTurns` 条（保持时间顺序）。
- `authorizedCards`：取前 `limits.authorizedCards` 张（保持传入顺序）。
- `coachNotes`：过滤 `enabled == true`，取前 `limits.coachNotes` 条。
- `stage`、`profile` 原样保留。
- **不得**引入任何书名/作者/ISBN/章节字段（类型上就没有；不要新增字段）。

### 3.4 `PromptAssembler.render`

输出 `PromptBundle(text:sha256:version:)`：

- 版本 `"coach-v1"`；`sha256` = `text` UTF-8 的 SHA-256，**小写十六进制 64 字符**（CryptoKit）。
- 确定性：相同输入两次调用 → 完全相同（含 sha）。
- `text` 必须**按顺序**包含六段标题：`[System]`、`[Profile]`、`[Methodology]`、`[Context]`、`[Task]`、`[Guard]`。
- `[Profile]` 段包含：`genre: <rawValue>`；若有 `subgenre`/`mode`/`secondaryLens` 各一行；
  禁止问法按 profile 写一句（可参考 docs/04 §4）。
- `[Methodology]` 段：`当前阶段：<rawValue>`；每个候选一行 `- <id>: <move>`；候选最多 **5** 条
  （取传入前 5 条），少于 3 条时照常输出（不补造）。
- `[Context]` 段：目标（有则输出）、最近轮次（`用户：` / `陪读：` 前缀，逐条）、授权旧卡
  （最多 3 张，只输出标题+判断）、陪读偏好（最多 3 条）。
- `[Task]` 段必须逐字包含 JSON 键：`"profile"`、`"stage"`、`"move_id"`、`"acknowledgment"`、
  `"question"`、`"stop"`。
- `[Guard]` 段包含：只问一个问题；不提书名/作者/章节/原文/页码；不替用户总结；用户说停立即停。
- 文本中不得出现 `Book.title` 等——builder 拿不到这些字段，不要为了"丰富上下文"去加。

### 3.5 `CoachService.respond`

1. `candidates.isEmpty` → `throw CoreError.invalidContext("no candidates")`。
2. `PromptAssembler.render` → `ChatRequest(model: model, messages: [.system(bundle.text)], jsonMode: true, maxTokens: 300)`。
3. 消费 `llm.stream(request)`：只拼接 `.delta(String)`；`.usage` 忽略；流错误原样抛出。
4. 解析 JSON：
   - 去掉 markdown 代码围栏（```json / ``` 行）；
   - 取第一个 `{` 到最后一个 `}` 的子串；
   - `JSONDecoder` 解析 `CoachOutput`；
   - 失败 → 视作"违规一次"（`invalidJSON` 计入重生成触发，不算 GuardrailViolation）。
5. `guardrails.inspect` 干净 → 返回（`regenerated=false`，`usedSafeFallback=false`）。
6. 有违规或 JSON 非法 → **重生成一次**：再调一次 `llm.stream`，Prompt 末尾追加
   `"\n[Correction]\n上一次输出不对：<违规列表或 JSON 错误>。只输出合法 JSON。"`。
7. 第二次仍不合法 → 安全兜底（`regenerated=true`，`usedSafeFallback=true`）：

   ```swift
   CoachOutput(profile: context.profile.genre,
               stage: context.stage,
               moveID: "uni_example",
               acknowledgment: "我听到你说的了。",
               question: "你能举一个具体的例子吗？",
               stop: false)
   ```

8. `CoachTurnResult.promptVersion = bundle.version`，`candidateMoveIDs = 传入 candidates 的 id（最多 5）`。
9. `output.stop == true` 时不做第 3–7 步的重生成逻辑之外的额外请求：第一次输出 stop 且通过检查即返回。

### 3.6 `CoachMoveLibrary`

- `builtIn()`：解码 `CoachMoveAssets.json`（110 条）。解码失败 → 空库（不 crash），但测试会断言 110。
  资产由 `scripts/generate_coach_assets.rb` 生成，数学的 `genre` 已在生成时由 `math` 归一化为 `mathematics`，
  实现侧只需与 `GenreProfile.rawValue` 直接比较，不要再加别名。
- `candidates(for:stage:limit:)` 过滤规则（全部满足）：
  - `move.stage == stage.rawValue`；
  - `move.genre == "any" || move.genre == profile.genre.rawValue`；
  - `profile.subgenre == nil` 或 `move.subgenre == nil || move.subgenre == "any" || move.subgenre == profile.subgenre`；
  - `profile.mode == nil` 或 `move.mode == nil || move.mode == "any" || move.mode == profile.mode!.rawValue`。
- 排序：先按 `stage`（枚举顺序），再按 `id` 字典序；返回前 `limit` 条。
- `count(for:)`：`genre == "any" || genre == 该 profile` 的条数（字面公式，含通用招式）：
  内置库每个 profile = 15 + 20 = **35**，`count(for: .literature) == 35`。"6×15 + any20" 的分布
  由资产测试负责，不要用 `count` 断言 15。

### 3.7 `CardDraftValidator`

`validate(draft:sessionTurns:)`：

- 按规范顺序 `expression, judgment, evidence, openQuestion, transfer` 输出 `accepted`；
- 丢弃：`text.trimmed.isEmpty`（reason `empty:<key>`）；`sourceTurnIDs` 为空
  （`no_source:<key>`）；任一 id 不在 `sessionTurns` 或该 turn 不是 `.user`
  （`invalid_source:<key>`）；同一 key 重复出现且已接受过（`duplicate:<key>`）；
- `dropped` 按输入顺序；`reasons` 与 dropped 一一对应；
- 不改写文本。

`contentHash(of:)`：对五字段按规范顺序 JSON 编码（键顺序固定、UTF-8、无多余空白）后 SHA-256，
小写 hex 64 位；相同内容 → 相同 hash，任一字段变化 → 不同 hash。

### 3.8 `SearchRanker.rank`

归一化：`lowercased()`，去掉所有空白与标点（`，。、·：:；;！!？?（）()【】[]《》<>""''""`）。

- 查询为空 → 按 `hotScore` 降序取前 `limit`；
- 每本书取最低档位：`0` 标题完全相等；`1` 标题前缀；`2` `pinyin` 前缀；`3` `pinyinInitials` 前缀；
  `4` 标题包含；都不命中 → 排除；
- 同档位按 `hotScore` 降序，再按标题升序；
- 返回前 `limit`。

### 3.9 `SSEParser.event(from:)`

- trim；空行或以 `:` 开头 → `nil`；
- `data:` 前缀（可带一个空格）→ 载荷 trim：
  - `[DONE]` → `.done`；空 → `nil`；否则 `.json(payload)`；
- `event:`/`id:`/`retry:` → `nil`。

### 3.10 `LLMHTTPErrorMapper.map(statusCode:)`

401 → `.unauthorized`；402 → `.insufficientBalance`；429 → `.rateLimited`；500…599 →
`.server(status:)`；其他 → `nil`。

### 3.11 内存仓库（backend 实现，frontend 直接用）

- `InMemoryShelfRepository(books:)`：
  - `add`：已在架上的同一 `book.id` → 返回已有条目（不重复）；
  - 新增为 `.reading` 时，若在读已 ≥2 → `throw ShelfError.activeReadingLimitReached(limit: 2)`；
  - 新书默认 `.wantToRead`；
  - `setStatus` 转 `.reading` 同样受 2 本限制；`remove` 删除。
- `InMemorySessionRepository`：`create` 返回 `SessionSnapshot`；`append` 追加并按插入顺序返回
  `turns`；`turnCount` 随 append 递增；`advanceStage` 改阶段；`finish` 置 `isFinished`。
- `InMemoryCardRepository`：`saveDraft` 存草稿；`drafts()` 返回未确认；`confirmDraft` 移入正式并
  生成 `CardVersion`（version=1，parent=nil）；`editCard` 生成新版本（version+1，parent=上一版，
  不可变快照），同一父版本可存在多个子版本（并发保留双方）；`cards()` 只返回已确认且未软删；
  `review` 记录 `versionID`；`deleteCard` 软删。
- `InMemoryCoachNoteRepository`：增删查。
- `InMemoryAnalytics`：只接受白名单 props 键
  `["error_code","model","latency_bucket","duration_bucket","outcome","provider","mode","reason","stage"]`；
  未知键丢弃；值截断到 64 字符；`all()` 按写入顺序返回。

### 3.12 Core Data（P1，尽力而为）

`ReadDeepStore` 用**代码构造** `NSManagedObjectModel`（不用 `.xcdatamodeld`，便于测试），
至少覆盖：`Book`、`ShelfEntry`、`ReadingSession`、`Turn`、`ThoughtCard`、`CardVersion`。
CloudKit 约束：属性 optional 或默认值、关系 optional 且有反向、无序关系用 `sortIndex`。
`mode: .inMemory` 用 `NSInMemoryStoreType`；`.onDisk(url:)` 用 SQLite。

若时间不够：允许保持 stub，但必须在 report 里明确写「P1 未做」，并保证 `swift test` 不因它失败
（测试用 `try?` 探测，未实现则跳过）。

---

## 4. 前端范围（frontend）

目标：模拟器里能完整走一遍，无网络、无 Key 也能演示（Demo 模式）。

必修：

1. **设计令牌**：从 `prototype/ios-v053/DesignSystem` 与 `docs/03-UI-UX.md` 移植到
   `ios/ReadDeep/DesignSystem`（纸/墨/赭、宋体标题、暗色模式、字体 NotoSerifCJK 已在 Resources/Fonts）。
2. **Onboarding**：3 屏（边界 / 数据与 AI / BYOK），可跳过；Provider 预设 + Base URL + Model + Key
   （Keychain 可先做协议实现，Demo 用内存）。
3. **书架**：空态、在读 ≤2 提示、想读/在读/读完、加书入口。
4. **加书**：书目搜索（内置 20–50 本演示书目 + pinyin），选中后进入书详情。
5. **陪读会话**：目标一行（可跳过）、阶段胶囊、流式输出（DemoLLM 逐字吐 JSON 并展示解析后的追问）、
   单轮反馈（帮到了/没接住/太像讲课/跳过）、结束会话。
6. **思考卡**：5 字段草稿、逐字段来源标记、确认入档、编辑生成新版本。
7. **设置**：Provider/模型、Key 状态、陪读偏好列表、导出 Markdown（ShareLink）、隐私说明入口。
8. **回看四态**（可简化）：卡片详情底部四态按钮，保存表态。

硬性要求：

- 所有界面走 `AppContainer` 注入的 Core 协议（`ShelfRepository`/`SessionRepository`/`CardRepository`
  + `CoachResponding`），Demo 用 `InMemory*` + `DemoCoachLLM`（放在 App target，不碰 Core）；
- 不出现 `fatalError`/强制解包（除 `URL(string:)!` 这类常量）；无网络请求在启动路径；
- 关键控件加 `accessibilityIdentifier`（如 `shelf.empty`、`session.input`、`card.confirm`）；
- 中文文案遵循 docs/03；错误态给下一步动作，不卖萌；
- 至少 3 张截图落在 `build/screens/`：onboarding、shelf、session（frontend 报告里附路径）。

允许使用 `@Observable`/`@State`（宏已可用）。不要改 `project.yml`；新增文件只要放在
`ios/ReadDeep/` 下，`xcodegen generate` 会自动收进来。

---

## 5. 测试范围（test）

只写**能跑**的测试：Swift Testing，在 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/`。

- 每个契约组件一个文件：StageMachine、Guardrails、ContextBuilder、PromptAssembler、
  CoachService（用 mock LLM）、MoveLibrary、CardDraftValidator、SearchRanker、SSEParser、
  LLMHTTPErrorMapper、InMemory repos、Analytics、生成资产完整性。
- 目标 ≥ 70 个 `@Test`，覆盖正常/边界/对抗（多问号、禁用词、越界 stage、空候选、坏 JSON、
  重生成仍坏、并发版本、2 本上限、pinyin 排序）。
- 生成资产测试：110 条、id 唯一、genre 分布（6×15 + any 20）、每条 stage 属于
  `ReadingStage.allCases.map(\.rawValue) + ["any","orient"]`。
- **不要**写依赖真实网络、真实 Key、CloudKit、XCTest 的测试。
- `ios/ReadDeepTests`、`ios/ReadDeepUITests` 目前无法运行；保留最小占位（或删除），
  不要把它们当验收依据。

测试必须**先红后绿**：在 backend 未合并期间，失败是预期的；报告里给出
「预期失败清单（按组件）」。合并后复跑必须全绿。

---

## 6. 验收门（lead 执行，agent 自检时也用同样命令）

- **G1** `swift test --package-path Packages/ReadDeepCore --disable-sandbox` 全绿（0 failure）。
- **G2** `xcodebuild ... build` 成功（arm64 模拟器，无警告升级为错误）。
- **G3** App 安装启动成功，截图显示非空白首屏（frontend 提供 3 张图）。
- **G4** `grep -rn "STUB\|notImplemented" Packages/ReadDeepCore/Sources` 为空
  （P1 Core Data 若声明未做，`ReadDeepStore` 除外但需在 report 说明）。
- **G5** `Contracts.swift` 只允许 `SSEParser.event(from:)` 的**函数体**差异（lead 已授权，签名不变）；
  `project.yml`、`Package.swift` 在三个分支上不得修改。
- **G6** 无 `.env`/Key/真实 token 入库；无 `print(` 泄漏对话；无 `fatalError`。

---

## 7. Git 与协作

- 在**自己的 worktree** 里工作，分支已建好：`feat/backend`、`feat/frontend`、`feat/tests`。
- 提交粒度小，Conventional Commits：`feat(core): ...`、`test(core): ...`、`feat(ui): ...`。
- **不 push、不 merge、不 rebase main、不碰别人的 worktree**；完成后报告分支名 + commit hash 列表。
- 每个 agent 在 `docs/agent/tasks/<role>/` 写：`plan.md`（开工会话：根因/选项/选择/成功标准）、
  `progress.md`（执行记录）、`report.md`（交付、证据、遗留）。这会随分支合入 main。
- 遵循 `mimo-code-workflow`：Plan → Build（Red→Green→Refactor）→ Verify → Self-review。
- 有问题先自己查（docs/ 里有答案）；确实阻塞 → 在 report 里写清楚，不要改契约绕过去。

---

## 8. 报告模板（report.md）

```markdown
# <role> report

## 交付
- 文件/模块列表

## 证据
- 命令 + 关键输出（swift test 汇总行、build succeeded、截图路径）

## 已知缺口
- 未做/降级/风险

## 给 lead 的验收建议
- 需要重点看的 diff
```

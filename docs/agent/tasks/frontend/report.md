# frontend report — ReadDeep iOS 界面

> 分支：`frontend`（worktree `.agents/worktrees/frontend`，基于 main `2a7dc24`）。
> 按 lead 指示：**未 commit / 未 push**，全部改动留在 worktree；主工作区由 lead 提交。
> 验证设备：`ReadDeep-17` = `278C8585-8633-4061-B856-9F7CC235C5C0`（iOS 27.2 runtime，target iOS 18）。

## 交付

### 设计系统（`ios/ReadDeep/DesignSystem/`）
- `Tokens.swift`：纸/墨/赭/松双主题色、间距、圆角、双层阴影、动效、触感、键盘。
- `Typography.swift`：Noto Serif CJK 三档 + 无衬线 chrome；`RDText.Kicker/Reading`。
- `Icons.swift`：24pt 手绘线性图标（21 枚）。
- `Components.swift`：`RDButton`/`RDTextButton`/`RDChip`/`RDProgressDashes`/`RDCover`/`RDSeal`/
  `RDCard`/`RDSectionHeader`/`RDPill`/`RDStatusPill`/`RDStancePill`/`RDSearchField`/`RDSheetHeader`/
  `RDToastView`/`RDEmptyState`/`RDTabBar`。
- `FontLoader.swift`：`CTFontManagerRegisterFontsForURL` 注册随包字体（未改 `project.yml`）。

### Demo 数据层（`ios/ReadDeep/Demo/`）
Core 在本分支仍是 stub，因此 App 内实现了**同名协议的真实内存实现**，由 `AppContainer` 注入；
合并 backend 后只需替换注入实例，界面代码不用动。

| 类型 | 说明 |
|---|---|
| `DemoShelfRepository` | 2 本在读上限（抛 `ShelfError.activeReadingLimitReached(limit: 2)`）、进度推进、标读完、移除 |
| `DemoSessionRepository` | create/append/turns/advanceStage/finish、goal 更新 |
| `DemoCardRepository` | 草稿 → 确认（v1）→ 编辑（version+1，parent 链）→ `versions(of:)` → `review`；SHA-256 contentHash |
| `DemoCoachNoteRepository` | 陪读偏好增删改 |
| `DemoCatalog` | 读 `Resources/catalog.json`（36 本），本地检索：标题全等/前缀/拼音/首字母/包含/作者 |
| `DemoCoachLLM` | `LLMClient`，`AsyncThrowingStream` 逐字吐**合法 `CoachOutput` JSON**，首字 200–400ms、分片 28–60ms |
| `DemoCoachService` | `CoachResponding` + App 侧 `StreamingCoach`：选招 → 流式 JSON → 解码 → 结果；解码/流失败走安全兜底，不把错误抛给读者 |
| `DemoSeed` / `DemoDraftBuilder` | 4 本书架、4 张已确认卡、1 张草稿、3 条偏好、1 段演示会话；结束会话时只用读者原话组卡 |

### App（`ios/ReadDeep/App/`）
- `AppContainer`（`@MainActor @Observable`）：注入 `ShelfRepository`/`SessionRepository`/`CardRepository`/
  `CoachNoteRepository`/`CoachResponding` + Demo 种子/设置/会话/卡片/导出/Toast 动作。
- `RootView`：Onboarding → 三 Tab（NavigationStack）→ 全屏陪读 → 思考卡草稿；`-screen` 截图模式。
- `ScreenshotMode`：`onboarding | shelf | session | card | settings | onboardingByok | bookDetail |
  addBook | readingLimit | archive | cardDetail | sessionStream | cardConfirm | cardEdit`；
  另支持 `-empty` 跳过种子数据（验证空态）。
- `Models.swift`：`AppRoute`、`CoverTone`、`DemoCardMeta`（书/章/来源/表态——Core 快照没有这些字段）、
  `CardFieldKey` 文案、章节表、日期格式化。

### 屏幕清单
| 屏幕 | 文件 | 关键 `accessibilityIdentifier` |
|---|---|---|
| Onboarding 3 屏（边界/数据与 AI/BYOK） | `Features/Onboarding/OnboardingView.swift` | `onboarding.skip`、`onboarding.continue`、`onboarding.provider`、`onboarding.key`、`onboarding.saveKey` |
| 书架（空态/在读 ≤2/想读/读完/草稿横幅/统计） | `Features/Shelf/ShelfView.swift` | `shelf.empty`、`shelf.add`、`shelf.addRow`、`shelf.readingCard`、`shelf.startSession` |
| 加书（搜索/状态选择/第 3 本在读拦截） | `Features/AddBook/AddBookView.swift` | `addbook.search`、`addbook.result.N`、`addbook.status.*`、`addbook.confirm`、`addbook.makeRoom` |
| 书详情（进度/状态/卡片/聊这一章/移出） | `Features/BookDetail/BookDetailView.swift` | `book.advanceChapter`、`book.status.*`、`book.startSession`、`book.remove` |
| 陪读（目标可跳过/阶段胶囊/流式/反馈/结束） | `Features/Session/SessionView.swift` | `session.stage`、`session.goal`、`session.goalSkip`、`session.input`、`session.send`、`session.end`、`session.feedback.*`、`session.scope` |
| 思考卡草稿（5 字段/逐字段来源/确认） | `Features/Card/CardDraftView.swift` | `card.field.*`、`card.defer`、`card.confirm` |
| 卡片回看（只读/四态/备注/版本历史/编辑） | `Features/Card/CardDetailView.swift` | `cardDetail.stance.*`、`cardDetail.note`、`cardDetail.saveNote`、`cardDetail.edit`、`cardEdit.save` |
| 档案（筛选/草稿继续/卡片列表） | `Features/Archive/ArchiveView.swift` | `archive.draft`、`archive.card.N`、`archive.empty` |
| 设置（Provider/模型/Key/偏好/导出/隐私/清空） | `Features/Settings/SettingsView.swift` | `settings.provider`、`settings.key`、`settings.export`、`settings.note.delete`、`settings.clear`、`settings.privacy` |
| 隐私说明 | `Features/Settings/SettingsView.swift`（`PrivacyView`） | `privacy.root` |
| 数据范围浮层 | `Features/Session/SessionView.swift`（`DataScopeSheet`） | — |

## 证据

### 构建与启动
```text
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **

$ bash scripts/verify.sh ui
** BUILD SUCCEEDED **
com.readdeep.app: <pid>
screenshot: .../build/screens/launch.png   # 非空白（首屏 Onboarding）
```

截图（`build/screens/`，均已用 `read_image` 目检，非空白、无错位）：

| 文件 | 内容 |
|---|---|
| `onboarding.png` | Onboarding 第 1 屏（边界） |
| `onboarding-byok.png` | Onboarding 第 3 屏（BYOK：Provider/模型/Key/稍后配置） |
| `shelf.png` | 书架：2 本在读、进度尺、草稿横幅、Tab |
| `shelf-empty.png` | 书架空态（`-empty`） |
| `bookDetail.png` | 书详情：进度差序格局、状态切换、卡片 |
| `addBook.png` | 加书搜索 + 状态选择面板 |
| `readingLimit.png` | **第 3 本在读被拒**：两条真实出口 +「先标为想读」 |
| `session.png` | 陪读：阶段胶囊、对话、四选一反馈、输入 |
| `card.png` | 思考卡草稿：5 字段、逐字段来源、确认入档 |
| `cardDetail.png` | 回看：只读卡、四态、版本 |
| `archive.png` | 档案：筛选、草稿继续、卡片列表 |
| `settings.png` | 设置：Provider/模型/Key、偏好开关、导出 |
| `session-stream-done.png` | **真实流式一轮**：新用户输入 → 解析后的 ack+追问 → 阶段由「挑战」推进到「迁移」 |
| `cardConfirm.png` | **确认入档后**档案：5 张卡，新卡在首位 |
| `cardEdit.png` | **编辑后**：第 2 版，逐字段来源变为「你改过的」 |
| `launch.png` | `verify.sh ui` 首屏（Onboarding） |

### 真实交互验证的限制（重要）
本机 Xcode 27 未安装 `Simulator.app`（`xcode-select -p` 下无 Simulator），
`xcrun simctl` 只能安装/启动/截图，无法注入触摸；XCTest/XCUITest 按环境事实被 PTY 限制，
`cua` 也无 Simulator 窗口可操作。因此**没有做自动化点击**。为弥补，增加了
`-screen bookDetail|addBook|readingLimit|archive|cardDetail|sessionStream|cardConfirm|cardEdit`
演示路由，这些路由走与点击**同一套 View 与 Container 动作**：
- `readingLimit`：真实调用 `addBook(人类简史, .reading)` → `ShelfError.activeReadingLimitReached` → 拦截面板；
- `sessionStream`：真实调用 `sendTurn(...)`，走完 `DemoCoachLLM` 流式 JSON → 解码 → append turn →
  `advanceStage`，截图可见新回复与阶段从「挑战」变为「迁移」；
- `cardConfirm` / `cardEdit`：真实走 `saveDraft → confirmDraft` 与 `editCard`，档案变为 5 张卡、
  卡片详情显示「第 2 版」。
请 lead 在模拟器里手动点一遍主流程（点按本身未自动化）。

## 未做 / 降级

| 项 | 状态 | 说明 |
|---|---|---|
| Core 真实现接入 | 未接 | 本分支 Core 是 stub；`AppContainer` 已按协议注入，合并后替换注入即可 |
| 真实 BYOK / 网络 | 未做 | 演示模式；Key 只存内存，不发请求；文案已明确写出 |
| 语音输入 | 未做 | 不在 SPEC §4 必修；原型里的 VoiceSheet 未移植 |
| 周复盘（P1） | 未做 | PRD 标 P1 |
| 章节管理（改名/删除/追加） | 未做 | 仅进度 +1 与标读完 |
| CloudKit / 同步状态 | 未做 | 本轮明确不做 |
| 卡片删除入口 | 未做 | Core 有 `deleteCard`，UI 未暴露（清空演示数据会全删） |
| 埋点持久化 | 未做 | 反馈只进内存 + Toast，未写 `AnalyticsRecord` |
| 首批截图冷启动 | 已知 | 全新安装后首帧约 3–6s（字体注册），`verify.sh ui` 的 3s 截图偶发白屏；重跑/等待即正常。与 docs/03 §9.1 记录一致 |

## 已知视觉 / 交互缺口

1. 思考卡草稿第 5 个字段在首屏折叠线以下，需滚动；不是裁切（有底部安全内边距）。
2. 会话滚到底部时，最上方气泡会被视口裁一半（聊天常见）；阶段胶囊已固定在顶部常驻。
3. 设置页「导出」用 `ShareLink` 分享临时 Markdown 文件；演示环境无分享目标时需手动选。
4. 深色模式令牌齐全但未逐屏截图验收（本轮时间给了主流程）。
5. Toast、二次确认、撤销入口按 docs/03 实现；未做 VoiceOver 全量走查。
6. 「换个问法」在会话里未实现（当前快捷语为「我举个例子 / 说慢一点」）；`CoachTurnResult` 支持重发，但 UI 未接。

## 给 lead 的 Core API 缺口（需要 backend 合并时考虑）

1. `ShelfRepository` 没有进度写入（`progressChapter`）。Demo 用 `DemoShelfRepository.advanceProgress` 补，
   正式实现建议加 `updateProgress` 或让 `ShelfEntrySnapshot` 可 `setProgress`。
2. `SessionRepository` 没有 `setGoal`；目标行写入需要新方法。
3. `CardSnapshot` 没有 `bookID/chapterTitle/createdAt/sources`，`CardRepository.saveDraft` 只收
   `sourceTurnIDs`。App 只能维护 `[UUID: DemoCardMeta]` 旁路；建议 Core 提供卡片元数据或
   按字段来源的 DTO，否则「逐字段来源」「按书筛选」「版本历史」要靠旁路表。
4. `CoachResponding` 没有流式接口；App 定义了 `StreamingCoach`，建议 Core 采纳（或返回
   `AsyncThrowingStream`）。
5. `CardRepository.review` 只写不读；回看四态的当前值 App 只能自己记。
6. `ShelfRepository.add` 无初始状态参数，App 需要 `add` + `setStatus` 两步（中间态可能触发上限）。

## 变更文件清单

```
ios/ReadDeep/App/ReadDeepApp.swift
ios/ReadDeep/App/RootView.swift
ios/ReadDeep/App/AppContainer.swift
ios/ReadDeep/App/Models.swift
ios/ReadDeep/DesignSystem/Tokens.swift
ios/ReadDeep/DesignSystem/Typography.swift
ios/ReadDeep/DesignSystem/Icons.swift
ios/ReadDeep/DesignSystem/Components.swift
ios/ReadDeep/DesignSystem/FontLoader.swift
ios/ReadDeep/Demo/DemoCatalog.swift
ios/ReadDeep/Demo/DemoShelfRepository.swift
ios/ReadDeep/Demo/DemoSessionRepository.swift
ios/ReadDeep/Demo/DemoCardRepository.swift
ios/ReadDeep/Demo/DemoCoachNoteRepository.swift
ios/ReadDeep/Demo/DemoCoachLLM.swift
ios/ReadDeep/Demo/DemoCoachService.swift
ios/ReadDeep/Demo/DemoSeed.swift
ios/ReadDeep/Features/Onboarding/OnboardingView.swift
ios/ReadDeep/Features/Shelf/ShelfView.swift
ios/ReadDeep/Features/AddBook/AddBookView.swift
ios/ReadDeep/Features/BookDetail/BookDetailView.swift
ios/ReadDeep/Features/Session/SessionView.swift
ios/ReadDeep/Features/Card/CardDraftView.swift
ios/ReadDeep/Features/Card/CardDetailView.swift
ios/ReadDeep/Features/Archive/ArchiveView.swift
ios/ReadDeep/Features/Settings/SettingsView.swift
ios/ReadDeep/Resources/catalog.json
docs/agent/tasks/frontend/plan.md
docs/agent/tasks/frontend/progress.md
docs/agent/tasks/frontend/report.md
```

未修改：`Packages/ReadDeepCore/**`、`ios/project.yml`、`Packages/ReadDeepCore/Package.swift`、
`Contracts.swift`、`scripts/**`、`docs/**`（除本任务目录）。

## 建议 commit message

1. `feat(ui): 设计系统与 Demo 数据层（令牌/组件/Demo 仓库/DemoCoachLLM/catalog 36 本）`
2. `feat(ui): Onboarding/书架/加书/书详情/陪读/思考卡/档案/设置全链路界面`
3. `feat(ui): 截图路由（-screen）与可访问性标识；第 3 本在读拦截与空态`

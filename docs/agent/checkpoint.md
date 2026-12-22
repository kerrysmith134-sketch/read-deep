# Checkpoint

## 2026-12-10 18:1x — baseline

- 仓库初始化（main），基线含 docs v0.5.3、原型截图、v0.5.3 iOS 原型（`prototype/ios-v053`，仅供参考，不参与构建）。
- 新 App 壳：`ios/ReadDeep/App`（最小可编译）。
- `ReadDeepCore` 包：`Contracts.swift`（冻结）、`Engine.swift`（stub）、`Persistence/Stores.swift`（stub）、
  `Generated/CoachMoves.generated.swift`（110 招，脚本生成）。
- 验证通过：`swift test`（占位 2 条）、`xcodebuild build`、模拟器安装启动截图。

## 进行中

三个子 agent 并行：
- backend：`feat/backend` → 实现 Engine/Persistence/AI
- frontend：`feat/frontend` → ReadDeep 界面
- test：`feat/tests` → Swift Testing 套件

## 下一步（lead）

1. 收三个分支 → 逐个 review diff → 按 theme 合并。
2. 合并后 `swift test` + `xcodebuild build` + 启动截图。
3. test agent 复跑并出报告；不绿则路由修复。
4. 全绿后 push main。

## 2026-12-10 18:35 — 三线合并完成（本地 main）

- 合并 `backend`（Core P0 + P1 Core Data）、`tests`（224 合同测试 + 141 后端自有测试）、
  `frontend`（SwiftUI 全链路 Demo）。
- 证据：`swift test` 224 + 141 全绿；`scripts/verify.sh build` BUILD SUCCEEDED；
  模拟器安装启动，`build/screens/{onboarding,shelf,session,card,settings}.png` 人工目检通过。
- 验收门：G1/G2/G3/G4/G6 通过；G5 仅允许的 `SSEParser.event` 函数体差异。
- 合并时修了 3 处测试自身缺陷（internalize 终点、internalize→transfer、卡片 fixture 每次重建 UUID），
  test agent 正在独立复核这些修正是否削弱断言。
- 已知缺口（下一里程碑）：`AppContainer` 仍注入 Demo 仓库（Core 已在测试中验证，但未在运行时接线）；
  `OpenAICompatibleClient` 未实现（无真实 BYOK 网络）；CloudKit/语音/周复盘未动。

## 2026-12-10 19:45 — v0.2 合并（BYOK 网络层 + App 真接线）

- 合并 `backend`（`URLSessionTransport` / `OpenAICompatibleClient` / `KeychainAPIKeyStore`）
  与 `tests`（52 条网络层测试，含跨块 UTF-8、取消转发、状态码/URLError 映射）。
- 合并 `frontend`：会话主链路改为真 `CoachService`（`ContextBuilder` → `CoachMoveLibrary` →
  `CoachService` → `StageMachine`），`DemoCoachClient` 只替换 LLM；搜索走 `SearchRanker`；
  Key 走 `KeychainAPIKeyStore`（失败回退内存）。`DemoCoachService`/`DemoCoachLLM` 已删除。
- 测试：**276 + 161 = 437 全绿**；`scripts/verify.sh build` BUILD SUCCEEDED；session/settings 截图目检通过。
- 剩余缺口：
  1. Shelf/Session/Card 仓库仍是 App 内 Demo 实现，`ReadDeepStore` 未接运行时；
  2. Keychain 写路径在本机测试进程被沙箱拒绝（EPERM/-34018），仅读语义被测；模拟器内未自动化验证；
  3. catalog 的中文 subgenre 与题库英文 subgenre 标签不一致，当前按 nil 跳过（候选变少）；
  4. CloudKit 同步、语音、周复盘仍未做。

## 2026-12-10 21:30 — v0.3 合并（SQLite 运行时 + subgenre 映射 + Keychain 实测）

- 合并 `backend`（`ThoughtCard.bookID` 读取/过滤/版本继承，String 列存 UUID，零 schema 变更）、
  `tests`（30 条 bookID 持久化测试）、`frontend`（`AppStore` + `ReadDeepStore` SQLite 建库/幂等播种/
  全读写改协议；`GenreTagMap` 中文→题库标签；`-keychainProbe`）。
- 证据：`swift test` **306 + 174 = 480 全绿**；`build` SUCCEEDED；
  模拟器数据容器实读 `Book 4 / Shelf 4 / Session 1 / Turn 7 / Card 3 / Version 2`，shelf =
  reading×2 + finished + wantToRead；重启后数据仍在（`build/screens/v03-shelf-restart.png`）；
  签名构建 `-keychainProbe` → `{"ok":true,"error":null}`（未签名构建为 `-34018`，符合预期）。
- 已知缺口：
  1. `ShelfRepository` 无 `progressChapter` setter → 章节进度重启回第 1 章（App 内存 overlay）；
  2. `SessionRepository` 无 goal 更新入口 → 会话中途目标不落库；
  3. `editCard` 不拦截换书（卡片可被改到另一本书）；
  4. 会话无删除入口；CloudKit/语音/周复盘仍未做。

## 2026-12-10 21:45 — v0.3.1 持久化补口（A 方案，lead 直接实现）

- Core：新增 `ShelfRepository.setProgress`、`SessionRepository.setGoal`；`editCard` 拒绝把卡改挂到另一本书。
  Core Data 与内存实现同步，新增 10 条测试。
- App：播种把 `progress` 写入 store（不再只放内存）；播种改为**按域自愈**——首次运行被中途杀掉后，
  下次启动只补缺失的域（曾出现"书架有数据、卡片/轮次为空且永不自愈"的缺陷，已修）。
- 验证：**316 + 174 = 490 全绿**；重装后实读 `Book 4 / Shelf 4 / Session 1 / Turn 7 / Card 3 / Version 2 / Note 3`；
  重启后章节（第 4 章 / 第 2 章）与每本书的卡片数保持（`build/screens/v031-shelf-final.png`）。
- 仍缺：会话删除入口；CloudKit 双机同步；语音；周复盘。

## 2026-12-10 21:50 — v0.4 语音输入（端上优先 + 确认后发送）

- 契约：`Voice/Voice.swift`（可注入识别器、纯状态机、60s/5000 字策略）；Info.plist 增加麦克风/语音识别
  用途文案与 `ITSAppUsesNonExemptEncryption=NO`。
- backend：`VoiceCaptureMachine.handle` 全表实现（53 条自有测试，含 59.9/60.0s、Character 截断）。
- tests：65 条合同测试；合并后 **381 + 227 = 608 全绿**。
- frontend：`AppleSpeechTranscriber`（zh-CN、端上优先、1101→模型缺失、不落盘/不打印）、录音条
  （计时 0:00/1:00、部分转写、取消/停止）、在线识别确认、权限「去设置」、确认 sheet（可编辑，
  `voice.review.send` 才进入 `sendTurn`）、`-screen voice|voiceReview` 演示。
- 证据：build SUCCEEDED；截图 `build/screens/v04-voice-listening.png`、`v04-voice-review.png`；
  `grep` 确认 `sendTurn` 仅由输入框 `send()` 调用（其余为演示播种）。
- 未验证：真机麦克风/权限弹窗与端上模型下载；在线识别真实链路（需 provider Key）；语音播报未做。

## 2026-12-10 21:55 — v0.4.1 CloudKit 就绪（未启用，等账号）

- **模型审计可执行化**：`CloudKitReadiness.audit` 覆盖 CloudKit 四条硬规则。首次运行实测有
  **26 个 non-optional 且无默认值的属性**（Book/Turn/Card/Version/Review/Note 的 id/createdAt/text…），
  直接上 CloudKit 会失败；已给 string/date 加默认值，审计归零，并由测试守住。
- **同步状态**：`SyncStatus` + `SyncStatusProviding`；App 的 `CloudKitSyncProbe` 由 Info.plist
  `ReadDeepCloudKitEnabled` 开关控制。**发现并修掉一个崩溃**：无 iCloud entitlement 时
  `CKContainer.default()` 抛 ObjC 异常（Swift 接不住），会直接闪退；开关关闭时完全不碰 CloudKit。
- 设置页新增「iCloud 同步」行；`ios/ReadDeep.entitlements` 模板 + `docs/cloudkit-dual-device.md`
  写清启用步骤与 7 项双机验收。
- 测试：**391 + 227 = 618 全绿**；build 成功；App 启动无崩溃。
- 仍缺（需 Apple Developer 团队）：容器/团队配置、`ReadDeepStore` 的 CloudKit 容器模式、
  Production schema 部署、真机双机同步/冲突/删除验收。

## 2026-12-11 01:10 — QA 全链路复测 + P1/P2 修复

- **测试**（模拟器 iPhone 17 / iOS 27）：Core 618 全绿；构建成功；
  10 条 XCUITest（8 功能 + 2 无障碍审计）中功能 8/8 通过（设置页大改后整套重跑仍 8/8）。
- **修复**（并行，未 commit）：
  1. 引导完成、provider/model/偏好开关持久化（`AppSettings`，UserDefaults），重启后 BYOK Key 可用；
  2. 编辑卡片只把真正变化的字段标「你改过的」；
  3. `RDFont.sans` 全部改为系统 text style（零 `.system(size:)`），书架/陪读/书目页在 AX 字号自适应；
  4. Tab 栏 inset 移入 NavigationStack，底部内容不再被遮；Tab 标签封顶 accessibility1；
  5. 设置页 AX 纵向重排 + 44pt 命中区；供应商可读 label；内存态 Key 按钮「仅本次」；
  6. CardEditView 字段 identifier；档案标题 3 行；AVAudioSession 移出主线程；verify.sh 等 6s。
- **证据**：`docs/qa/REPORT-2026-12-10.md`，截图 `build/screens/final/`、`final-ax5/`、`final-dark/`、
  `fix-dt/`、`fix-settings-ax5/`。
- **未决**：清空数据仍不删会话/轮次（需 `SessionRepository` 合同变更）；真实 BYOK/iCloud/真机语音未验。
- **QA 钩子**：`-resetOnboarding`、`-qaBottom`（与 `-screen`/`-empty` 同类，仅测试用）。

## 2026-12-11 12:55 — QA 合并复核 + P2-3 关闭

- 复核：QA 的 3 个提交（`bdd0813`/`a648a81`/`40f3a02`）已在 main 并推送；`backend`/`frontend`/`tests`
  相对 main 均 0 未合并；工作区干净。
- 补口：`SessionRepository.eraseAll()` 加入契约并实现（Core Data cascade、内存、Demo），
  `clearAllData` 现在真的删会话与轮次；新增 2 条测试。P2-3 关闭。
- 验证：**393 + 227 = 620 全绿**；App build SUCCEEDED；UI 测试 `build-for-testing` SUCCEEDED；
  运行态 XCUITest 在本沙箱因 PTY EPERM 无法复跑（只能编译）。

## 2026-12-11 13:45 — 清空数据端到端复核（P2-3 收尾）

- 深挖 P2-3 又发现两处：卡片 30 天软删导致正文残留；清空后下次启动重新播种。
- 契约：`SessionRepository.eraseAllSessions()`、`CardRepository.eraseAllCards()`（硬删 + cascade）；
  `AppSettings.demoDataCleared` 持久化，清空后不再播种；新增 `-clearAll` QA 钩子与 1 条 XCUITest。
- 证据：seeded 4/3/2 → cleared 全 0（含 ReviewEvent）→ relaunch 仍全 0；
  `build/screens/v05-cleared-relaunch.png`。
- 测试：**395 + 227 = 622 全绿**；build SUCCEEDED；build-for-testing SUCCEEDED。

## 2026-12-11 16:35 — 导出 Core 化 + BYOK 传输层本地集成测试

- `ExportService`（Core，纯格式化）：Markdown/JSON、字段来源、书/章节、版本、四态、偏好、草稿、
  标题回退；11 条测试。App 的 `renderExportMarkdown` 改为组装 `ExportDocument`，
  设置页新增「导出 JSON」。
- `URLSessionTransport` 用 `URLProtocol` 打桩跑真实 URLSession 路径（状态/字节/错误），3 条测试。
- 证据：**409 + 227 = 636 全绿**；build SUCCEEDED；模拟器 `tmp/读透-导出.md`（2 确认卡、1 草稿、
  3 偏好）与 `.json`（schemaVersion=1）实读通过。

## 2026-12-12 — 隐私清单与上架材料（无需账号）

- `ios/ReadDeep/Resources/PrivacyInfo.xcprivacy`：不跟踪；声明「其他用户内容」仅用于 App 功能
  （对话会发给用户自选的模型供应商）；`UserDefaults` 按 CA92.1 声明。`verify.sh build` 现在会校验
  构建产物里的清单存在且可解析。
- 隐私页更新：新增「对话会发给谁」「语音怎么处理」，iCloud 文案改为「当前版本仅本机，启用后私有库」，
  「删除全部数据」现在同时移除本机保存的 Key（此前会残留凭证）。
- 版本号改为从 bundle 读取（0.4.1 / build 5），避免隐私页写死过期版本。
- 草稿：[隐私政策](privacy-policy-draft.md)、[App Store 材料](app-store-metadata-draft.md)
  （含 17+ 理由、审核备注、隐私标签映射、截图清单）。
- 验证：636 测试全绿；build SUCCEEDED；`privacy manifest: OK`。

## 2026-12-12 16:46 — BYOK 端到端联调（本地 SSE 假服务端）

- `scripts/sse_stub_server.py`：127.0.0.1 的 OpenAI 兼容 SSE；从 prompt 解析 genre/stage/首个候选招式，
  返回合法 `CoachOutput`，跨多次 TCP 写切 UTF-8，并记录请求头/body。
- `scripts/verify_byok.sh`：起服务 → `LiveBYOKIntegrationTests` → 打印实际请求。
- 实测：真实 `URLSessionTransport` + `OpenAICompatibleClient` + `CoachService` 在 0.2s 内完成一轮，
  `coach-v1` prompt、move 在候选内、无兜底；请求头 `Bearer test-key`、`stream=true`、
  `response_format=json_object`；prompt 不含书名。
- 测试：**410 + 227 = 637 全绿**（无 env 时该用例自动跳过）。

## 2026-12-12 — CloudKit 容器模式骨架（仍然未启用）

- `ReadDeepStore.Mode.cloudKit(containerIdentifier:url:)`：`NSPersistentCloudKitContainer` +
  history tracking + remote-change 通知 + 私有库描述。
- **失败关闭**：macOS 用 `SecTaskCopyValueForEntitlement` 读自身 iCloud entitlement；iOS 依赖
  `ReadDeepCloudKitEnabled` 构建开关。缺权限时抛 `CoreError.cloudKitUnavailable`，
  不构造容器（避免上次 `CKContainer` 的 ObjC 异常闪退）。
- 新增 3 条测试：无 entitlement 拒绝启动且不落盘、空容器名拒绝、`.onDisk` 不受影响。
- 测试：**413 + 227 = 640 全绿**；App build 成功 + 隐私清单校验通过。
- App 尚未切换到该模式（等团队/容器）；文档已更新启用步骤。

## 2026-12-12 — CloudKit 启动接线（默认关，失败回退）

- `AppStoreLoader`：`ReadDeepCloudKitEnabled`/`-cloudKit` → 先试 `.cloudKit`；失败回退 `.onDisk`
  并带一句 toast；`StoreBackend.cloudKit` 用于诊断。
- 模拟器实测（未签名，必然失败）：启动后 toast「iCloud 同步没启起来，这次先用本地库。」，
  书架 4 本 / 第 4 章 / 1 张卡仍在，无崩溃（`build/screens/v05-cloudkit-fallback.png`）。
- 新增 UI 用例 `testCloudKitFallbackKeepsLocalShelf`（编译通过；本沙箱 PTY 禁跑）。
- 测试：**413 + 227 = 640 全绿**；build 成功。

## 2026-12-12 — 90 天轮次保留（PRD §5.4）

- Core：`RetentionPolicy`（90 天）、`SessionRepository.pruneTurns(olderThan:)`；Core Data 按
  `createdAt < cutoff` 硬删，内存/Demo 同步并把 `turnCount` 修正；App 启动时执行一次。
- 测试：默认窗口、内存/Store 只删过期、保留边界（cutoff+1s）、会话本身保留、on-disk 重开。
- 隐私页与隐私政策更新：会话轮次 90 天后本机删除；分析与安全事件保留期仍未实现，保持不承诺。

## 2026-12-12 — 周复盘 P1（纯本地聚合）

- Core：`WeeklyCard`/`WeeklyReviewDocument`/`WeeklyReviewBuilder`；按 7 天窗口过滤、按确认时间倒序，
  统计入档/书/改看法/没想明白/已应用，规则生成 ≤3 个问题，Markdown 输出；**不调用模型、不打分**。
  7 条测试（空周、过滤排序、计数、问题规则、Markdown、偏好开关、确定性）。
- App：档案页顶部「本周回看」入口；`AppRoute.weekly` + `WeeklyReviewView`；`-screen weekly` 截图路由。
- 验证：**424 + 227 = 651 全绿**；build SUCCEEDED；截图 `build/screens/v05-weekly.png`。

## 2026-12-12 — 四态表态可读（周复盘跨重启）
- `CardReviewRecord` + `CardRepository.reviews(of:)`（Core Data / 内存 / Demo 三实现，newest-first）。
- App 在 `refreshAll` 后回填 `cardMeta.stance`/`reviewNote`，卡片详情与周复盘的「改看法/没想明白」
  不再随重启归零。
- 测试：4 条（内存顺序与字段、on-disk 重开、无表态为空、周复盘读取落库 stance）。
- 测试总数：**428 + 227 = 655 全绿**；build SUCCEEDED。

## 2026-12-12 — 本地诊断事件落库（13 个月）
- 模型新增 `AnalyticsEvent`（id/name/propsJSON/schemaVersion/createdAt，均有默认值，CloudKit 审计通过）。
- `ReadDeepStore` 遵循 `EventLogging`：白名单/64 字/≤1KB 清洗后落库；`all()` 升序；`prune(olderThan:)`
  硬删；App 启动记录 `app_open`、会话/发送/入档/错误事件，并清理 13 个月前事件。
- 设置页新增「导出诊断事件」（仅事件名与白名单字段）。
- **修掉迁移问题**：新增实体后旧 SQLite 打不开会静默降级；已为本地与 CloudKit 打开路径加
  `NSMigratePersistentStoresAutomatically` + `NSInferMappingModelAutomatically`，旧库自动升级。
- 证据：app_open 跨两次启动累积为 2 行；诊断文件 2 条；shelf 4 本未丢。
- 测试：**433 + 227 = 660 全绿**。

## 2026-12-12 — 安全响应与本地 SafetyEvent（180 天）
- 检测：`SafetySignalDetector` 只匹配第一人称自伤/他伤/正在被伤害；书里情节（“他杀了人”）不触发。
- 响应：命中后停止普通追问，插入一段安全话术（边界 + 110/120/急诊 + 信任的人），
  隐藏反馈与快捷追问、禁止继续发送；结束会话不生成卡片。
- 存储：`SafetyEvent` 实体（本地、180 天清理）；设置页可导出诊断事件（不含安全原文）。
- 证据：模拟器 `-screen safety` 截图；`ZSAFETYEVENT` = 1（self_harm/shown）；旧库自动迁移未丢数据。
- 测试：**442 + 227 = 669 全绿**。

## 2026-12-12 — 陪读反馈落库 + 删除全部数据清干净
- `FeedbackRecord`/`FeedbackLogging` + `FeedbackEvent` 实体：四选一反馈带 session/turn/model/
  coachVersion 落库；设置页「反馈记录」可查看、单条删除；清空全部数据一并删除。
- 补口：`EventLogging.eraseAll()`、`SafetyEventLogging.eraseAllSafety()`；`clearAllData` 现在同时清
  反馈、安全事件、诊断事件（此前安全/诊断会残留）。
- 证据：种子后 feedback 2 / safety 2 / analytics 10 → 清空后全 0、卡片 0；重装后书架 4 本。
- 测试：**447 + 227 = 674 全绿**。

## 2026-12-13 — v0.5 收尾批次
- 周复盘联动反馈：`Week​lyReviewDocument.feedback` + 帮到了/没接住/太像讲课统计、
  规则问题（“这周有 N 轮没接住”）、Markdown 段落、复盘页统计行。
- 卡片详情新增「回看历史」（读取 `reviews(of:)`，显示时间、四态与备注）。
- 工程：GitHub Actions CI（Core 测试 + App 构建 + 隐私清单）；`scripts/cloudkit_ready.sh`
  只读报告当前构建能否启用 CloudKit（当前输出 LOCAL ONLY）。
- 文档：README 更新到 v0.5 状态与命令；新增 CHANGELOG（v0.1.0 → v0.4.1 + Unreleased）。
- 测试：**448 + 227 = 675 全绿**；build SUCCEEDED；周复盘反馈截图 `v05-weekly-feedback.png`。

## 2026-12-13 14:50 — v0.5 QA 全链路复测

- **基线** `c996d41` + 工作区修复；Core **675 全绿**，build 成功，隐私清单通过，BYOK 本地 SSE 1/1。
- **模拟器 UI 23/23 通过**：Flow 13（核心闭环/设置/语音降级/CloudKit 回退/周复盘/安全路由/2 审计）、
  Deep 8（目标与直接离开、草稿暂存、真实安全输入、反馈→周复盘→账本删除、回看历史、搜索、导出、引导页 BYOK）、
  破坏性 2（清空数据含 Key、清空后不播种）。周复盘/安全/设置在浅色、深色、AX5 均人工看过。
- **修复**：
  1. 反馈账本删除按钮只有 10×12pt 命中区（描边图标无 `contentShape`）→ 44×44 + contentShape，删除真正落库；
  2. 安全停止后输入框/麦克风/发送仍可用，结束对话框仍承诺生成卡片 → 全部禁用 + 按状态改文案；
  3. 设置“关于”写死 0.2 → `AppVersion.display`，`project.yml` 升到 0.5.0 (6)；
  4. 测试隔离：新增 `-clearKey` 钩子、BYOK/设置用例结束清 Key、破坏性用例移到 `ReadDeepZZDestructiveUITests`。
- **残留**：清空后 `ZBOOK` 留 4 条目录元数据；无障碍审计仍报 1 条小命中区（Toggle）与文本质感对比度误报；
  新页面审计曾挂起未强跑；真实供应商/CloudKit 双机/真机语音未验。
- 报告：`docs/qa/REPORT-2026-12-13-v05.md`；截图：`build/screens/v05-final/`、`build/screens/v05check/`。

## 2026-12-15 — 逐张旧卡授权（记忆范围）

- **Core**：新增纯逻辑 `MemoryScope`：只允许未被永久关闭的卡；新会话默认最近 2 张、可调高到 3 张；
  超过 3 张的 toggle 返回 false（界面就地解释）。6 条测试覆盖默认、跳过禁用、顺序、上限、释放位置与清空。
- **App**：`AppSettings.memoryDisabledCardIDs` 持久化逐卡许可；`AppContainer` 在
  `startSession` / `prepareSessionScreenshot` 时重置为最近 2 张可用卡；`buildContext` 只传
  `sessionMemoryCards`（不再直接传全部 confirmedCards）。清空全部数据时一并重置。
- **界面**：设置 → 记忆与隐私 →「AI 记得什么」新页（逐卡长期开关、来源、说明）；
  「本次发送」浮层不再只显示数量：列出可带入的每张旧卡与已开启的偏好，可点按取消，
  计数随选择实时变化，3 张上限有就地提示；会话顶部条同步为实际张数。
- **验证**：Core 454 + 227 = **681 全绿**；新增 `ReadDeepTests` 记忆设置往返测试（2/2）；
  `ReadDeepMemoryConsentUITests` 1/1（关掉 → 重启仍在 → 下次会话少一张旧卡，结束后清理）；
  `scripts/verify.sh build` 成功；模拟器截图 `build/screens/v06-scope.png`、`build/screens/v06-memory.png`。
  新截图路由：`-screen scope`、`-screen memory`。
- **仍开**：真实供应商 / CloudKit 双机 / 真机语音（外部依赖）；章节管理、卡片删除恢复入口、
  清空后的 Book 目录元数据、无障碍 Toggle 命中区（上次 QA 残留）。

## 2026-12-15 23:55 — 卡片最近删除 / 30 天恢复

- **Core**：`DeletedCardRecord` + `CardRepository.deletedCards()/restoreCard()/purgeDeletedCards(olderThan:)`，
  Core Data / InMemory / Demo 三实现。`deleteCard` 仍只写 `deletedAt`；恢复清回 nil，版本/回看保留；
  过期清理同时移除 ReviewEvent（版本随关系 cascade）。`RetentionPolicy.deletedCardRetention = 30 天`。
- **App**：`deletedCards` 进入刷新循环，启动时按 cutoff 清理；卡片详情底部新增「删除这张卡」二次确认；
  档案底部在有删除卡时出现「最近删除 N 张」入口；新 `TrashView` 列出删除时间 / 剩余天数，可恢复；
  新增截图路由 `-screen trash`（会删一张种子卡以截图，仅 QA 用）。
- **验证**：Core **459 + 227 = 686 全绿**（新增 5 条 CardTrash 测试）；
  `ReadDeepTrashUITests` 1/1（从档案进卡片 → 删除 → 最近删除 → 恢复 → 空态）；
  build 成功；截图 `build/screens/v06-trash.png`；此前记忆授权 UI 测试仍过。
- **仍开**：单次会话删除入口、章节管理、清空后的 Book 目录元数据、无障碍 Toggle 命中区；
  真实供应商 / CloudKit 双机 / 真机语音。

## 2026-12-16 09:50 — 章节管理 + 陪读记录删除 + 清空收尾

- **章节**：`ReadDeepBook.chaptersJSON`（optional，轻量迁移）；`ShelfRepository` 增
  `chapterTitles(for:)` / `setChapterTitles(_:for:)` / `eraseAllBooks()`（Core Data / InMemory / Demo）。
  App 缓存并在首次加载时用 `DemoChapters` 播一次种；`[]` 与 `nil` 区分（删空后不会复活）。
  书详情新增「章节」入口；`ChapterEditorView` 支持改名 / 删除（确认）/ 追加，上限 200。
  删除章节会同步调整 shelf 进度；书架、书详情、会话的章节标题改读 `app.chapterTitles`。
- **会话记录**：`SessionSnapshot.createdAt` + `SessionRepository.allSessions()` / `deleteSession(id:)`
  三实现；书详情列出「陪读记录」（日期、轮数、目标），单次删除需确认且不动思考卡；
  「直接离开」现在真正删除该会话（此前只清内存）。
- **清空全部**：`clearAllData` 调用 `shelf.eraseAllBooks()`，Book 行与其 chaptersJSON 归零。
- **无障碍**：设置页的三个 `Toggle`（偏好总开关 + 每条偏好）换成 `RDSwitch`（Button 版、
  51×44 命中区，`accessibilityLabel`/value 保留）；诊断枚举已无 <44pt 的 button/switch。
  audit 仍报一条无 element/label 的 hit-area（诊断显示还有 15pt 高的 TextField/Menu label
  与程序化 tab 图标是 other 类型；无法只凭 audit 归因），保留为残余。
- **验证**：Core **468 + 227 = 695 全绿**（新增 ChapterTitles 5 + SessionHistory 4）；
  UI 新增 `ReadDeepChapterUITests` 1/1（加章 → 改名入口 → 删章 → 计数还原）、
  `ReadDeepSessionDeleteUITests` 1/1；`ReadDeepTrashUITests` / `ReadDeepMemoryConsentUITests` 单跑通过；
  旧「直接离开」用例通过；build 成功；截图 `build/screens/v06-chapters.png`、`v06-book-detail.png`。
  新路由：`-screen chapters`。
- **仍开**：仅真实外部链路（真实供应商 Key、CloudKit 双机、真机语音）；无账号/真机无法闭环。


## 2026-12-21 — v0.6 视觉迭代（纸与墨 v2）

- 设计系统：`RDSectionHeader` 与设置/周复盘小节加朱砂刻度；`RDTabBar` 活跃胶囊
  (`matchedGeometryEffect`)；`RDCard`、周复盘块加 0.8pt hairline；`RDButton` 主按钮内描边 + 柔投影。
- 书架：问候语降为 serif aside，display 只留「今天读到哪儿了？」，日期前短朱砂线。
- 周复盘：小节大标题统一加刻度。
- 文档：`docs/design-iteration-v0.6.md` + `docs/screens/v0.6/`（浅色/深色），CHANGELOG v0.6.0（build 7）。
- 验证：**695 测试全绿**；build SUCCEEDED；浅色/深色逐张目检。


## 2026-12-21 — v0.7 ReaderCase 本读者案例库（23 轮 TDD）

- 新文件 `Learning/ReaderCase.swift`：ReaderCase / Builder / Selection / Retriever / Logging 协议 /
  ReaderCaseLimit(200)。新实体 `ReaderCase`（12th），`ReadDeepStore` + `InMemoryReaderCaseLog` 实现。
- `CoachContext.readerCases`（白名单 7 字段）→ ContextBuilder → PromptAssembler 写
  「这个读者过去类似情境（是偏好，不是事实）」；每侧 prefix(2)。
- App：`recordFeedback` → 事实反馈记录 + ReaderCase；`lastCoachMoveID`；`buildContext` 检索注入；
  `clearAllData` 清 ReaderCase；新 QA 钩子 `-readerCaseProbe`（真实 sendTurn→反馈）。
- 测试 **494 + 227 = 721**（ReaderCase 净增 26 条）；build/test-build 成功；旧库迁移不丢数据；
  probe 实测落库 1 条 `practical|transfer|prac_action|helped`；clearAll 后归零。
- 台账：`docs/agent/tdd-v0.7-reader-case.md`（23 red→green + 3 验证测试）。


## 2026-12-21 — v0.8 L2 偏好提议（6 轮 TDD）

- `Learning/PreferenceProposal.swift`：Engine（最近 3 条同类 ReaderCase、14 天 lookback、
  5 条上限、同文偏好/已拒绝抑制、evidence-based id、3 个 signal 模板）。
- App：`AppSettings.dismissedPreferenceIDs`；`preferenceProposal` 在 refreshAll 计算；
  `acceptPreferenceProposal` 写 enabled CoachNote；`dismissPreferenceProposal` 持久拒绝；
  SessionView `preferenceProposalCard`；QA 钩子 `-seedPreference/-acceptPreference/-dismissPreference`；
  clearAllData 清 dismissed + proposal。
- 测试 **504 + 227 = 731 全绿**（+10）；build/test-build 成功。
- 证据：提议卡截图；dismiss（notes 3 不变、prefs 写入、重启不出现）；accept（notes 3→4、enabled、
  「本次发送」偏好 2→3）；clearAll 全 0；重装基线 4 本 / 3 偏好。
- 台账：`docs/agent/tdd-v0.8-preference-proposal.md`；截图 `docs/screens/v0.8/`。


## 2026-12-21 — v0.9 控制权 + L1 + 对比反馈 + 防回声

- ReaderCase 管理：设置「本读者案例」列表 + 44pt 删除 + 全局开关（`readdeep.readerCases.enabled`）；
  `-screen readerCases`；设置 NavigationStack path；关掉时 buildContext 不检索、不提议。
- L1：`RepairPolicy`（missed/lecture → RepairRequest；候选排除上一招，空则回退）；
  Prompt 写「上一轮反馈…先简短承认…换一个不同的招式；不要重复 X」；`CoachContext.repair`
  （白名单 8 字段）；`pendingRepair` 只生效一轮；新会话清空。
- 对比反馈：`SessionComparison.candidates`（assistant 非空、末 5 句、≥2 才弹）；`endSession` 设
  `pendingComparison`；`SessionComparisonView` 两个可选问题 → `submitSessionComparison`
  写 2 条 FeedbackRecord（session_comparison）→ 草稿；`-screen comparison` / `-comparisonProbe`
  （feedback 0→2 实测）。
- 防回声：`ReaderCaseInjectionPolicy` 第 5 个用户轮不注入 readerCases。
- 测试 **518 + 227 = 745 全绿**（+14）；build SUCCEEDED；截图 `docs/screens/v0.9/`；
  台账 `docs/agent/iteration-v0.9.md`。

## 2026-12-22 — v0.9 QA 全链路复测

- 基线 `8ecf3ab`（v0.9.0 build 10）；Core **745 全绿**（518+227），iOS 单测 2/2，build 成功。
- 模拟器 UI：Flow 13/13、Deep 8/8、Learning 6（5 过 + dismiss 条件跳过/单跑 1/1）、
  MemoryConsent 1/1、Trash 1/1、Chapter 1/1、SessionDelete 1/1、Destructive 2/2。
- **修复**：
  1. `SessionComparisonView` 的 `comparison.root` 挂在 ScrollView 被 SwiftUI 传播，覆盖了
     best/worst/save/skip 的 identifier → 删除容器 identifier；
  2. 偏好提议卡异步出现时未滚入屏内（按钮在 AX 树里但用户看不到）→ `onChange(preferenceProposal.id)`
     触发 `scrollTo("bottom")`；接受用例 isHittable 断言通过；
  3. 旧 Flow/Deep 用例补“对比反馈”步骤；新增 `ReadDeepLearningUITests`（对比/提议/案例库）；
  4. 深测导出用例不再点 ShareLink（v0.9 模拟器上点击后 XCTest 卡在 wait-for-idle）。
- 清空全部后 `ZBOOK` 已归零（v0.6 修复）；对比反馈 2 条 `session_comparison` 落库；
  `-readerCaseProbe` 实测 `ZREADERCASE` 1 行（helped · prac_action）。
- 残留：设置页无障碍 hit area/contrast 告警、ShareLink 自动化挂起、L1/防回声仅 Core 测试、
  真实供应商/CloudKit/真机语音未验。报告 `docs/qa/REPORT-2026-12-22-v09.md`。

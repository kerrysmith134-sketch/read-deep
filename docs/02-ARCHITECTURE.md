# iOS 本地优先架构 v0.2：读透 ReadDeep

| 项 | 内容 |
|---|---|
| 版本 | v0.2（2026-12-09 修订：v0.5.3 A 类回应） |
| 日期 | 2026-12-09 |
| 取代 | 16 架构（Web / 服务器，已归档） |
| 方向 | iPhone 原生、本地优先、CloudKit 私有库同步、**无自建服务器** |
| 对应 PRD | [v0.5.3](01-PRD.md)（方法论增补见顶部说明） |

> **2026-12-09 已确认**：iOS 18+ 原生；Core Data + CloudKit；**外部试点 BYOK；共享 Key 仅内部；MVP 不做 CloudKit 公共库**；最多 2 本在读；阅读目标一行可选；已确认卡可编辑 + 版本；**方法论引擎 P0；自学习 L1–L3；体裁标签可选**；无硬截止。
>
> **v0.5.3 修订**：外部试点只 BYOK；CloudKit 公共库分析移出 MVP；CardVersion 改不可变节点；AI 输出改 JSON；书目 M0 500 本；语音判断端上能力。见 [PRD v0.5.3](01-PRD.md) §0.7。
>
> **v0.2 修订说明**：本文与 [PRD v0.5.3](01-PRD.md) 冲突时，以 PRD v0.5.3 为准。主要变更：AI 默认接入、共享 Key 风险、在读上限、阅读目标、卡片编辑/版本、反馈、Onboarding。
>
> **2026-12-09 增补（对应 PRD v0.5.3）**：方法论引擎（6 个 GenreProfile / 110 条招式 / rubric / 失败分类 / 120 条分层评测）、`CoachNote`、Prompt 组装、L1–L3 学习闭环，见 [PRD v0.5.3](01-PRD.md) §4、[方法论引擎 v0.2](04-METHODOLOGY.md) 与 [类型化方法论 v0.1](05-GENRE-METHODOLOGY.md)。本文已补实体与上下文，未展开的实现细节以 PRD v0.5.3 为准。

> **一句话**：**App 自己就是数据库**。所有读写先落本地，iCloud 只负责把同一账号的设备对齐；没有 API 服务器、没有账号系统、没有云数据库。AI 由用户自带 Key 直连（共享 Key 仅内部开发），语音用 Apple Speech，书目随包内置。

---

## 0. 结论速览

| 层 | 选择 | 理由 |
|---|---|---|
| 平台 | iOS 18+，Swift 6，SwiftUI | 只做 iPhone；放弃 Web/微信/Android 首版 |
| 本地存储 | **Core Data + `NSPersistentCloudKitContainer`** | 同步成熟、冲突与迁移可控；SwiftData 仍有 CloudKit 粗糙处 |
| 同步 | CloudKit **私有库**（用户自己的 iCloud） | 无账号系统、无服务端、Apple 托管加密 |
| AI | **外部试点 BYOK；共享 Key 仅内部开发** | 零服务器；Key 可被提取，不进外部包；公开前网关/每用户 Key |
| 语音 | `Speech` 框架，优先端上识别 | 无 ASR 成本、可离线；失败退回输入法听写 |
| 书目 | 随包 `catalog.json`（M0 500 本）+ 预计算拼音 | 无搜索服务；内容运营前置 |
| 分析 | **MVP 只做本地事件 + 用户主动导出**；不上传 CloudKit 公共库 | 无服务端；避免 Public Database 权限/生命周期问题 |
| 分发 | 内部 TestFlight（≤100 人，免 Beta 审核） | 10–20 人试点足够；公开上架后置 |
| 服务端 | **无** | 不部署、不运维、不买云 |

**明确不做**：Android、Web/PWA、微信内置浏览器、手机号账号体系、自建 API、远程埋点 SDK、推送运营、社交（已后置）。

---

## 1. 与原方案（16 号文档）的差异

| 维度 | 原方案 | 新方案 | 影响 |
|---|---|---|---|
| 平台 | Web PWA + 微信兼容 | iOS 18+ 原生 | 放弃 Android / 微信首版；触达变窄 |
| 数据 | PostgreSQL（RDS） | Core Data（本地） | 无数据库运维；迁移/备份逻辑进 App |
| 同步 | 自建 API | CloudKit 私有库 | 无账号/鉴权/服务端；最终一致而非实时 |
| AI | 服务端代理 + 供应商切换 | 用户自带 Key 直连 | 零服务器；用户需有 API Key |
| 语音 | 阿里云 ASR | Apple Speech | 无 ASR 账单；离线包/权限/准确率要测 |
| 书目 | 服务端 `pg_trgm` | 随包 JSON + 内存排序 | M0 500 本，2,000 后置 |
| 分析 | 服务端事件表 | 本地事件 + 用户主动导出（MVP 不上传） | 无自建服务端；质量靠评测+访谈 |
| 删除 | 服务端删除扇出 | 本地删除 + CloudKit 同步 | iCloud 备份边界由 Apple 管理 |
| 分发 | 域名 + ICP | TestFlight / App Store | 需 Apple Developer 账号与审核 |
| 成本 | 云主机 + RDS + LLM | 仅 LLM（用户付） | 固定成本接近 0 |

---

## 2. 必须先接受的五个硬约束

1. **只覆盖 iPhone。** 首版没有 Android、没有微信里点开即用。首发人群（一线城市 25–35 岁深度读者）iPhone 占比不低，但总量受限；这是主动选择的细分，不是遗漏。
2. **大陆没有可用的 Apple 系统模型。** 截至 2026-12 的公开信息，Apple Intelligence（含 Foundation Models 的端上/Private Cloud Compute）在中国大陆仍待监管批准，不能作为默认 AI 路径。AI 必须走第三方 API：要么用户自带 Key，要么一个极简代理。
3. **没有服务端 = 没有自建后端、没有服务端审核/限流。** 能做的只有 CloudKit 去内容化事件（无对话内容、伪匿名）；做不了的是实时看板与服务端风控。试点指标靠 CloudKit 事件 + 访谈，本地导出兜底。
4. **iCloud 同步是最终一致，不是实时。** 同账号多设备最终对齐；属性冲突 Last-Writer-Wins；CardVersion 不可变、并发保留双方；删除用 tombstone；iCloud 备份可能保留已删数据一段时间。
5. **公开上架有额外门槛。** App Store 审核、隐私清单、年龄分级；中国区公开上架还需要 APP 备案/ICP。**试点走内部 TestFlight 可以绕开公开上架流程，但不能绕开对测试者的告知与同意。**

---

## 3. 架构

```
┌──────────────────────────────────────────────┐
│                iPhone App（SwiftUI）          │
│                                              │
│  Features: 书架 / 会话 / 思考卡 / 回看 / 设置   │
│  Domain:   StageMachine / ContextBuilder /     │
│            Guard / CardDraft / SearchRank      │
│  Services: LLMClient(BYOK) / Speech / Catalog  │
│            / Analytics / Export                │
│                                              │
│  ┌────────────────────────────────────────┐  │
│  │ Core Data（本地唯一真相）                 │  │
│  │  viewContext + backgroundContext        │  │
│  └───────────────┬────────────────────────┘  │
└──────────────────┼───────────────────────────┘
                   │ NSPersistentCloudKitContainer
                   ▼
        ┌──────────────────────┐
        │ CloudKit 私有库       │  用户自己的 iCloud
        │ （Apple 托管、加密）   │  同账号设备自动对齐
        └──────────────────────┘

  外部直连（无中间服务器）：
  App ──HTTPS──> DeepSeek / Qwen / Moonshot / SiliconFlow
  App ──HTTPS──> Open Library（仅可选 ISBN 补全）
```

**一次陪读**

1. 用户输入 → 先写本地 `Turn(role=user)` → 立即返回 UI。
2. `ContextBuilder` 组装 L0 上下文（目标 + 最近 6 轮 + ≤3 张授权旧卡）。
3. `LLMClient` 直连用户配置的模型，SSE 流式返回。
4. 服务端（此时是 App 自己）缓冲首行阶段标签、校验后剥离；结束时写 `Turn(role=assistant, status=complete)`。
5. 结束会话 → 本地生成思考卡草稿（可调用同一模型，结构化输出）→ 用户确认 → `ThoughtCard(version=1)` + `CardVersion` 快照。
6. Core Data 保存后，`NSPersistentCloudKitContainer` 在后台同步；UI 不等待网络。

---

## 4. 技术栈

| 层 | 选型 | 版本基线 | 说明 |
|---|---|---|---|
| 语言 | Swift | 6.x（strict concurrency） | `async/await`、actors |
| UI | SwiftUI | iOS 18+ | `@Observable`、NavigationStack、Canvas |
| 本地库 | Core Data | iOS 18+ | `NSPersistentCloudKitContainer` |
| 同步 | CloudKit | 私有库 | 默认 zone；无共享 |
| 网络 | URLSession | — | `bytes(for:)` 解析 SSE |
| 语音 | Speech + AVFoundation | iOS 18+；iOS 26 可用 `SpeechAnalyzer` | 优先端上识别 |
| 密钥 | Keychain | — | `AfterFirstUnlockThisDeviceOnly` |
| 日志 | OSLog | — | 不记录 Key、不记录完整对话 |
| 测试 | Swift Testing + XCUITest | — | 单测 + 关键路径 UI 测试 |
| 构建/分发 | Xcode 26 + TestFlight | — | 本地 archive；可选 Xcode Cloud |
| 设计 | 原型令牌移植 | — | 纸色/墨色/赭色、宋体标题、暗色模式 |

**放弃的替代**

| 方案 | 放弃原因 |
|---|---|
| SwiftData | 写法更快，但 CloudKit 同步在 iOS 26 有 BAD_REQUEST/中断报告；迁移能力弱。数据是用户思考档案，优先稳定 |
| Realm / Atlas Device Sync | Device Sync 已停止维护，不适合新项目 |
| GRDB + 自写 CloudKit 同步 | 同步引擎工作量 ≥2 周，不值得在首版自写 |
| React Native / Flutter | 仍要写原生同步与 Speech；多一层运行时 |
| Web/PWA | 无法可靠使用 iCloud 同步；上一版方案已否决 |
| 自建后端 | 与"不要复杂服务器"直接冲突 |

---

## 5. 本地数据与 iCloud 同步

### 5.1 为什么是 Core Data，不是 SwiftData

| 维度 | Core Data + CloudKit | SwiftData + CloudKit |
|---|---|---|
| 同步成熟度 | 多年生产验证，`NSPersistentCloudKitContainer` | 新，iOS 26 仍有同步回归报告 |
| 迁移 | 版本化模型、轻量/自定义迁移 | 迁移能力有限，CloudKit 下更受限 |
| 冲突 | 可设 merge policy、可读冲突 | 自动化程度高，可控性弱 |
| 代码量 | 多（NSManagedObject 子类/属性） | 少（`@Model`） |
| 适合 | 数据珍贵、要长期演进 | 原型、简单 schema |

**决策：Core Data（2026-12-09 已确认）。** 用 `NSManagedObject` 子类 + 轻量封装（Repository），不把 `NSManagedObject` 泄漏到 SwiftUI 视图。

### 5.2 CloudKit 对模型的硬约束

- 所有属性必须 optional 或有默认值；
- 不能用唯一约束（`@Attribute(.unique)` / Core Data uniqueness constraints）；
- 关系必须 optional，并且有反向关系；
- 不支持有序关系（用 `sortIndex: Int`）；
- 不支持 `NSAttributedString` 等类型；JSON 用 `String` 存，避免 `Transformable` 的兼容问题；
- 单条记录 ≤1MB（长文本截断/分片；单轮内容上限 10k 字）；
- **CloudKit 生产 schema 只能增量演进**：不能删字段/改类型；上线前把字段设计一次到位，变更用新字段 + 迁移。

### 5.3 实体（本地）

| 实体 | 关键字段 | 说明 |
|---|---|---|
| `Book` | id, title, titleNorm, author, authorNorm, isbn, publisher, year, workKey, pinyin, pinyinInitials, hotScore, coverMode, genre, subgenre, source, sourceId | 全局书目，随包导入；genre/subgenre 不进 Prompt |
| `BookAlias` | id, bookID, alias, aliasNorm, pinyin | 2 字书名/俗称 |
| `BookChapter` | id, bookID, idx, title, source | 每本 ≤200 章 |
| `ShelfEntry` | id, bookID, status, progressChapter, lastOpenedAt, startedAt, finishedAt, deletedAt | 想读/在读/读完；**在读 ≤2** |
| `ReadingGoal` | id, bookID, objective, focusQuestion, status, createdAt | 陪读开场一行目标；可跳过 |
| `ReadingSession` | id, goalID, chapterLabel, stage, stageHistoryJSON, status, memoryCardIDsJSON, mode, secondaryLens, coachVersion, startedAt, endedAt, retentionExpiresAt | 会话；mode 为阅读模式 |
| `Turn` | id, sessionID, role, content, sourceType, profile, stage, moveID, model, keySource, coachVersion, promptVersion, tokensIn, tokensOut, latencyMs, status, retentionExpiresAt, createdAt | 追加写，不改 |
| `ThoughtCard` | id, bookID, sessionID, 5 fields, sourceTurnIDsJSON, provenanceJSON, version, status, visibility, confirmedAt, deletedAt | 草稿/正式同表；确认后可编辑 |
| `CardVersion` | versionID, cardID, parentVersionID, contentHash, snapshotJSON, deviceID, editedBy, createdAt | 不可变版本节点；并发保留双方 |
| `ReviewEvent` | id, cardID, cardVersion, stance, note, createdAt | 四态表态 |
| `WeeklyReview` | id, periodStart, periodEnd, contentJSON, sourceCardIDsJSON, createdAt | 按需生成 |
| `MemoryGrant` | id, cardID, purpose, enabled, createdAt, revokedAt | 逐卡授权 |
| `SafetyEvent` | id, sessionID, turnID, category, status, note, createdAt | 本地安全记录 |
| `FeedbackEvent` | id, sessionID, turnID, signal, reasonTagsJSON, note, stance, model, coachVersion, moveID, failureID, createdAt | 每轮反馈：帮到了/没接住/太像讲课/跳过；本地保存 |
| `ReaderCase` | id, turnID, sessionID, profile, stage, stance, moveID, situationSummary, signal, outcome, consent, createdAt | 本读者的“情境→动作→反馈”案例；本地检索；可删 |
| `CoachNote` | id, text, source, sourceTurnIDsJSON, status, enabled, createdAt, updatedAt | 用户可见名「陪读偏好」；≤3 条进上下文；默认关闭 |
| `DeletionTombstone` | id, entityType, entityID, deviceID, deletedAt, sequence | 删除墓碑；防旧设备复活 |
| `AnalyticsEvent` | id, name, propsJSON, schemaVersion, clientTS | 本地埋点 |

**不建**：`User`、`AuthSession`、`Otp`、`AuditLog`、`DeletionRequest`、`ExportRequest`、`IdempotencyKey`、`FeatureFlag`、`UserConsent`。

### 5.3.1 反馈—学习闭环（设计）

静态问题库只是先验；每个读者要有自己的案例库。

```
Turn + FeedbackEvent
  → ReaderCase（本读者：情境 → stance/move → 反馈）
  → 下一轮本地检索：2 条正例 + 2 条负例 + ≤3 条已确认偏好
  → 注入 Prompt 的 [Reader Library]，只作偏好，不带旧书内容
  → 用户确认后才变成 CoachNote
  → 用户主动导出/同意 → 脱敏 → 人工整理 MethodCase
  → 方法版本 coach-v1.x 随 App/方法包发布
```

- **本地优先**：`ReaderCase` 默认只在本机/私有 iCloud；不进入公共库；可单条删除、全部关闭。
- **检索**：端上 BM25/关键词/轻量 embedding 均可；MVP 先用关键词 + profile/stage/mode 过滤，避免引入向量库。
- **不做**：自动上传原始对话、自动改 Prompt、在线 fine-tune、按点赞热度排序系统库。
- **MethodCase** 是随包/方法包资源，不是 Core Data 实体；带来源、同意标记、版本号。
- 详细规则见 [`coach/feedback-learning-loop-v0.1.md`](coach/feedback-learning-loop-v0.1.md)。

**Prompt 注入示例**：

```text
[Reader Library]
+ 当他说“太理想”时，先接住“离现实太远”，再问一个具体代价；他说“看到了”。
- 当他说“记不住”时，问“这份材料是谁写的”；他说“废话/答非所问”。
偏好：先接情绪，再给一个具体入口；不要问作者背景。
```

**设置不入库**：Provider、模型、预算阈值、隐私同意版本等放 `UserDefaults`；**BYOK** 放 Keychain；**共享 Agnes Key** 放 App 配置（非秘密，可随版本轮换）。

### 5.4 同步、冲突、删除

**写入顺序**：本地 `viewContext` 保存 → UI 完成 → CloudKit 后台同步。任何页面都不等待网络。

**配置**：

```swift
let container = NSPersistentCloudKitContainer(name: "ReadDeep")
let desc = container.persistentStoreDescriptions.first!
desc.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
desc.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
container.loadPersistentStores { _, error in ... }
container.viewContext.automaticallyMergesChangesFromParent = true
container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
```

**冲突策略**：

- **追加写实体**（`Turn`、`CardVersion`、`ReviewEvent`、`AnalyticsEvent`、`SafetyEvent`）：UUID 主键，不修改，不存在冲突。
- **可变实体**（`ShelfEntry`、`ReadingGoal`、`ThoughtCard`、`MemoryGrant`）：按属性 Last-Writer-Wins；卡片正文编辑前先写 `CardVersion`。
- **CardVersion 并发**：两台设备从 v1 各自生成 v2（versionID 不同、parentVersionID=v1、contentHash 不同）；不按时间覆盖，保留双方，提示用户选择/合并；`ReviewEvent` 绑 `versionID`。
- **删除**：软删除 `deletedAt` + 30 天可恢复；`DeletionTombstone` 单调递增；到期硬删并同步；旧设备重传不复活；离线边界在隐私说明承认。
- **保留期**：`Turn` 90 天（`retentionExpiresAt`），到期本地硬删并同步删除；`AnalyticsEvent` 13 个月；`SafetyEvent` 180 天。

**同步状态 UI**：监听 `NSPersistentCloudKitContainer.eventChangedNotification`，显示"已同步 / 同步中 / 离线 / iCloud 未登录"。`CKContainer.default().accountStatus` 判断可用性；未登录时进入**本地模式**，全部功能可用（除跨设备同步），顶部提示。

**多设备测试**：两台真机、同一 Apple ID、CloudKit **Production** 环境；开飞行模式改数据 → 联网 → 核对合并结果；删除/恢复各测一轮。CloudKit 开发环境（Xcode 直跑）与生产环境（TestFlight）行为不同，必须分别验证。

### 5.5 迁移与 schema 发布

- 使用版本化 `.xcdatamodeld`；优先轻量迁移；破坏性变更写自定义迁移并备份。
- 上线前在 CloudKit Console 把 schema **Deploy 到 Production**；否则 TestFlight 用户无法同步。
- 每次新增字段：先在开发环境验证 → 部署生产 → 再发 TestFlight。

### 5.6 搜索

- 500 本书直接 `NSFetchRequest` + 规范化字段；排序在 Swift 内存完成（exact > prefix > 拼音 > 热度）。
- `titleNorm`/`aliasNorm` 在构建书目时用 Python 预计算（NFKC、去标点、小写、繁转简），App 不做繁简转换。
- 2 字书名靠别名/拼音命中；未命中提示"加作者名，或填 ISBN"。

---

## 6. AI 接入

> **v0.5.3 决定**：外部 TestFlight 试点**只 BYOK**；共享 Key 只进内部开发包，不对外分发；公开上架前做薄网关或每用户 Key。原"默认共享免费 Key"方案作废。

### 6.1 选型：外部试点 BYOK；共享 Key 仅内部开发

| 方案 | 服务器 | 谁付费 | 大陆 | 体验 | 结论 |
|---|---|---|---|---|---|
| **外部试点 BYOK** | 无 | 用户 | ✅ | 需 Key、按量付费 | **采用** |
| 内部开发共享 Key | 无 | 读透 | 以实际连通为准 | 零配置 | **仅内部** |
| 薄网关 | 一个云函数 | 读透 | ✅ | 零配置、可控、可隐藏 Key | **公开前二选一** |
| Apple Foundation Models / PCC | 无 | 免费/限额 | ❌ 暂不可用* | 最好 | 海外版再评估 |
| 随包端上小模型 | 无 | 免费 | ✅ | 零 Key，但质量/体积受限 | 后续离线兜底 |
| 自建后端 | 完整服务 | 团队 | ✅ | 最好 | 与方向冲突，不做 |

（\* W1 在目标 iPhone / Apple ID 上真机复核；若届时已开放，可加为"免费/离线"层，不作为唯一路径。）

**为什么外部试点不用共享 Key**：Key 打进客户端可被提取；本地 30 次限制可绕过；没有全局限流；Agnes 官方明确要求不要把 Key 放前端。继续用共享 Key 做外部试点，风险不可控。

**内部开发共享 Key 的约束**：放构建配置/环境变量；不写公开仓库；不写日志；不对外分发；发现泄漏即轮换；不写进 Onboarding/隐私承诺。

**公开上架前（M6）二选一**：薄网关（Key 托管/限流/额度/转发，不存正文）或每用户 Key。

**Provider 预设**（示例，发版前核对）：

| Provider | Base URL | 默认模型 | 备注 |
|---|---|---|---|
| Agnes | `https://apihub.agnes-ai.com/v1` | `agnes-3.0-flash` | 可选 BYOK；OpenAI 兼容；RPM 限制 |
| 智谱 | `https://open.bigmodel.cn/api/paas/v4` | `glm-4-flash` | 免费档；注册后创建 Key |
| 通义千问 | `https://dashscope.aliyuncs.com/compatible-mode/v1` | `qwen-plus` | 有免费额度 |
| DeepSeek | `https://api.deepseek.com` | `deepseek-chat` | 便宜、质量稳，按量付费 |
| Moonshot | `https://api.moonshot.cn/v1` | `moonshot-v1-8k` | 按量付费 |
| SiliconFlow | `https://api.siliconflow.cn/v1` | `Qwen/Qwen2.5-7B-Instruct` | 部分模型免费 |
| 自定义 | 用户填 | 用户填 | OpenAI 兼容即可 |

### 6.2 BYOK 配置与 Onboarding

**Onboarding（3 屏，详见 PRD v0.5.3 §3.4）**：

1. 边界：不替读、不判对错、只追问；
2. 数据与 AI：本地 + iCloud；对话发给你选择的供应商；具体条款以供应商为准；可导出/删除；
3. AI 接入：**「自己的 Key」**（Agnes / 智谱 / DeepSeek / 通义 / Moonshot / SiliconFlow / 自定义）；测试连接；稍后配置。
   - 外部包不出现"读透免费额度"。
   - 选 BYOK：Provider / Base URL / Model / Key → "测试连接"（最小请求，校验 401/402/429/超时）。
   - 稍后配置：书架、写卡、回看、导出可用；AI 入口显示"配置模型后可用"。

**Key 存储**：

- **BYOK**：Keychain `kSecClassGenericPassword`，service `com.readdeep.llm`；`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`；默认不 iCloud 同步。
- **共享 Key（仅内部）**：构建配置/环境变量；不是秘密；不写 Keychain 假装安全；可轮换。
- 任何日志、崩溃上报、导出都不得包含 Key；请求头只在内存中出现。

**仅记录模式**：没有 Key 也能用书架、写卡、回看、导出；AI 入口显示"配置模型后可用"。

**试点支持**：给 10–20 名测试者一页图文教程（注册 → 创建 Key → 粘贴）+ 5 分钟配置电话；不把"必须自己申请 Key"藏起来，也不承诺零配置。

### 6.3 请求、流式与失败### 6.3 请求、流式与失败

```
POST {userBaseURL}/chat/completions
Authorization: Bearer {userKey}
{ model, messages, stream: true, temperature: 0.6, max_tokens: 300 }
```

- Swift：`URLSession.shared.bytes(for:)` → 逐行解析 `data:`，`[DONE]` 结束；`AsyncThrowingStream` 向上暴露。
- 超时：首 token 15s，整轮 90s；用户可取消。
- 失败映射：401 Key 无效、402 余额不足、429 限流、5xx 重试一次、网络错误提示切换网络。
- 先写用户 `Turn` 再请求；assistant 在完成时落库（`status=complete`）；取消/失败写 `failed/stopped`，保留已生成部分。
- 重试复用同一用户 Turn，不重复写；本地生成 `turnID` 做幂等。

### 6.4 上下文、阶段机、护栏（与 PRD v0.5.3 一致）

- **L0**：不传书名/作者/章节/全文；只传目标、最近 6 轮、≤3 张授权旧卡、≤3 条用户开启的陪读偏好、`genre`/`subgenre`/`mode` 三个短标签。
- **阶段机**：`retell → clarify → reason → challenge → transfer → internalize`，只允许相邻/规定转移；模型 JSON 的 `stage` 建议，App 校验；非法则保持原阶段/换安全招式。
- **单问约束**：`question` 启发式单问（多问号/并列连词）重生成一次；仍多则只留一个主要问题；语义单问由 120 评测保证。
- **禁用**："作者认为/这一章/原文/第 X 页/你已经理解了"；命中重生成一次。
- **方法论**：Prompt 按 System / **Profile** / Methodology / Context / Task / Guard 组装；每轮 3–5 条候选招式；输出 **JSON** `{profile, stage, move_id, acknowledgment, question, stop}`；App 校验字段/权限/单问语义/是否跨体裁，并记录 `coachVersion`/`moveID`。详见 PRD v0.5.3 §4.0 与 22/23 号文档。
- **思考卡**：结构化生成 5 个字段 + `sourceTurnIDs` 数组；优先用 `response_format: json_object`，不支持则提示词约束 + 解析失败重试；校验 turn 属于本会话且为 user，否则丢弃字段；草稿需用户确认才入档。
- **卡片标题**：优先取用户原话（`我的表达`），不把 AI 整理的「当前判断」自动设为标题。
- **编辑/版本**：已确认卡编辑保存时生成不可变 `CardVersion(versionID, parentVersionID, contentHash, deviceID)`；并发保留双方，不按时间覆盖；`ReviewEvent` 绑 `versionID`。
- **Prompt 版本**：`Resources/Prompts/coach-v1.md`，SHA-256 写入 `Turn.promptVersion`。

### 6.5 成本与限额（本地）

- 每次请求记录 `tokensIn/Out`、`latency`、`model`、`keySource`；无 usage 时按字符估算。
- 共享 Key 只用于内部开发，不进外部包；不设置面向用户的免费次数。
- BYOK：设置页显示"本月估算花费"，切换到付费模型时提示单价。
- 日预算阈值提醒（默认 ¥5/天，用户可改）。
- 轮数上限：单会话 40 轮；单轮输入 6k token、输出 300 token。
- 不做服务端限流；额度由用户自己的 API 账户控制。

### 6.6 评测

- `scripts/eval.py` 读取同一份 `coach-v1.md` 与 `evals/cases/*.yaml`，用内部测试 Key 或自己的 Key 跑 120 条分层用例。
- 指标：书籍事实越界率、单轮多问率、停止遵循率、卡片字段溯源合法率、原意保真度。
- 发版前本地跑；不放进 CI（macOS runner 成本高，且评测要真实模型额度）。

---

## 7. 语音

| 环境 | 能力 | 策略 |
|---|---|---|
| iOS 18+ | `SFSpeechRecognizer` + `requiresOnDeviceRecognition` | 优先端上；模型未下载则提示/退回在线 |
| iOS 26+ | `SpeechAnalyzer` / `SpeechTranscriber` | 更稳的长音频识别，作为增强 |
| 离线模型缺失 | 端上识别不可用 | 允许在线识别（需告知），或输入法听写 |
| 权限拒绝 | 麦克风/语音识别 | 文本输入，不阻塞 |

- iOS 18–25：`SFSpeechRecognizer`；先判断 `supportsOnDeviceRecognition`，不能只设 `requiresOnDeviceRecognition = true`；
- iOS 26+：评估 `SpeechAnalyzer`，不作所有设备统一能力；
- 录音 ≤60 秒；实时显示波形与部分转写；停止后展示完整文本，**用户编辑确认后才发送**；
- 离线中文模型缺失：明确提示；在线识别单独确认，不静默切换；
- 权限拒绝/识别失败：保留文字输入，不阻塞。
- 原始音频只写临时文件，转写完成即删；不做长期保存。
- `Info.plist`：`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`，文案写明用途与是否端上。
- 常见坑：`supportsOnDeviceRecognition == true` 不代表模型已下载；错误 1101 需引导去"设置 → Siri 与搜索 → 语言"下载，或退回在线/键盘听写。
- 真机矩阵：iPhone 13/15/17、iOS 18/26、普通话/带口音、安静/嘈杂。

---

## 8. 书目

- `Resources/catalog.json`：**M0 500 本**；2,000 本后置；字段 `title, author, aliases, isbn, publisher, year, workKey, pinyin, pinyinInitials, hotScore, chapters?`。
- 首次启动后台导入 Core Data；导入完成前书架可用空态，搜索禁用并提示"书目准备中"。
- `scripts/build_catalog.py`：从 CSV/JSON 生成，预计算拼音、繁简、标点归一化；输出体积控制在 ~2MB。
- 封面：SwiftUI 排版封面（书名 + 作者 + 由 `workKey` 哈希决定的纸色/赭色），不使用出版社图片，规避版权与加载成本。
- ISBN 补全（可选）：直连 `https://openlibrary.org/isbn/{isbn}.json`，3s 超时，结果写 `Book` 并缓存；失败允许只填书名。**不做标题搜索**（承接 15 号实测：错书率太高）。
- 内容运营：500 本约 3–4 人天；2,000 本验证需求后再扩。

---

## 9. 隐私、合规、分发

| 项 | 做法 |
|---|---|
| 数据位置 | 本地 + 用户自己的 iCloud 私有库；数据不经过开发者服务器 |
| 本地加密 | `NSFileProtectionComplete`；Keychain 存 Key |
| iCloud 加密 | CloudKit 私有库由 Apple 加密；用户开启"高级数据保护"时部分类别端到端；**不宣称默认端到端** |
| 隐私政策 | 写明：存什么、存在 iCloud、AI 请求发给哪家模型、保留期、删除/导出方式 |
| 删除 | 单卡/单书/全部数据；本地删除 + CloudKit 同步删除；iCloud 备份可能保留一段时间（Apple 管理） |
| 导出 | Markdown + JSON；`ShareLink`/文件 App；不经过服务器。**iCloud 同步不是备份**，本地导出才是 |
| 分析 | **本地事件 + 用户主动导出**；不上传公共库；无第三方 SDK |
| 隐私清单 | `PrivacyInfo.xcprivacy`：不跟踪；声明用户内容/诊断等类型（待法务确认） |
| 加密合规 | 仅标准 HTTPS → `ITSAppUsesNonExemptEncryption = NO` |
| 年龄分级 | 建议 17+（成人向 AI 对话）；待审核与法务确认 |
| AI 内容 | 草稿标注"AI 整理"；导出文件含生成说明；系统提示 + 输出护栏；"反馈/举报"入口（邮件，用户确认后附片段） |
| AI 请求的数据流向 | 对话内容会发给用户配置的模型供应商；首次使用需明确告知并确认；**不要宣称"数据不出设备"** |
| 中国区公开上架 | 需 APP 备案/ICP；图书/出版类目可能触发额外资质；生成式 AI 合规需法务判断 → **先 TestFlight，不公开上架** |
| 试点分发 | 内部 TestFlight：≤100 人、无需 Beta 审核；测试者需 App Store Connect 账号并知情同意；Apple Developer Program $99/年 |

> **重要**：没有服务端不等于没有合规义务。测试者的对话仍可能包含个人信息；AI 请求会发给第三方模型供应商（用户自己的账号）。隐私政策与测试者告知必须写清楚。

---

### 9.1 本地事件与导出（MVP）

**v0.5.3 决定**：MVP **不做 CloudKit 公共库**。Public Database 的读权限、Creator 可见性、13 个月清理责任没有闭合；试点 10–20 人，不值得为此增加隐私与运维复杂度。

**MVP 做法**：

- 事件只写本地 `AnalyticsEvent`；字段：`eventID`、`name`、`schemaVersion`、`appVersion`、`osVersion`、`deviceClass`、`propsJSON`（≤1KB 白名单）、`installID`（随机 UUID，可重置）、`clientTS`；
- **不写**：对话内容、书名、作者、卡片正文、API Key、手机号、iCloud 用户 ID、精确位置；
- 用户主动导出：设置页「导出诊断事件」生成 JSON/Markdown，用户自己发给读透；不自动上传；
- 事件白名单：`app_open`、`onboarding_start`、`onboarding_key_success`、`onboarding_key_fail`、`shelf_add_success`、`reading_limit_hit`、`goal_set`、`goal_skip`、`session_start`、`turn_sent`、`session_finish`、`card_confirm`、`card_edit`、`card_review`、`voice_used`、`feedback_sent`、`ai_error`、`export_done`；
- `props` 只允许布尔/枚举/分桶数值（`error_code`、`model`、`latency_bucket`、`duration_bucket`）；
- 保留期：本地事件 13 个月，用户可清空；删除全部数据时一并删除。

**AI 质量不靠事件**：越界率、问题相关性、原意保真度、修复率，用固定评测集 + 用户明确授权的会话样本/访谈；不用去内容化事件推断。

**未来若做公共库**：单独评审权限、Creator 可见性、授权版本、清理执行人与验证方式；不把"只 create 不可 read"当作已保证的能力。

## 10. 排期（无硬截止，按里程碑）

> 2026-12-09 业务方说明：这是个人兴趣项目，**开发周期不是约束**。下面不排周数，只排“做完什么才算过门”；质量优先于速度。

| 里程碑 | 交付 | 过门标准 |
|---|---|---|
| M0 准备 | Apple Developer 账号、CloudKit container、TestFlight 组、隐私政策草稿、500 本书目种子 | 真机能装空白 App；CloudKit 控制台可见容器 |
| M1 骨架与 spike | 工程、Core Data 模型、同步骨架、设计令牌；**4 个 spike**：双机同步 + 并发编辑/删除、端上中文语音、BYOK 流式、CloudKit 私有库权限/冲突 | 四件事各有一台真机证据；并发不丢版本；不通过就换方案 |
| M2 书架与首次启动 | Onboarding、BYOK 配置、书目导入/搜索、加书、2 本在读、目标行、陪读壳、阶段机、错误恢复 | 2 分钟内加书；第 3 本在读有明确选择；AI 不讲书；断网/断流可重试、不丢输入 |
| M3 卡片与回看 | 思考卡草稿/确认/版本、档案、记忆授权、四态回看、Markdown 导出 | 未确认不入档；字段溯源合法；删卡删除可验证 |
| M4 语音与安全 | Apple Speech（端上/在线判断）、安全话术、本地事件、设置页 | 真机矩阵通过；语音转写需确认才发送；事件不上传 |
| M5 内部试点 | 10–20 人 TestFlight（外部包不含共享 Key）、每周访谈、修复 | 形成复用/价值/成本/风险数据；决定继续/调整/停止 |
| M6 公开准备（可选） | 薄网关或每用户 Key、App Store 素材、隐私清单、中国区备案评估 | 法务与审核项清零后再提交 |

**顺序原则**：M1 的四个 spike 不过，不进入 M2；M5 的试点数据不足以支持判断，不进入 M6。

## 11. 对 PRD v0.3 的影响（已落地到 v0.4，保留作变更记录）

| PRD 位置 | 原文 | 需要改成 |
|---|---|---|
| 头部"目标平台" | 移动 Web 优先，兼容微信内置浏览器 | iOS 18+ 原生；Android/Web 后置 |
| §2.1 首次使用 | 创建账号/目标 | 无账号；iCloud 可用则同步，否则本地模式 |
| §3.1 P0-03 | 语音转文字，外部 ASR | Apple Speech；端上优先；编辑确认后发送 |
| §3.1 P0-06 | 服务端记忆授权/导出/删除 | 本地逐卡授权；本地导出；删除 + iCloud 同步 |
| §3.1 P0-07 | 服务端限流/审计 | 本地配额；无服务端审计；举报走邮件 |
| §3.1 P0-08 | 服务端事件与成本 | 本地事件 + 用户主动导出；成本按用户 Key 估算 |
| §3.1 P0-09 | 服务端书目搜索 | M0 500 本；2,000 后置；ISBN 可选补全 |
| §6 数据分类 | 服务端保留 90 天 | 本地 + iCloud；保留期由 App 清理 |
| §10 技术与数据 | API、Postgres、SSE 服务端 | 本地 Core Data、CloudKit、直连模型 |
| §11 非功能 | 服务端 SLO/并发 | App 启动/滚动/流式延迟；同步最终一致 |
| §12 合规 | 生成式 AI 服务/日志 | iCloud、App Store、中国区备案、AI 供应商 |
| §13 里程碑 | Web 5 周 | iOS 里程碑制，不设硬周数 |
| §9 指标 | 服务端事件计算 | 本地事件 + 访谈；部分指标降级为定性 |

---

## 12. 风险

| 风险 | 概率 | 影响 | 应对 |
|---|---|---|---|
| iOS-only 触达不足 | 高 | 增长 | 首版接受；PMF 后评估 Android/Web |
| BYOK 配置门槛/供应商限流 | 中 | 首开体验 | 图文引导、5 分钟电话、仅记录模式、多供应商 |
| 内部共享 Key 泄漏 | 低 | 成本 | 只进内部包、轮换、不对外分发 |
| 方法论不足/评测过拟合 | 中 | 体验同质化 | playbook + 120 eval + holdout；试点访谈；每版只改 1–2 个变量 |
| 陪读偏好被当"监视" | 中 | 信任 | AI 只提议；用户确认才保存；默认关闭；可见/可改/可删 |
| 跨体裁问法 | 高 | 体验崩塌 | profile 过滤招式；跨体裁错误硬红线；按 profile 盲评 |
| CloudKit 同步异常 | 中 | 数据信任 | W1 双机验证；Core Data；生产 schema 提前部署；保留本地导出 |
| Core Data 模型设计返工 | 中 | 迭代 | M1 先做双机同步 spike；字段一次设计到位；CloudKit 生产 schema 提前部署 |
| App Store 审核/AI 政策 | 中 | 上架 | 17+、举报入口、隐私政策；先 TestFlight |
| 中国区备案 | 中 | 公开上线 | 试点不公开；上架前 4–6 周启动 |
| 去内容化事件覆盖不足/权限配置失败 | 中 | 决策质量 | 公共库只 create 权限；本地队列；退回导出 + 每周访谈；关键指标配访谈 |
| BYOK 泄漏 | 低 | 用户损失 | Keychain、不写日志、不同步、可撤销 |
| 端上语音模型缺失/准确率 | 中 | 语音体验 | 在线识别/键盘听写兜底；真机矩阵 |
| iCloud 未登录 | 中 | 同步 | 本地模式 + 明确提示；不阻塞 |
| CloudKit schema 演进受限 | 中 | 迭代 | 字段一次设计到位；新增字段而非改类型 |
| Agnes 额度用尽/下线/限流 | 中 | 首开体验 | 预设可改 + 多 Provider + 402/429 时引导切换；评估第二供应商 |

---

## 13. 决策状态与剩余项

| # | 决策 | 推荐 | 备选 | 影响 |
|---|---|---|---|---|
| 1 | 默认 AI 接入 | **外部试点 BYOK；共享 Key 仅内部** ✅ v0.5.3 | 薄网关；每用户 Key；端上小模型 | 共享 Key 不进外部包；公开前网关 |
| 2 | 持久化 | **Core Data + CloudKit** ✅ 已确认 | SwiftData | 开发速度 vs 同步稳定 |
| 3 | 最低系统 | **iOS 18** | iOS 17（覆盖更广）/ iOS 26（可用新 Speech） | 覆盖与 API |
| 4 | 试点指标 | **本地事件 + 访谈 + 用户主动导出** ✅ v0.5.3 | CloudKit 公共库（后置）；Aptabase | 不做在线漏斗；质量靠评测+访谈 |
| 5 | 范围 | **主闭环；周复盘 P1/M4** ✅ v0.5.3 | 周复盘进 MVP | 周复盘不阻塞首轮陪读 |
| 6 | 平台 | **iOS-only（已定方向）** | 同时做 Web/Android | 触达与成本 |
| 7 | 在读上限 | **2 本** ✅ 已确认 | 1 本；多本 | 首页/书架/加书都要处理上限 |
| 8 | 阅读目标 | **陪读开场一行可选** ✅ 已确认 | 独立页；砍掉 | 低摩擦，给追问一个靶子 |
| 9 | 卡片编辑 | **可编辑 + 不可变 CardVersion 节点** ✅ v0.5.3 | 只读 | 并发保留双方版本，不按时间覆盖 |
| 10 | 方法论引擎 | **6 profile 基线 + 深度实用/哲学；110 招/120 eval** ✅ v0.5.3 | 只靠 Prompt | 当前 61/18 种子，未过 gate |
| 11 | 自学习边界 | **L1–L3；不做模型微调** ✅ 已确认 | LoRA/云端训练 | 隐私与样本量 |
| 12 | 类型与模式 | **genre/subgenre/mode 进 Prompt；不传书名/章节/全文** ✅ 已确认 | 只传 genre；不传 | 问法有体裁感，但不装懂书 |
| 14 | 混合体裁 | **1 主 profile + 最多 1 副镜头** ✅ 已确认 | 只允许单 profile | 哲学小说/科学史等 |
| 15 | AI 输出 | **JSON：profile/stage/move_id/acknowledgment/question/stop** ✅ v0.5.3 | 标签格式 | 结构校验 + 单问语义 |
| 16 | 书目 | **M0 500 本；2,000 后置** ✅ v0.5.3 | 2,000 首版 | 不阻塞核心陪读 |
| 13 | 书籍内容 | **MVP 书盲；v2 私有上传** ✅ 已确认 | MVP 接全文 | 版权/法务/工期 |

**签署**

| 角色 | 结论 | 日期 |
|---|---|---|
| 业务方 | 待签 | |
| 架构 | 待签 | |
| 法务（iCloud / App Store / AI） | 待签 | |
| UX（语音与离线路径） | 待签 | |

---

## 附录 A：工程结构

```text
ReadDeep/
├─ App/
│  ├─ ReadDeepApp.swift
│  ├─ RootView.swift
│  └─ AppContainer.swift            # Core Data + services 注入
├─ Features/
│  ├─ Shelf/  AddBook/  Session/  Cards/  Review/  Settings/
├─ Domain/
│  ├─ StageMachine.swift
│  ├─ ContextBuilder.swift
│  ├─ Guardrails.swift
│  ├─ CardDraftService.swift
│  └─ SearchRanker.swift
├─ Persistence/
│  ├─ ReadDeep.xcdatamodeld
│  ├─ PersistenceController.swift   # NSPersistentCloudKitContainer
│  ├─ Repositories/
│  └─ Migrations/
├─ Services/
│  ├─ AI/ (LLMClient, OpenAICompatibleClient, LLMSettings, KeychainStore)
│  ├─ Speech/ (SpeechRecognizer, AudioSession)
│  ├─ Catalog/ (CatalogImporter, CatalogSearch)
│  ├─ Analytics/ (EventLogger, ExportDiagnostics)
│  └─ Export/ (MarkdownExporter, JSONExporter)
├─ Resources/
│  ├─ catalog.json
│  ├─ Prompts/coach-v1.md
│  └─ Assets.xcassets
├─ Tests/
└─ scripts/ (build_catalog.py, eval.py)
```

## 附录 B：权限与 entitlements

- `NSSpeechRecognitionUsageDescription`
- `NSMicrophoneUsageDescription`
- iCloud：`com.apple.developer.icloud-container-identifiers` = `iCloud.com.readdeep.app`（示例，按实际 Bundle ID 定）
- `com.apple.developer.icloud-services` = `CloudKit`
- Push Notifications（CloudKit 静默同步需要）；`UIBackgroundModes` = `remote-notification`
- `ITSAppUsesNonExemptEncryption` = `NO`（仅标准 HTTPS）
- `PrivacyInfo.xcprivacy`：不跟踪；声明必要的数据类型

## 附录 C：外部依据（2026-12 核对）

- Apple WWDC26：Foundation Models 与 Private Cloud Compute（大陆暂不可用）  
  https://developer.apple.com/videos/play/wwdc2026/319/
- Apple Foundation Models 文档（iOS 26+）  
  https://developer.apple.com/documentation/foundationmodels
- SwiftData + CloudKit 在 iOS 26 的同步问题报告（开发者论坛）  
  https://developer.apple.com/forums/thread/811675
- TestFlight 内测/外测规则（内部 ≤100 人，免 Beta 审核）  
  https://developer.apple.com/testflight/
- 中国区 App Store 备案要求（公开上架）  
  https://developer.apple.com/cn/support/app-store-connect/

## 附录 D：变更记录

| 版本 | 日期 | 变更 | 作者 |
|---|---|---|---|
| v0.1 | 2026-12-09 | 首版：iOS 本地优先、CloudKit、BYOK、Apple Speech、随包书目、TestFlight 试点 | 架构 |

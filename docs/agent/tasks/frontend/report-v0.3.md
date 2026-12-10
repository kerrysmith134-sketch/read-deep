# frontend report v0.3 — 运行时切到 ReadDeepStore（SQLite）

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 计划 → [plan-v0.3.md](plan-v0.3.md)，过程 → [progress-v0.3.md](progress-v0.3.md)。
> **未 commit / 未 push**，改动全部留在工作区。

## 1. 交付（一句话）

书架 / 会话 / 卡片 / 陪读偏好从 App 内 Demo 仓库整体切到 Core 的 `ReadDeepStore`
（`Application Support/ReadDeep/readdeep.sqlite`），首次启动按协议 API 幂等播种，
重启后数据仍在；`DemoCatalog` 的中文题材标签映射到题库英文标签 + `ReadingMode`；
`-keychainProbe` 落出 `{"ok": …}` 取证文件。`Packages/**`、`project.yml` 未改。

## 2. 建库 / 播种 / 读写接线点（文件 + 行号）

### 2.1 建库

| 事项 | 位置 |
|---|---|
| 目录 `Application Support/ReadDeep`（`FileManager` 建目录） | `ios/ReadDeep/App/AppStore.swift:84` |
| 库名 `readdeep.sqlite` | `AppStore.swift:81` |
| `try await ReadDeepStore(mode: .onDisk(url:))` | `AppStore.swift:102` |
| 失败 → `try await ReadDeepStore(mode: .inMemory)` | `AppStore.swift:116` |
| 再失败 → `DemoBackend`（四个 Demo actor） | `AppStore.swift:73-76`、`AppStore.swift:126` |
| 降级必 toast（`StoreBackend.notice`） | `AppStore.swift:37-47`、`AppContainer.swift:245-263` |
| 启动流程 `bootstrap`（open → probe → seed → refresh → screenshot 路由） | `AppContainer.swift:227-242` |
| 建库不占主线程（`Task.detached`） | `AppContainer.swift:245-250` |

三态在 `StoreBackend`（`AppStore.swift:20-58`）里显式记录，报告与 toast 都能看出这次到底是
persistent / ephemeral / demo——不存在「悄悄退回 Demo」。

### 2.2 首次播种（幂等）

- 判定：`entries().isEmpty && cards(nil).isEmpty` → `AppContainer.swift:279-290`。
- 写入（全部协议 API，未碰 Core Data）：`AppContainer.swift:292-335`
  - 4 本书：`add` + `setStatus`（乡土中国 / 置身事内 `.reading`，活着 `.finished`，三体 `.wantToRead`）；
  - 1 个已结束会话 + 7 轮 user/assistant（`createSession` → `append` ×7 → `advanceStage` → `finish`）；
  - 2 张已确认卡（`saveDraft` + `confirmDraft`）+ 1 张草稿（`saveDraft`），三张都带 `bookID`
    （`DemoSeed.swift:56` 的 `confirmedCardSeedCount = 2`）；
  - 3 条 `CoachNoteSnapshot`（`coachNotes.save`）。
- `-empty` 启动参数仍跳过播种（`AppContainer.swift:233`）。

### 2.3 全量走 store

| 动作 | 接线点 |
|---|---|
| 加书（先 `add` 成想读，再 `setStatus`，捕获 `activeReadingLimitReached`） | `AppContainer.swift:564-586` |
| 状态切换 / 移出书架 | `AppContainer.swift:588-616` |
| 读到下一章 / 标为读完 | `AppContainer.swift:619-647` |
| 开会话 / 设目标 / 发一轮 / 结束 | `AppContainer.swift:664-698`、`699-744`、`685-697`、`888-908` |
| 候选（含 mode 回退） | `AppContainer.swift:745-773` |
| 卡片：暂存 / 确认 / 编辑 / 回看 / 删除 | `AppContainer.swift:910-917`、`919-948`、`962-976`、`978-996` |
| 偏好：开关 / 删除 / 新增 | `AppContainer.swift:1000-1025` |
| 清空数据（逐条 remove/deleteCard；会话无删入口，见 §5） | `AppContainer.swift:1051-1089` |
| 卡片按书过滤 | `AppContainer.swift:552-555`（`card.bookID ?? 内存 meta`） |

视图层没动接口：`app.entries` / `app.cards(forBookID:)` / `app.meta(for:)` / `app.entry(forBookID:)`
签名与语义保持不变，所以 `Features/**` 只改了 ShelfView 的首屏占位分支
（`ShelfView.swift:14-30`、`ShelfView.swift:136-150`）。

### 2.4 subgenre / mode 映射

- `GenreTagMap.subgenre`（`App/GenreTagMap.swift:23-33`）：精确表 + 复合词兜底
  （`小说/当代小说/现代小说/古典小说/外国小说/科幻 → fiction`、`诗/诗歌/诗集 → poetry`、
  `戏剧/话剧/剧本 → drama`），其余题材返回 **nil**（= 不收窄，避免把候选滤空）。
- `GenreTagMap.mode`（`:35-42`）：`fiction/drama → .character`、`poetry → .closeReading`，其他 nil。
- `coachProfile` 改为 `GenreTagMap.profile(for:)`（`AppContainer.swift:660-662`）。
- 空候选兜底：`candidatePlan` 若在前进 1–2 步的阶上没有候选，就用 **mode=nil** 的 profile 重算，
  并把重算的 profile 一起交给 `CoachService`（`AppContainer.swift:745-773`）。这样 mode 收窄
  不会让某一阶长期为空。
- 实测（`build/evidence/candidate-plan-probe.txt`，真 `CoachMoveLibrary` + 真 catalog 36 本）：

```text
ok    乡土中国 genre=practical sub=- mode=-
ok    活着 genre=literature sub=fiction mode=character
ok    三体 genre=literature sub=fiction mode=character
…（36 本全 ok）
ALL_BOOKS_HAVE_CANDIDATES
```

### 2.5 Keychain probe

- `-keychainProbe` → `KeychainProbe.runIfRequested`（`App/KeychainProbe.swift:47-74`）：
  独立 service `com.readdeep.probe`（不碰 `com.readdeep.llm.dev`）→ `save("probe-<uuid>")` →
  `key(for:)` 比对 → `removeKey` → 复读确认为空 → 写文件（`:87-95`）。
- 不打印、不落日志、不进截图；Key 只在 Keychain 项里存在几百毫秒。

## 3. probe JSON 内容（真实取证）

未签名包（就是 `scripts/verify.sh build` 的产物）：

```json
{
  "error" : "KeychainError(status: -34018)",
  "ok" : false
}
```

模拟器签名包（同一份代码，`CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`，entitlements 里
`application-identifier = XC9LAN9MW9.com.readdeep.app`）：

```json
{
  "error" : null,
  "ok" : true
}
```

原因与结论：`-34018` = `errSecMissingEntitlement`。`verify.sh` 显式
`CODE_SIGNING_ALLOWED=NO`，App 没有 `application-identifier`，模拟器 Keychain 直接拒绝；
**probe 代码本身没问题**——加上模拟器签名后 save/read/remove 三步全过（`ok:true`）。
真机（正常签名）不受影响。取证文件：`build/evidence/keychain-probe-{unsigned,signed}.json`。

## 4. 重启持久化证据 + 截图

### 4.1 SQLite 内容（卸载重装后首次启动 → 两次重启之后直接读库）

```text
ShelfEntry|4     Book|4     ReadingSession|3   Turn|23
ThoughtCard|3    CardVersion|2   CoachNote|3
--- shelf (status | progressChapter | title) ---
reading|0|乡土中国   reading|0|置身事内   finished|0|活着   wantToRead|0|三体
--- thought cards ---
confirmed|1|中国人的关系像水波纹…   confirmed|1|他从战场上回来…   draft|1|家族那一章里…
```

（全文见 `build/evidence/store-counts.txt`。）

### 4.2 截图（均已 `read_image` 目检）

| 文件 | 目检结论 |
|---|---|
| `build/screens/shelf-v03.png` | **首次启动**（播种同一次运行）：2 本在读（乡土中国 第 4 章 · 差序格局、置身事内 第 2 章）、1 张思考卡、草稿提示、想读/读完分区都在 |
| `build/screens/shelf-v03-restart.png` | **重启后**：两本在读仍在（不是重新播种的空架），草稿提示仍在；章节显示回第 1 章、书卡计数为 0（缺口 A/C，见 §5） |
| `build/screens/session-v03.png` | 会话 7 轮来自 SQLite；`本次发送：你的输入 + 2 张旧卡 + 2 条偏好`；阶段胶囊「挑战」 |
| `build/screens/sessionStream-v03.png` | 真管线一轮：新 user 气泡 + coach 回复（「你把它挪到自己身上了…」+「这件事，你会怎么用到自己身上？」），阶段 **挑战 → 迁移** |
| `build/screens/card-v03.png` | 思考卡草稿：乡土中国 · 差序格局，五字段与来源标签完整 |
| `build/screens/settings-v03.png` | 3 条陪读偏好从 store 读回（开关状态正确） |
| `build/screens/archive-v03.png` | 档案：1 张未入档草稿 + 2 张已确认卡（都来自 SQLite） |
| `build/screens/launch.png` | `verify.sh ui` 的无参启动：正常进 onboarding |

### 4.3 构建

```text
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **            # 0 Swift warning（仅 appintents 元数据提示）
$ bash scripts/verify.sh ui
screenshot: build/screens/launch.png
```

首屏时序：冷启（含播种）约 1.5s 出 `shelf.loading` 占位、约 2.5s 出书架；热启约 1.4s 直接出书架。

## 5. 仍未接 Core / 已知缺口（按影响排序）

1. **缺口 A — `progressChapter` 读得到、写不进**：`ShelfRepository` 只有
   `entries/add/setStatus/remove`（`Contracts.swift:867-872`），`ReadDeepStore.add` 固定写 0
   （`Stores.swift:78`）。播种的 3/1 章与「读到下一章」都只活在 App 内存 `chapterOverlay`
   （`AppContainer.swift:470-477`），所以重启后回第 1 章（截图对比 `shelf-v03` / `shelf-v03-restart`）。
   建议 backend 加 `setProgress(entryID:chapter:)` 或 `advanceProgress(entryID:)`——签名新增，
   不动现有方法，App 侧改一行。
2. **缺口 C — `bookID` 写得进、读不回**：`ReadDeepThoughtCard.snapshot/apply`
   （`ReadDeepModel.swift:200-217`）都不含 `bookID`，`cards(bookID:)`（`Stores.swift:232-243`）
   也还没过滤。写入路径已带 `bookID`（`DemoSeed` 三张卡 + `DemoDraftBuilder`），backend §3.2/3.3
   合并后无需改 App；在那之前重启后档案里的「书/章」标签为空、书架按书计数为 0
   （`archive-v03.png` 里卡片本身都在）。
3. **缺口 B — `goal` 无更新入口**：`SessionRepository` 只有 `createSession(goal:)`。会话中途设的
   goal 只更新 `activeSession.goal`（教练照读，行为不变），落库仍是创建时的值。
4. **会话无删除入口**：`SessionRepository` 没有 delete/purge，`clearAllData` 清得掉书架/卡片/偏好，
   清不掉历史 transcript；每跑一次 `-screen session` 就会多一条会话（库里 `ReadingSession=3`）。
5. **`lastOpenedAt` 从不写**：`ReadDeepStore` 只在 `add` 时置默认，`setStatus(.reading)` 不更新，
   所以「正在读」的排序退化为建库顺序（界面上看不出问题，语义与 v0.2 略有差别）。
6. **`Demo*Repository` 现在只在 `.demo` 兜底**：`AppStore.swift:73-76` 是唯一创建点，
   主路径不经过（`grep` 证据见 §6）。**是否可删：可以删**（`ReadDeepStore(.inMemory)` 实际上
   不会失败，`DemoBackend` 只是道德保险）；建议留到 Core 稳定后再删，删时要把 `seedDemoData`
   与 `chapterOverlay` 的 demo 分支一并去掉（约 4 处 `if let demo`）。
7. **书目仍来自 `DemoCatalog`**（Core 没有书目仓库，与 v0.2 相同）；排序早就是真 `SearchRanker`。
8. **模拟器 Keychain 需要签名**：`verify.sh` 的产物未签名 → probe `ok:false`（§3）。
   真机与带签名的模拟器包都 `ok:true`；若想让 CI 也绿，需要 `verify.sh` 增加签名构建（脚本是 lead 的）。

## 6. 硬性约束自检

```text
git diff --stat -- Packages ios/project.yml   → 空（Core、project.yml 未改）
grep fatalError|try!|as!  ios/ReadDeep        → 无
grep "import ReadDeepCore"                    → 无（Core 源码直接编译进 App target）
grep "print("                                 → 无
grep "ReadDeepStore(mode:"                    → AppStore.swift:102（onDisk）/ :116（inMemory）
grep "Demo*Repository()"                      → 仅 AppStore.swift:73-76（.demo 兜底）
accessibilityIdentifier                        → 63 处（v0.2 62 + 新增 shelf.loading；既有标识未改）
依赖                                            → 无第三方；启动路径无网络请求（bootstrap 只开库/读 Keychain/播种）
Key 明文                                        → 无（只进 Keychain；探针用独立 service 且用完即删）
```

## 7. 变更文件清单

```text
M  ios/ReadDeep/App/AppContainer.swift        # 建库/播种/全量走 store/映射/overlay/清空/首屏状态  (+242/−52)
M  ios/ReadDeep/Demo/DemoSeed.swift           # 卡片带 bookID、seedSession bundle、confirmedCardSeedCount (+38/−7)
M  ios/ReadDeep/Features/Shelf/ShelfView.swift # shelf.loading 首屏占位 (+31/−10)
A  ios/ReadDeep/App/AppStore.swift            # DB URL、三态后端（persistent/ephemeral/demo）
A  ios/ReadDeep/App/GenreTagMap.swift         # 中文标签 → fiction/poetry/drama + ReadingMode
A  ios/ReadDeep/App/KeychainProbe.swift       # -keychainProbe → keychain-probe.json
A  docs/agent/tasks/frontend/plan-v0.3.md
A  docs/agent/tasks/frontend/progress-v0.3.md
A  docs/agent/tasks/frontend/report-v0.3.md
```

`git diff --stat`：3 个已有文件 +311/−69；5 个新文件（含 3 篇文档）。

## 8. 建议 commit message

```text
feat(ui): 书架/会话/卡片/偏好切到 ReadDeepStore(SQLite)

- 启动建库 Application Support/ReadDeep/readdeep.sqlite；onDisk 失败回退 inMemory、再回退 Demo，降级必 toast
- 首次启动幂等播种（shelf.entries 为空且 cards 为空才写）：4 本书 / 1 个已结束会话 7 轮 / 2 张已确认卡 + 1 张草稿 / 3 条偏好
- 书架增删状态、会话 create/append/finish、卡片 saveDraft/confirmDraft/editCard/review/deleteCard、偏好增删全部走协议
- 卡片写入带 bookID；读取时 card.bookID 优先，内存 meta 兜底（Core 读回 bookID 待 backend §3.2）
- Demo 仓库只在 store 连 inMemory 都开不了时兜底（AppStore.swift 唯一创建点）
- GenreTagMap: 中文题材 → fiction/poetry/drama + ReadingMode；mode 收窄导致空候选时用无 mode 的 profile 重算（36 本书各阶候选实测全非空）
- -keychainProbe: 独立 service，save→read→remove→写 keychain-probe.json（签名包 ok:true，未签名包 -34018）
- 首屏: shelf.loading 轻量占位，冷启 1.5s、热启 1.4s
- 已知缺口: progressChapter / goal / bookID 读回（三条都已在 report 记录，等 Core 补 setter 或 backend 合并）
```

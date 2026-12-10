# frontend plan v0.3 — 运行时切到 ReadDeepStore（SQLite）

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 依据：SPEC-v0.3 §4/§6、SPEC-v0.1 §2（环境坑）、v0.2 report §5（已知缺口）。
> 模式：MiMo Plan → Build → Verify → Review。

## 1. 现状（读代码确认，带行号）

- `AppContainer.init`（`ios/ReadDeep/App/AppContainer.swift:148-168`）**创建四个 Demo 仓库**，
  并同时把它们赋给协议属性（`:154-161`）：书架/会话/卡片/偏好全部存在内存，重启即丢。
- `seedDemoData()`（`:237-257`）只往 Demo 仓库写；`refreshAll()`（`:348-354`）从协议读回缓存。
- 视图**不直接碰仓库**：只读 `app.entries` / `app.cards(forBookID:)` / `app.meta(for:)` /
  `app.entry(forBookID:)`（`grep app.entries|app.cards` 已确认 6 处，全在 Features）。
  → 只要 `AppContainer` 的内部实现换成 store，界面零改动。
- Core 侧：`ReadDeepStore`（`Packages/.../Persistence/Stores.swift:14`）同时实现四个协议；
  `init(mode: .inMemory | .onDisk(url:)) async throws`（`:23`）。App target 直接编译 Core 源码，
  无需 `import ReadDeepCore`。

### 1.1 本轮读出的三个契约缺口（先报告，再降级——不静默退回 Demo）

| # | 缺口 | 证据 | 影响 | 本轮降级 |
|---|---|---|---|---|
| A | `ShelfRepository` **没有** progress/lastOpened 写入口（`Contracts.swift:867-872`；`ReadDeepStore.add` 固定写 `progressChapter = 0`，`Stores.swift:78`） | 协议只有 `entries/add/setStatus/remove` | ① 播种时「2 本在读含 progressChapter」写不进 SQLite；②「读到下一章」无法持久化 | App 侧 `chapterOverlay: [entryID: Int]`（内存）承接，界面行为与 v0.2 一致；重启归 1 章。**不可静默**：report 写明，建议 backend 增 `advanceProgress(entryID:)` / `setProgress(entryID:chapter:)` |
| B | `SessionRepository` **没有** goal 更新入口（`Contracts.swift:874-881`） | 只有 `createSession(goal:)` | 会话中途 `setGoal` 只改内存 + `activeSession.goal`；重建会话后 goal 丢 | 行为不变（教练读 `activeSession.goal`），落库值为 nil；report 写明 |
| C | 本 worktree 的 Core Data 映射**丢掉 `CardSnapshot.bookID`**，且 `cards(bookID:)` 不过滤（`ReadDeepModel.swift:200-217`、`Stores.swift:228-243` 注释仍是 v0.1 语义） | backend SPEC §3.2/3.3 尚未合并到 main | App 写入的 `bookID` 读回来是 nil → 重启后「卡片归哪本书」丢失 | 写入路径**照常传 `bookID`**（backend 一合并即生效，不加双写）；展示元数据（章节/来源/回看）沿用 App 内**内存**字典，不落文件。lead 裁决 v0.3-12-10：不建 `card-meta.json` sidecar |

决策：三条都不改 Core、不静默回退 Demo；缺口 A/B 是**协议能力**不够，A 影响可见数据 → 已在
`sections/` 报告 lead。

## 2. 设计（选定方案）

### 2.1 建库（启动）

```
Application Support/ReadDeep/readdeep.sqlite
  ├─ FileManager.createDirectory(at:)                        // 目录不存在就建
  ├─ try await ReadDeepStore(mode: .onDisk(url: url))        // 成功 → .persistent
  │    └─ 失败 → try await ReadDeepStore(mode: .inMemory)    // 降级 → .ephemeral + toast
  │         └─ 再失败 → Demo 仓库（.demo）                    // 最后兜底 + toast
```

- `AppContainer.init` 仍同步（SwiftUI `@State` 初始化），仓库属性先指向 Demo 兜底；
  `bootstrap()`（`RootView.task`）里 `await openStore()` 再把四个协议属性换成 store。
- 视图只读缓存快照，换实现不闪屏。首帧用 `shelf.loading` 轻量占位（不阻塞首屏，<300ms 目标）。

### 2.2 首次播种（幂等，仅协议 API）

判断：`shelf.entries().isEmpty && cards(nil).isEmpty`。写入序列（全部 `try await`，任一步失败
只 toast、不崩）：

1. 4 本：`add(book)` → `setStatus(.wantToRead)` 默认；`乡土中国`/`置身事内` → `.reading`，
   `活着` → `.finished`，`三体` → 留 `.wantToRead`（2 本在读上限由 Core 校验）。
2. 会话：`createSession(bookID: 乡土中国, goal:, profile:)` → `append` ×7 轮（user/assistant 交替，
   真文案 `DemoSeed.sessionTurns()`）→ `advanceStage(.challenge)` → `finish`。
3. 卡片：`saveDraft(card, sourceTurnIDs:)` + `confirmDraft(cardID:)` ×2（`bookID` 正确）、
   `saveDraft` ×1 草稿（`bookID` 正确）。
4. `CoachNoteSnapshot` ×3 → `coachNotes.save`。
5. 展示元数据写进 App 内 `cardMeta` 内存字典（不落文件，lead 裁决），与 store 卡片同 id。

`-empty` 参数：跳过播种（保留 v0.1 行为）。

### 2.3 全量走 store（读写接线）

| 动作 | 现状 | 改为 |
|---|---|---|
| 书架加书 | `shelfStore.add(book, status:)` | `shelf.add(book)` → `shelf.setStatus(entryID:, status:)`（限 2 本在读捕获 `ShelfError`） |
| 想读/读完切换 | `shelf.setStatus`（已是协议） | 不变 |
| 移除 | `shelf.remove`（已是协议） | 不变 |
| 读到下一章 | `shelfStore.advanceProgress` | 缺口 A：`chapterOverlay` + toast |
| 标为读完 | `shelfStore.markFinished` | `shelf.setStatus(.finished)`（协议）+ overlay 到末章 |
| 开/结束会话 | `sessions.*`（已是协议） | 不变（`setGoal` 见缺口 B） |
| 卡片确认/编辑/回看/删除 | `cards.*`（已是协议） | 不变；`bookID` 写入 `CardSnapshot.bookID`，展示元数据留内存 |
| 偏好 | `coachNotes.*`（已是协议） | 不变 |
| 清空数据 | 四个 `Demo*.removeAll()` | 遍历 `entries/cards/notes` 逐条 `remove`/`deleteCard`/`remove`（协议无批量删，会话无删入口 → report 写明） |

`Demo*Repository` 仅在 `.demo` 兜底；其余情况不在主路径。

### 2.4 subgenre / mode 映射

新增 `GenreTagMap`（App 内，不改 Core）：

- `subgenre`：`小说/当代小说/现代小说/古典小说/外国小说/科幻 → fiction`、`诗/诗歌/诗集 → poetry`、
  `戏剧/话剧/剧本 → drama`；其余（社会学/经济学/中国史/…）→ **nil**（招式库对应题材没有专属标签，
  传中文会触发过滤器把候选滤空——v0.2 report §5.5 的坑）。
- `mode`：literature/fiction → `.character`、poetry → `.closeReading`、drama → `.character`；
  其他题材在招式库里按 mode 切会丢阶（实测表见 §2.4.1），→ **nil**。
- 空候选兜底：`candidatePlan` 若在「前进 1–2 步」的阶上没候选，先按无 mode 的 profile 重算，
  重算出的 profile 与本轮候选一起交给 `CoachService`（prompt 与候选保持同源）。
  这样 `practical`/`science` 不会因为 mode 收窄而长期为空。

#### 2.4.1 每题材每阶候选计数（离线实测，110 条招式库）

| genre | base（无 mode） | +mode 后丢失的阶 |
|---|---|---|
| literature/fiction | 1,3,2,2,0,4 | character: challenge/transfer |
| literature/poetry | 1,2,2,0,0,4 | close_reading: 无丢失 |
| philosophy | 3,3,3,4,2,5 | argument/concept/critique 各丢 2 阶 |
| science | 3,0,5,6,1,5 | evidence/method 各丢 1–2 阶 |
| history | 1,4,4,6,1,4 | source 丢 1 阶（其余丢 2–3） |
| practical | 3,0,3,6,4,4 | framework/action 各丢 2 阶 |

（阶序：retell, clarify, reason, challenge, transfer, internalize。`science`/`practical` 的
`clarify` 本来就是 0——招式库缺口，非映射造成。）

结论：mode 只给「不丢阶」或「丢了也能靠无 mode 兜底」的组合；literature 用映射值，
其余题材 mode=nil，靠候选兜底保证不空。

### 2.5 Keychain probe（`-keychainProbe`）

- 独立 service `com.readdeep.probe`（不碰 `com.readdeep.llm.dev` 下的真 Key）。
- `save("probe-<uuid>")` → `key(for:)` 比对 → `removeKey` → 写
  `Application Support/ReadDeep/keychain-probe.json`：`{"ok": Bool, "error": String?}`。
- 不打印 Key、不进截图、不影响正常启动（`bootstrap` 里 await，毫秒级）。

### 2.6 卡片展示元数据：只在内存（lead 裁决）

Core 的 `CardSnapshot` 没有章节/字段来源/回看状态，`bookID` 在 backend §3.2 合并前也读不回。
按 lead 裁决**不建 sidecar、不写 JSON**：`cardMeta: [UUID: DemoCardMeta]` 保持 v0.2 的内存语义
（播种/新卡片创建时写入），读取时 `card.bookID ?? cardMeta[id]?.bookID`。
已知限制：重启后档案的「书/章/来源」标签为空（卡本身与 `version` 仍在 SQLite 里）。
backend 合并后 `bookID` 自动从 store 读回，同一份代码无需改动。

## 3. 变更文件（预计）

```text
M  ios/ReadDeep/App/AppContainer.swift      # 建库/播种/全量走 store/映射/overlay/清空/loading
M  ios/ReadDeep/Demo/DemoSeed.swift         # 卡片带 bookID；新增 seed 会话 bundle
M  ios/ReadDeep/Features/Shelf/ShelfView.swift        # 轻量 loading 占位（1 处）
A  ios/ReadDeep/App/AppStore.swift          # DB URL、三态后端（persistent/ephemeral/demo）
A  ios/ReadDeep/App/GenreTagMap.swift       # 中文标签 → fiction/poetry/drama + ReadingMode
A  ios/ReadDeep/App/KeychainProbe.swift     # -keychainProbe → keychain-probe.json
A  docs/agent/tasks/frontend/{plan,progress,report}-v0.3.md
```

不动：`Packages/**`、`ios/project.yml`、`Contracts.swift`、`Transport.swift`。

## 4. 验证（可执行、可目检）

1. `bash scripts/verify.sh build` → BUILD SUCCEEDED，0 warning（新增文件自动进 target）。
2. `bash scripts/verify.sh ui` → 装/起/截图不崩。
3. 四个 `-screen` 路由截图 `build/screens/{shelf,session,card,settings}-v03.png` → `read_image` 目检。
4. `-keychainProbe` → `get_app_container` 读 `keychain-probe.json` → `ok:true`（或记录失败原因）。
5. **重启持久化**：terminate → launch `-screen shelf` → 再截 `shelf-v03-restart.png`，
   确认仍 2 本在读（不是重新播种的空架）。
6. 静态自检：`git diff --stat -- Packages ios/project.yml` 为空；
   `grep -rn "fatalError\|try!\|as!" ios/ReadDeep` 无；`grep -rn "import ReadDeepCore"` 无；
   `grep -rn "ReadDeepStore(mode:" ios/ReadDeep` 有调用点。

## 5. 风险与止损

| 风险 | 判据 | 止损 |
|---|---|---|
| CoreData 在模拟器起不来（权限/路径） | `openStore` 抛错 | 已设计 `.inMemory` 降级 + toast；report 写原因 |
| 播种把「2 本在读」写崩 | `setStatus` 抛 `activeReadingLimitReached` | 播种顺序保证先 reading 后 finished；失败只 toast |
| 首帧空架闪烁 | 截图出现「书架还是空的」 | `shelf.loading` 占位；播种 <300ms |
| 换实现把 v0.2 会话链路弄坏 | `-screen sessionStream` 阶段不推进 | 候选兜底（§2.4）；回滚只影响 AppContainer |
| Keychain probe 写不进 | `ok:false` + error 文本 | 照实记录（SPEC §6 G3 允许记录环境原因） |

**不可逆操作**：仅写 `Application Support/ReadDeep/*`（app 沙盒内）与 worktree 文件；
不 commit/push；不改 Core。

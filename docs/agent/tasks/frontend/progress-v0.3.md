# frontend progress v0.3 — Store 接线日志

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 计划 → [plan-v0.3.md](plan-v0.3.md)，报告 → [report-v0.3.md](report-v0.3.md)。

## 1. Plan

- 读 `SPEC-v0.3.md` §4/§6、`SPEC-v0.1.md` §2、`AppContainer.swift`（972 行）、`DemoSeed`、
  `Demo*Repository`、Core `Stores.swift`/`ReadDeepModel.swift`/`Contracts.swift`。
- 发现三个契约缺口（A progress 无写入口、B goal 无更新入口、C `bookID` 读回被丢），
  先把缺口与降级方案报给 lead，再动代码。
- lead 裁决：A/B 只做 App 内内存承接，不写旁路持久化；C 不建 sidecar，写入照常传 `bookID`。

## 2. Build

| 步骤 | 结果 |
|---|---|
| `AppStore.swift`（DB URL / 三态后端） | `Application Support/ReadDeep/readdeep.sqlite`；`.onDisk` → `.inMemory` → `.demo` |
| `AppContainer.bootstrap` | `openStore()`（`Task.detached`，不占主线程）→ probe → 幂等播种 → `refreshAll` |
| 幂等播种 | `entries().isEmpty && cards(nil).isEmpty` 才写；4 本书 / 1 个已结束会话 7 轮 / 2 张已确认卡 + 1 张草稿（均带 `bookID`）/ 3 条偏好 |
| 全量走 store | 加书 `add`+`setStatus`、`remove`、会话 `createSession/append/advanceStage/finish`、卡片 `saveDraft/confirmDraft/editCard/review/deleteCard`、偏好 `save/remove`；Demo 仓库只剩 `.demo` 兜底 |
| 缺口 A | `chapterOverlay`（内存）承接「读到下一章」；`markFinished` 改走 `setStatus(.finished)` |
| 缺口 B | goal 只留 `activeSession.goal`（教练照读），落库仍为创建时的值 |
| 缺口 C | `saveDraft`/`confirmDraft` 照常带 `bookID`；`cards(forBookID:)` 用 `card.bookID ?? 内存 meta` |
| subgenre/mode | `GenreTagMap`：12 本小说→`fiction`(+`mode=.character`)、`我与地坛`(散文)→nil、其余题材 nil；候选为空时用无 mode 的 profile 重算 |
| `-keychainProbe` | 独立 service `com.readdeep.probe` → `keychain-probe.json`；不打印 Key |
| 首屏 | `shelf.loading` 轻量占位（1 行文案），不阻塞首屏 |

## 3. Verify（真实执行）

### 3.1 构建

```text
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **            # 0 Swift warning（仅 appintents 元数据提示）
$ bash scripts/verify.sh ui
screenshot: build/screens/launch.png
```

### 3.2 启动时序（模拟器实测，反复 3 次取稳定值）

- 冷启动（全新安装、要播种）：`t≈1.5s` 出手写占位帧（`shelf.loading`），`t≈2.5s` 出书架内容。
- 热启动：`t≈1.4s` 直接出书架（与 `-empty` 跳播种时相同，说明播种不在关键路径上）。
- 期间看到过一次 `t≈4s` 才出内容，是重装后首次 dyld 冷启 + 建库，重测未复现。

### 3.3 数据落库（直接读 App 沙盒里的 SQLite）

```text
$ sqlite3 ".../Library/Application Support/ReadDeep/readdeep.sqlite" ...
ShelfEntry|4        Book|4       ReadingSession|3    Turn|23
ThoughtCard|3       CardVersion|2   CoachNote|3
--- shelf (status | progressChapter | title) ---
reading|0|乡土中国   reading|0|置身事内   finished|0|活着   wantToRead|0|三体
--- thought cards (status | version | 前 18 字) ---
confirmed|1|中国人的关系像水波纹…   confirmed|1|他从战场上回来…   draft|1|家族那一章里…
```

（`progressChapter` 全 0 = 缺口 A 的直接证据；`ReadingSession|3` 是播种 1 + `-screen session` 2 次运行各建 1 个。）

### 3.4 Keychain probe

| 产物 | 内容 |
|---|---|
| `verify.sh build` 的未签名包 | `{"error": "KeychainError(status: -34018)", "ok": false}` |
| 模拟器签名包（`CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`） | `{"error": null, "ok": true}` |

- `-34018` = `errSecMissingEntitlement`：`verify.sh` 显式 `CODE_SIGNING_ALLOWED=NO`，App 没有
  `application-identifier`，模拟器 Keychain 直接拒绝。不是 probe 代码的问题。
- 签名包带 `application-identifier = XC9LAN9MW9.com.readdeep.app`（Xcode 模拟器自动生成），
  同一份代码立刻 `ok: true` → save / read 比对 / remove 三步都真跑通了。
- 取证文件：`build/evidence/keychain-probe-{unsigned,signed}.json`。

### 3.5 截图（均已 `read_image` 目检）

见 report-v0.3.md §4。

### 3.6 静态自检

```text
git diff --stat -- Packages ios/project.yml   → 空
grep fatalError|try!|as!                      → 无
grep "import ReadDeepCore"                    → 无
grep "print("                                 → 无
grep "ReadDeepStore(mode:"                    → AppStore.swift:102 / :116
grep Demo*Repository()                        → 仅 AppStore.swift:73-76（.demo 兜底）
accessibilityIdentifier                       → 63 处（v0.2 62 + shelf.loading）
```

## 4. Review（自查）

- 回读 diff：删掉 `shelfStore/sessionStore/cardStore/noteStore` 四个私有 demo 句柄；
  `AppContainer` 的对外 API（`entries`/`cards(forBookID:)`/`meta(for:)`/`entry(forBookID:)`）签名未变，
  Features 目录只改了 ShelfView 的一个分支（loading 占位），其余零改动。
- 播种顺序保证「先 reading 后 finished」，不会撞 2 本在读上限；`setStatus` 失败只 toast。
- `withChapterOverlay` 只允许向前，避免盖掉 store 自己的值。
- `candidatePlan` 的 mode 回退会把回退后的 profile 一起交给 `CoachService`，避免 prompt 与候选不同源。
- 未留 `print`/调试代码；`build/evidence/*` 只在 build 目录（已 ignore），不进仓库。

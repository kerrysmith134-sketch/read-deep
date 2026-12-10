# SPEC v0.3 — 第三轮：运行时持久化 + subgenre 映射 + Keychain 实测

> 状态：冻结（2026-12-10）。Owner：lead。行为基线见 [SPEC v0.1](SPEC-v0.1.md) §3、
> [SPEC v0.2](SPEC-v0.2.md)；本文只覆盖增量，冲突时本文优先。

---

## 0. 目标

v0.2 把陪读管线接进了 App，但书架/会话/卡片仍是 App 内 Demo 仓库。本轮：

1. **持久化接线**：App 用 `ReadDeepStore`（SQLite）跑 Shelf / Session / Card / CoachNote，
   首次启动用协议 API 播种演示数据；重启后数据还在。
2. **subgenre 映射**：修复 catalog 中文标签与题库英文标签不一致导致的候选缺失。
3. **Keychain 实测**：加一个 `-keychainProbe` 诊断路由，把真实 Keychain 写/读/删结果落成
   JSON 文件，由 lead 在模拟器里取证（不再是"未自动验证"）。

不做：CloudKit、语音、周复盘、App Store。

---

## 1. 契约变更（lead 已在 main 落地，backend/frontend 只读）

```swift
public struct CardSnapshot {
    public var bookID: UUID?   // 新增；nil 仅用于历史/损坏行
    ...
    public init(..., version: Int = 1, bookID: UUID? = nil)
}
```

语义：

- `CardRepository.cards(bookID:)`：`nil` → 所有已确认、未删卡；非 nil → 仅该书的卡。
- `drafts()`：不过滤，草稿带 `bookID`。
- 写入路径（`saveDraft` / `confirmDraft` / `editCard`）必须保留 `bookID`；版本快照同样保留。
- Codable 兼容：旧 JSON 缺 `bookID` → nil（Optional 合成解码已是 decodeIfPresent）。

---

## 2. 所有权

| Agent | 分支 | worktree | 范围 |
|---|---|---|---|
| backend | `backend` | `.agents/worktrees/backend` | `Persistence/**`：模型加 `bookID`、过滤、映射、测试 |
| frontend | `frontend` | `.agents/worktrees/frontend` | `ios/ReadDeep/**`：Store 接线、播种、subgenre 映射、Keychain probe |
| test | `tests` | `.agents/worktrees/tests` | `Tests/ReadDeepCoreTests/**`：持久化契约套件 |
| lead | `main` | 主工作区 | 契约、SPEC、合并推送 |

冻结：`Contracts.swift`（除已加的 `bookID`）、`Transport.swift`、`Package.swift`、`ios/project.yml`、
`AI/**`。

---

## 3. backend（持久化契约）

1. `ReadDeepModel`：`ThoughtCard` 增加 `bookID`（UUID，optional；CloudKit 兼容，不用唯一约束）。
2. `ReadDeepThoughtCard` 映射与插入/更新路径保留 `bookID`；`editCard` 生成的 `CardVersion.snapshot`
   与 `ThoughtCard` 都保留。
3. `ReadDeepStore.cards(bookID:)` 按 bookID 过滤（nil 不过滤），排序保持 newest-first。
4. `InMemoryCardRepository.cards(bookID:)` 同样过滤，保持与 Core Data 行为一致。
5. 旧库升级：模型变更只允许**新增 optional 属性**，不删改字段；在 `ReadDeepModel` 里注明。
6. 自有测试（`ReadDeepCoreBackendTests`）：bookID 往返、过滤、草稿→确认、版本快照、
   on-disk 重开后 bookID 仍在。

验证：`swift test`（旧 437 全绿 + 新增）、`bash scripts/verify.sh build`。

---

## 4. frontend（App 接 ReadDeepStore）

1. **启动建库**：
   - URL：`Application Support/ReadDeep/readdeep.sqlite`（`FileManager` 创建目录）；
   - `try await ReadDeepStore(mode: .onDisk(url:))`；失败 → 回退 `.inMemory` 并 toast 说明；
   - 启动期间显示轻量 loading，不阻塞既有首屏太久（<300ms 目标）。
2. **播种（仅首次）**：用协议 API 写入演示数据，不得直接操作 Core：
   - 3–4 本书：2 本 `.reading`（含 `progressChapter`）、1 本 `.finished`、1 本 `.wantToRead`；
   - 1 个已结束会话 + 若干 Turn（user/assistant 交替，含真实文案）；
   - 2 张已确认卡 + 1 张草稿（`bookID` 正确）、`CoachNote` 3 条；
   - 判断"首次"用 `shelf.entries().isEmpty && cards(nil).isEmpty`；播种失败不得崩，提示并继续。
3. **全部读写走 store**：书架增删/状态、会话 `createSession`/`append`/`finish`、
   卡片 `saveDraft`/`confirmDraft`/`editCard`/`review`/`deleteCard`、偏好 `save`/`remove`。
   App 内的 `DemoShelfRepository` 等只在 store 初始化失败时兜底，且报告里注明是否可删。
4. **subgenre / mode 映射**：`DemoCatalog` 的中文标签映射到题库英文标签（至少
   `小说→fiction`、`诗→poetry`、`戏剧→drama`；mode 同理映射到 `ReadingMode`），
   `ProfileContext(subgenre:mode:)` 传映射后的值；映射后 `practical`/`science` 的候选不得再为空
   （空则 `candidatePlan` 跳过，属可接受兜底，但报告要写清）。
5. **Keychain probe**：`-keychainProbe` 启动参数 →
   异步 save(`probe-<uuid>`) → read 比对 → remove → 把
   `{"ok": Bool, "error": String?}` 写到 `Application Support/ReadDeep/keychain-probe.json`；
   不打印 Key；不影响正常启动。
6. 既有界面、`-screen` 路由、无障碍标识保持；`build/screens` 重新截图（shelf/session/card/settings）。

验证：`verify.sh build`、`verify.sh ui`、`xcrun simctl launch ... -screen shelf|session|settings` 截图目检；
`xcrun simctl get_app_container <udid> com.readdeep.app data` 读出 `keychain-probe.json` 贴进报告。

---

## 5. test（持久化契约）

新增 `CardPersistenceTests` / `StoreWiringTests`（`ReadDeepCoreTests`）：

- `CardSnapshot` bookID Codable 兼容（缺字段解码为 nil；有字段往返）；
- IN-memory 与 Core Data：`cards(bookID:)` 过滤、`cards(nil)` 全量、`drafts()` 带 bookID；
- 草稿→确认→编辑→版本快照均保留 bookID；
- on-disk 重开（临时目录）后：shelf 条目、session turns、card bookID/version、coach notes 仍在；
- 播种语义：2 本在读上限、第 3 本抛 `activeReadingLimitReached(limit: 2)`；
- 回归：437 条不许退化。

不联网、不依赖 App、单套件 <1s。

---

## 6. 验收门

- **G1** `swift test` 全绿（437 + 新增，0 failure）。
- **G2** `xcodebuild build` 成功。
- **G3** 截图：shelf（2 本在读）、session（真管线一轮）、card（bookID 归档正确）、settings；
  keychain probe JSON `ok == true`（或明确记录模拟器环境失败原因）。
- **G4** App 主链路使用 `ReadDeepStore`（grep 证据：`ReadDeepStore(mode:` 且 shelf/cards 调用点在
  AppContainer），Demo 仓库不在主路径。
- **G5** `Contracts.swift`/`Transport.swift`/`Package.swift`/`project.yml` 无新改动（bookID 已在 main）。
- **G6** 无 Key 明文、启动不联网、无 fatalError。

## 7. Git

同前：worktree 内改，**不 commit/push**；report 给 `## 变更文件清单` + 建议 commit message。
lead 统一提交、合并、推送。

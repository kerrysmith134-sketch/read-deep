# test plan v0.4 — 语音状态机契约（Plan → Build → Verify）

> 分支 `tests` / worktree `.agents/worktrees/tests`（`pwd` 已确认）。唯一真相：`SPEC-v0.4.md` §3 + `Voice/Voice.swift` 类型部分。
> 只读探索完成；本轮**只新增** `Tests/ReadDeepCoreTests/VoiceMachineTests.swift` + 3 份 docs；不 commit / 不 push。

## 1. Plan 模式结论（探索）

| 事实 | 证据 |
|---|---|
| 契约已冻结，`handle` 为 stub | `Voice/Voice.swift:137-139` 返回 `[.none]` |
| 初始态四字段全零 | `Voice.swift:100` `static let idle = VoiceCaptureState()` |
| 基线 490 条全绿 | `swift test`：316（Core）+ 174（Backend），0 issue |
| 既有套件风格 | `StageMachineTests.swift`：`@Suite` + `@Test` 字面量名 + SPEC 引用注释 |
| 无需新依赖 | `Package.swift` 已含 testTarget `ReadDeepCoreTests`（冻结，不改） |

**根因/需求定位**：本轮不改产品代码；新套件是对 §3 表格的**独立编码**（不读 backend 实现），stub 下失败即证明断言有牙。

## 2. 方案取舍

| 选项 | 取舍 | 结论 |
|---|---|---|
| A. 每条 action 一个 `@Test`，内部多 `#expect` 逐字段 | 失败定位精确；用例数与表格行对齐，便于报告矩阵 | **采用** |
| B. 表驱动（一张 `[Case]` 跑循环） | 用例数虚高、单点失败整批红；报告难以逐行映射 | 弃 |
| C. 断言 `state == 期望值` 单条 | 失败只有"不等"，无法说明哪个字段 | 弃（仅作兜底，字段断言为主） |
| D. 依赖 backend 的 helper | 会与实现同源，失去独立性 | 弃（夹具只从 SPEC 推导） |

**成功判据**：`swift test` 下新套件条数 ≥30；每条断言可在 SPEC §3 找到逐字依据；stub 态预期失败清单可枚举；真实断言失败（逻辑自洽性）为 0。

## 3. 假设与验证方式

| # | 假设 | 如何验证 |
|---|---|---|
| H1 | `handle` 返回值即 effect 数组，且同步 | 类型签名 `-> [VoiceCaptureEffect]`（只读） |
| H2 | trim 只去首尾空白，内部换行保留 | §3 补充第 1 条；用 `"  甲\n乙  "` 双向断言 |
| H3 | 截断"按 Character" = Swift `String.count`（扩展字形簇） | §3 表格 + 补充；用 120 个 ZWJ family emoji 断言 `prefix(100)` 相等且无悬垂 ZWJ |
| H4 | 60s 判定为 `elapsed >= maxDuration` | §3 表格 tick 行；59.9 listening / 60.0 触发边界两侧各一条 |
| H5 | 空文本 = trim 后为空（`"   "` 也算无文本） | §3 补充第 1 条；`.stop` 与 `.tick` 各一条 |
| H6 | `.cancel` 在 `.idle` 属"其他组合" | §3 表格 `任意非 .idle`；单独一条 no-op |

## 4. 风险与止损

| 风险 | 触发信号 | 处置 |
|---|---|---|
| 过度规定（SPEC 未写却断言） | 报告中出现"无法在 §3 找到依据"的断言 | 删断言，不留"猜测契约" |
| 浮点相等 flaky | `elapsed == 59.9` 失败 | 用可精确表示的 0.5s tick 累加，或只断言 `< 60` 与 phase |
| 截断测试误判 UTF-16 | `count` 与 `prefix` 不一致 | 一律用 `Character` 语义（`String.prefix`）对比，禁 `utf16.count` |
| 与既有 490 条冲突 | Core 套件总数 ≠ 316 + 新增 | 停手复核是否误改既有文件（`git status` 只应有 4 个新文件） |

**止损线**：若出现 ≥3 条"真实断言失败"（非 stub 未实现），停止加用例，先回读 §3 修正断言。

## 5. 变更文件（预计）

1. `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/VoiceMachineTests.swift`（新增，唯一代码文件）
2. `docs/agent/tasks/test/plan-v0.4.md`（本文件）
3. `docs/agent/tasks/test/matrix-v0.4.md`
4. `docs/agent/tasks/test/report-v0.4.md`

## 6. 验证命令

```bash
cd /Users/kerrychu/read-together/.agents/worktrees/tests
swift test --package-path Packages/ReadDeepCore --disable-sandbox
```

判据：既有 316 + 174 条 0 issue；新增条数单独统计；stub 态失败全部落在新文件。

## 7. 执行记录（Plan → Build 的偏差）

1. **worktree 未同步 main**（实测 `main...HEAD = 3 0`，HEAD `b70a5fa` 仍是 stub；main `74badcc` 已有实现 + 6 条边界）。
   按纪律不 merge/不 commit；改在 `/tmp` 副本用 main 的 `Voice.swift` 验证真实实现。
2. main §3 新增 6 条"实现已接受的边界" → 追加 **F 套 5 条**（第 6 条 cancel 已被 A 套覆盖），总数 60 → **65**。
3. 结论：stub 态 2/65、main 实现态 **65/65**，旧 490 条不退化。

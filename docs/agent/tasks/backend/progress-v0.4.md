# backend progress v0.4 — 语音输入状态机

分支 `backend` · 工作区 `.agents/worktrees/backend` · 2026-12-10
契约：[SPEC-v0.4.md](../../../../SPEC-v0.4.md) §3 · 基线 `b70a5fa`

## 阶段记录

| 阶段 | 动作 | 结果 |
|---|---|---|
| Plan | 读 SPEC-v0.4 §3 逐字表、§1 冻结类型、`Voice/Voice.swift` stub、`ReadDeepCoreBackendTests` 现有风格（Swift Testing）、`docs/agent/MEMORY.md`；把表格每一行先落成「phase 前置 / 状态写入 / effects」三列映射，并把 6 处表格未定义的字段写法单列取舍 | `plan-v0.4.md` 落盘，实现前决策已固定 |
| Baseline | `swift test --package-path Packages/ReadDeepCore --disable-sandbox` | **316 + 174 = 490 全绿**（与 lead 口径一致） |
| Build (red) | 先写 `Tests/ReadDeepCoreBackendTests/VoiceCaptureMachineTests.swift`（53 条），对 stub 跑 | 红：`✘ Test run with 53 tests in 1 suite failed ... with 92 issues` —— stub 恒 `[.none]`，除「非法组合」外的断言全部失败 |
| Build (green) | 只替换 `VoiceCaptureMachine.handle` 函数体（`+103 / −1`，类型/签名/枚举零改动） | 定向：`✔ Test run with 53 tests in 1 suite passed` |
| Verify | 全量 `swift test` → `316` + `227` = **543**，0 failure；`scripts/verify.sh build` → 见 report；`grep fatalError/try!` 无匹配 | 旧 490 条一条未改、全绿 |
| Review | 自审 diff：源码 1 文件只动 `handle` 函数体；测试 1 个新文件 53 条；冻结文件 `Contracts.swift` / `Transport.swift` / `Voice.swift` 类型部分 / `Package.swift` / `ios/**` 零改动 | 无回退 |

## 红→绿过程中的两个测试自查

实现后第一跑仍有 2 条红，**都是测试自身把合法 phase 放进了「非法组合」循环**，不是实现问题：

1. `start is ignored outside idle and failed` 用了含 `.failed` 的 phase 列表 —— `.start` 在 `.failed` 是合法的；
2. `ticks are ignored outside listening` 用了含 `.listening` 的列表 —— `.tick` 在 `.listening` 合法。

改成显式列表后全绿（同时删掉因此不再使用的 `nonIdlePhases` 辅助属性，避免死代码）。
这类错误说明「非法组合」必须逐 action 枚举，不能复用同一份 phase 列表——已写进 report 的风险。

## 关键取舍（详 plan-v0.4.md「歧义与取舍」）

1. **`text` 语义统一**：每次 `.transcript` 都写入 trim 后的值；final 空文本 → `text = ""`（不保留上一句
   partial），与「text 存 trim 后的值」一致，避免同一 action 两种 text 语义。
2. **`usedOnDevice` 不被 `.transcript` 覆盖**：表格 transcript 行只列 `text`；端上/在线由
   availability / allowOnline 决定，转写结果不反向改它。
3. **`.tick` 不夹 `elapsed`**：按表格 `elapsed += delta` 字面累加；到上限后 phase 已离开 `.listening`，
   夹值属未规定的额外行为。
4. **截断先于 final**：`trimmed.count > max(0, maxCharacters)` → 截断（`String.prefix`，按 Character，
   不劈字素）→ `reviewing`，不论 `isFinal`；`max(0, …)` 只为避免负数配置让 `prefix` trap。
5. **`.stop` 无文本 = 全重置**：`state = .idle`（含 `usedOnDevice`），表格写明 elapsed = 0。
6. **`.cancel` 从 `.requestingPermission` / `.reviewing` / `.failed` 返回 `[.none]`**：表格只把
   `.listening` / `.awaitingOnlineConsent` 列为需要 `stopListening`；`.idle` 的 cancel 落入「其他组合」。

## 测试分布（53 条）

| 组 | 条数 | 覆盖 |
|---|---|---|
| start / retry | 7 | idle、任意 failed 载荷、非法 phase、retry 重置 elapsed |
| permission | 3 | false / true / 非法（true+false 双跑） |
| availability | 6 | onDevice true / false+prefer / false+!prefer / permissionDenied / unsupported / 非法 4×5 |
| allowOnline | 2 | effect 顺序逐位；非法 |
| transcript | 8 | partial trim（含内部换行）/ 纯空白视为无文本 / partial 不进 reviewing / final 非空 / final 空 / 纯空白 final / partial→空 final / 非法 2×5 |
| 100 字符截断 | 6 | family emoji 101→100 / 截断优先于 final / 组合字符不劈 / 按 Character 计数（🇨🇳）/ 恰好 100 / trim 后再量 |
| tick 与 60s | 8 | 59.9 / 60.0 有文本 / 60.0 无文本 / 61 有文本 / 61 无文本 / 120×0.5 累计 / 自定义 maxDuration / 非法 |
| stop | 3 | 有文本 / 无文本全重置 / 非法 |
| cancel | 6 | listening / awaitingOnlineConsent / reviewing / failed / requestingPermission / idle |
| 非法组合逐字段 | 1 | phase/text/elapsed/usedOnDevice 四项 + 整体相等 |
| 全流程 | 1 | start→permission(true)→availability(true)→partial→final→reviewing；断言全程 effects 逐位等于 `[.requestPermission, .none, .beginListening(true), .none]`，reviewing 后 tick/stop 均 `[.none]`，**无任何自动发送** |

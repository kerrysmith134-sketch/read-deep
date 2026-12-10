# test report v0.4 — 语音状态机契约（`VoiceCaptureMachine`）

> 分支 `tests` / worktree `.agents/worktrees/tests`。依据：**main 的 `SPEC-v0.4.md` §3**（含 `74badcc` 新增"边界"6 条）
> 与冻结类型 `Voice/Voice.swift`；**不参考实现内部**。只新增 1 个测试文件 + 3 份 docs；
> **未 commit / 未 push，未改 `Voice.swift` / `Contracts.swift` / `Transport.swift` / `Package.swift`，未改既有断言。**

## 0. ⚠️ 同步事实（先看这条）

Lead 说 "已同步 main"，实测**没有**：

```bash
$ git rev-list --left-right --count main...HEAD
3	0                       # tests 落后 main 3 个 commit，HEAD = b70a5fa
$ git log --oneline -1 main
74badcc docs(spec): pin the voice machine edge cases accepted from the implementation
```

- `tests` 的 `handle` 仍是 **stub**（`[.none]`），main 已有 `d85af52 feat(core): implement the voice capture state machine`。
- main 的 §3 多了 6 条"实现已接受的边界"，本 worktree 的 SPEC 没有；我按 **main 的 §3** 写断言并补了 F 套。
- 按纪律**不 merge / 不 rebase / 不 commit**，因此真实实现验证在 `/tmp` 副本做：
  `git show main:...Voice.swift` 覆盖到副本（仓库零改动）。**合并前请先把 `tests` 同步到 main**，否则复跑看到的是 stub 而不是实现。

## 1. 摘要

| 项 | worktree（落后 main，stub） | 覆盖 main 实现的 `/tmp` 副本 |
|---|---|---|
| 新增 `@Test` | **65 条 / 6 套**（A 33 / B 8 / C 9 / D 5 / E 5 / F 5） | 同左 |
| 新套件结果 | **2 通过 / 63 失败**（202 issues） | **65 / 65 通过** |
| 旧用例回归 | 490/490 绿（Core 316 + Backend 174） | **490/490 绿** |
| 整套 | 381 tests / 202 issues + 174 绿 | **381 + 174 = 555 tests / 0 issue** |
| 真实断言失败（B 类） | **0 条** | **0 条** |
| 结论 | 失败 100% 归因"stub 未实现" | 套件与真实实现完全一致，**无缺陷** |

## 2. 交付

| 文件 | `@Test` | 覆盖 |
|---|---|---|
| `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/VoiceMachineTests.swift` | 65 | §3 表格逐行 + 非法 phase no-op + 60s 边界 + 100 字截断（Character/ZWJ）+ 不自动发送 + trim + 冻结边界 |
| `docs/agent/tasks/test/plan-v0.4.md` | — | 只读探索、取舍、假设/验证、止损 |
| `docs/agent/tasks/test/matrix-v0.4.md` | — | 65 条 × §3 行号/边界映射 + 有意缺口 |
| `docs/agent/tasks/test/report-v0.4.md` | — | 本文件 |

`git status`：4 个未跟踪新文件；`git diff --stat` 为空。
冻结文件校验：`Contracts.swift` / `Transport.swift` / `Package.swift` 与 main 逐字节相同；
`Voice.swift` 与 main 不同仅因为**本分支落后**（工作区与 HEAD 一致，未被本轮改动）。

## 3. 证据

### 3.1 基线（worktree `b70a5fa`，stub）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ 316 tests / 29 suites passed
✔ 174 tests / 22 suites passed            → 490 全绿
```

### 3.2 当前 worktree（stub 态，新增 65 条）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox --no-parallel
✘ Test run with 381 tests in 35 suites failed after 0.208 seconds with 202 issues.
✔ Test run with 174 tests in 22 suites passed after 0.083 seconds.

✘ Suite "VoiceCaptureMachine §3 table"      97 issues
✘ Suite "VoiceCaptureMachine 60s cap"       29 issues
✘ Suite "VoiceCaptureMachine maxCharacters" 28 issues
✘ Suite "VoiceCaptureMachine no auto-send"  20 issues
✘ Suite "VoiceCaptureMachine trim"          13 issues
✘ Suite "VoiceCaptureMachine frozen edges"  15 issues
```

- 新套件 **2 通过 / 63 失败**。唯二通过：`initial state is idle with every field zeroed`、
  `cancel from idle is a no-op`（stub 行为恰好符合，属诚实通过）。
- **202 issues 全部落在 `VoiceMachineTests.swift`**（`grep "recorded an issue at"` → 198 行 + 套件汇总），
  旧 490 条 **0 issue** → 回归未退化。

### 3.3 真实实现（关键）：main 的 `Voice.swift`

```bash
$ cp -R Packages/ReadDeepCore /tmp/voice-main/ReadDeepCore          # 仓库外副本
$ git show main:.../Voice/Voice.swift > /tmp/voice-main/.../Voice.swift
$ swift test --package-path /tmp/voice-main/ReadDeepCore --disable-sandbox --filter VoiceMachine --no-parallel
✔ Suite "VoiceCaptureMachine §3 table"       passed
✔ Suite "VoiceCaptureMachine 60s cap"        passed
✔ Suite "VoiceCaptureMachine maxCharacters"  passed
✔ Suite "VoiceCaptureMachine no auto-send"   passed
✔ Suite "VoiceCaptureMachine trim"           passed
✔ Suite "VoiceCaptureMachine frozen edges"   passed
✔ Test run with 65 tests in 6 suites passed after 0.007 seconds.

$ swift test --package-path /tmp/voice-main/ReadDeepCore --disable-sandbox --no-parallel
✔ 381 tests / 35 suites passed
✔ 174 tests / 22 suites passed            → 555 全绿
```

→ **65/65 命中 main 实现，0 缺陷**；断言与 §3 自洽、可满足、互不冲突。

## 4. 预期失败清单（仅 worktree stub 态 63 条）

> 全部为 **"stub 未实现"（E 类）**，首个差异统一是 `effects == [.none]`；**非真实断言失败**。
> 同步 main 后应全部转绿（§3.3 已验证）。

**A. §3 表格 & 非法 phase（31）**
`start from idle requests permission`、`start from failed resets text elapsed and usedOnDevice`、
`retry from failed behaves exactly like start`、`permission denied fails with permissionDenied and emits fail`、
`permission granted leaves the state untouched and waits`、
`availability on-device starts listening with the on-device preference`、
`availability off-device with preferOnDevice asks for online consent`、
`availability off-device without preferOnDevice listens online`、`availability permissionDenied fails with permissionDenied`、
`availability unsupported carries the message into unsupportedDevice`、`allowOnline switches to online listening and announces it`、
`a partial transcript replaces the text and emits nothing`、`a partial transcript trims the edges and keeps inner newlines`、
`a final transcript enters review with the full text`、`a final empty transcript fails with recognitionFailed`、
`a final whitespace-only transcript counts as empty`、`stop with text enters review`、
`stop without text returns to idle and resets elapsed`、`cancel from listening stops listening and resets everything`、
`cancel from awaitingOnlineConsent stops listening`、`cancel from reviewing emits nothing and resets`、
`cancel from failed emits nothing`、`cancel from requestingPermission emits nothing`、
no-op ×8：`start`/`retry`/`permission`/`availability`/`allowOnline`/`a transcript`/`a tick`/`stop` `.is a no-op outside …`
（no-op 用例带夹具前置断言：stub 下夹具到不了目标 phase → 失败，正是想要的牙）

**B. 60s 边界（8）**：`a tick below the cap …`、`59.9 seconds is still listening`、`exactly 60.0 seconds with text enters review`、
`exactly 60.0 seconds without text fails tooLong`、`120 UI ticks of 0.5 s cross the cap exactly at 60`、
`ticking past the cap with text still reviews with the last text`、`tooLong carries the policy duration not the elapsed time`、
`a custom maxDuration still reviews at its own boundary`

**C. maxCharacters=100（9）**：`a 120-character partial is truncated to 100 and reviewed`、
`truncation counts Characters not UTF-16 units`、`truncation keeps the leading characters`、
`a final transcript is truncated the same way`、`text exactly at the limit is not truncated`、
`a partial transcript exactly at the limit keeps listening`、`one character over the limit drops only the excess`、
`truncation applies after trimming`、`the default policy caps at 5000 characters`

**D. 不自动发送（5）**：`the full flow ends in review and never emits a send-like effect`、
`every terminal path stops listening before presenting for review`、`no failure path presents text for review`、
`a second final transcript in review is ignored and sends nothing`、`the online fallback still waits for a final transcript`

**E. trim（5）**：`trim removes leading and trailing whitespace`、`trim preserves inner newlines and spaces`、
`a whitespace-only final transcript fails instead of reviewing`、`a whitespace-only stop is treated as no text`、
`ticking to the cap with whitespace-only text fails tooLong`

**F. 冻结边界（5）**：`a final empty transcript clears the text`、`a transcript never changes usedOnDevice`、
`elapsed is not clamped when it passes the cap`、`maxCharacters of zero truncates to an empty review`、
`stop without text also resets usedOnDevice`

## 5. 合并后复跑（同步 `tests` 到 main 后）

```bash
cd /Users/kerrychu/read-together/.agents/worktrees/tests
git merge --ff-only main          # 或 rebase；本 worktree 落后 3 个 commit
swift test --package-path Packages/ReadDeepCore --disable-sandbox
# 期望：✔ 381 tests / 35 suites passed  +  ✔ 174 tests / 22 suites passed  → 555 / 0 issue

# 只看语音套件：
swift test --package-path Packages/ReadDeepCore --disable-sandbox --filter VoiceMachine --no-parallel
# 期望：✔ 65 tests in 6 suites
```

## 6. 给 backend / lead（缺陷：0）

**缺陷：0 条**。把 main 的实现放进 `/tmp` 跑，65 条逐条命中，无一条与实现冲突。

本轮后 §3 **不再有留白**（main `74badcc` 已 pin 6 条边界，F 套覆盖其中 5 条，第 6 条
`.cancel` 从 `.requestingPermission` 返回 `[.none]` 由 A 套覆盖）。

仅两点提醒：

1. **worktree 未同步**（§0）：合并/复跑前先 `git merge --ff-only main`，否则会误读为"新套件全红"。
2. **G4 的最终证据在 App 侧**：Core 只保证 effect 词表无 send 类 case（`isSendLike` 穷举 switch 作编译期守卫，
   `flow` 全序列断言 presentForReview 是唯一且最后的交接），`sendTurn` 是否只在确认后调用需 frontend 用例/代码证明。

## 7. 变更清单 & 建议 commit message

```
新增 Packages/ReadDeepCore/Tests/ReadDeepCoreTests/VoiceMachineTests.swift   (65 tests, 6 suites)
新增 docs/agent/tasks/test/plan-v0.4.md
新增 docs/agent/tasks/test/matrix-v0.4.md
新增 docs/agent/tasks/test/report-v0.4.md
```

```
test(voice): cover SPEC-v0.4 §3 voice capture state machine (65 cases)

- table rows: start/retry/permission/availability(3)/allowOnline/transcript/tick/stop/cancel
- illegal-phase no-ops assert every state field is untouched (fixture preconditions)
- 60 s cap: 59.9 s listening, 60.0 s review/fail, 0.5 s UI ticks, elapsed not clamped
- maxCharacters=100 truncation by Character (ZWJ family emoji stay whole; limit 0 safe)
- whole flow never emits a send-like effect; review is the only hand-off
- frozen edges: final-empty clears text, transcript keeps usedOnDevice, stop resets it
```

## 8. 止损回顾

- 真实断言失败 0 条，未触发止损（阈值 ≥3）。
- 浮点只用精确可表示量（0.5 / 60 / 59.9 单次赋值），无 flaky。
- `/tmp` 验证副本运行后即弃，仓库内 `Voice.swift` 仍为 `b70a5fa` 原样（`git diff` 为空）。

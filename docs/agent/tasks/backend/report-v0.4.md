# backend report v0.4 — 语音输入状态机（`VoiceCaptureMachine.handle`）

日期：2026-12-10 · 分支 `backend` · 工作区 `.agents/worktrees/backend`
契约：[SPEC-v0.4.md](../../../../SPEC-v0.4.md) §3（逐字表）· §1（冻结类型）
基线：`b70a5fa`，`swift test` = **316 + 174 = 490 全绿**

## 交付

| 文件 | 内容 |
|---|---|
| `Sources/ReadDeepCore/Voice/Voice.swift` | **只替换** `VoiceCaptureMachine.handle` 函数体（`+103 / −1`）；类型、签名、枚举、`policy`、`init` 零改动 |
| `Tests/ReadDeepCoreBackendTests/VoiceCaptureMachineTests.swift` | 新增 53 条测试（Swift Testing），覆盖 §3 每一行 + 指定边界 |

冻结面确认（`git diff --name-only b70a5fa -- …` 为空）：`Contracts.swift` / `Transport.swift` /
`Package.swift` / `ios/**` / `Voice.swift` 的类型部分全部未动。未 commit / push。

## 逐行实现决策

实现是纯 reducer：先按 action 分派，再按 phase 门控；非法组合一律 `[.none]` 且不触碰 `state`。
下表「依据」列即代码里的分支理由。

| §3 行 | 允许 phase | 代码行为 | 依据/说明 |
|---|---|---|---|
| `.start` | `.idle`、`.failed` | `state = VoiceCaptureState(phase: .requestingPermission)` → `[.requestPermission]` | 全量重置 text/elapsed/usedOnDevice（补充条款「`.start`/`.retry` 重置」）；`case .idle, .failed:` 同时匹配任意 failed 载荷 |
| `.retry` | `.failed` | 同 `.start` | `guard case .failed = state.phase`；与 start 共用同一重置表达式，避免两处漂移 |
| `.permission(false)` | `.requestingPermission` | `phase = .failed(.permissionDenied)` → `[.fail(.permissionDenied)]` | 只改 phase；text/elapsed/usedOnDevice 原样（逐字段测试） |
| `.permission(true)` | `.requestingPermission` | 不改 → `[.none]` | 表格「状态不变；`[.none]`（等 `.availability`）」 |
| `.availability(.available(onDevice: true))` | `.requestingPermission` | `.listening`，`usedOnDevice = true` → `[.beginListening(preferOnDevice: true)]` | 端上可用直接录 |
| `.availability(.available(onDevice: false))` + `preferOnDevice` | `.requestingPermission` | `.awaitingOnlineConsent` → `[.requestOnlineConsent]` | 只改 phase；`usedOnDevice` 已是 false（start 重置过），不重复写 |
| 同上 + `!preferOnDevice` | `.requestingPermission` | `.listening`，`usedOnDevice = false` → `[.beginListening(preferOnDevice: false)]` | 显式写 false，语义清楚 |
| `.availability(.permissionDenied)` | `.requestingPermission` | `.failed(.permissionDenied)` → `[.fail(.permissionDenied)]` | |
| `.availability(.unsupported(msg))` | `.requestingPermission` | `.failed(.unsupportedDevice(msg))` → `[.fail(.unsupportedDevice(msg))]` | 消息原样透传进 error |
| `.allowOnline` | `.awaitingOnlineConsent` | `.listening`，`usedOnDevice = false` → `[.beginListening(preferOnDevice: false), .announce("已改用在线识别")]` | effect **顺序**逐位测试 |
| `.transcript(!final)` | `.listening` | `text = trim(t.text)` → `[.none]` | `trimmingCharacters(in: .whitespacesAndNewlines)`：去首尾、保留内部换行 |
| `.transcript(final)` 非空 | `.listening` | `text = trim`，`.reviewing` → `[.stopListening, .presentForReview(trimmed)]` | 展示 trim 后全文；reviewing 不发送 |
| `.transcript(final)` 空 | `.listening` | `text = ""`，`.failed(.recognitionFailed("没有识别到内容"))` → `[.stopListening, .fail(...)]` | 空文本视为「无文本」；错误文案与测试契约一致 |
| `.transcript` 超长 | `.listening` | `text = String(trimmed.prefix(limit))`，`.reviewing` → `[.stopListening, .presentForReview(截断后)]` | **先 trim 再量**（`"  " + 101 字` → 100 字）；`prefix` 按 `Character` 切，family emoji / 组合字符不劈；`limit = max(0, maxCharacters)` 只为负数配置不 trap |
| `.tick(delta)` 未到上限 | `.listening` | `elapsed += delta` → `[.none]` | 不夹值 |
| `.tick` 到上限有文本 | `.listening` | `elapsed += delta`，`.reviewing` → `[.stopListening, .presentForReview(text)]` | 判定在累加之后：59.9 listening、60.0 reviewing |
| `.tick` 到上限无文本 | `.listening` | `elapsed += delta`，`.failed(.tooLong(seconds: maxDuration))` → `[.stopListening, .fail(...)]` | `seconds` 用 `policy.maxDuration`（自定义 5s 测试） |
| `.stop` 有文本 | `.listening` | `.reviewing` → `[.stopListening, .presentForReview(text)]` | 不动 elapsed/text |
| `.stop` 无文本 | `.listening` | `state = .idle` → `[.stopListening]` | `.idle` 即默认状态（elapsed = 0，全字段重置） |
| `.cancel` | 任意非 `.idle` | `state = .idle`；原 phase ∈ {`.listening`, `.awaitingOnlineConsent`} → `[.stopListening]`，否则 `[.none]` | 先记 `wasListening` 再重置；`.idle` 的 cancel 落入「其他组合」→ `[.none]` 且状态不变 |
| 其他组合 | — | 每个 case 开头的 phase guard → `[.none]`，`state` 不写 | 逐字段断言（phase/text/elapsed/usedOnDevice + 整体 `==`） |

「不自动发送」：`VoiceCaptureEffect` 里没有发送类 effect，`handle` 也从不返回 `presentForReview` 之外的
外泄动作；全流程测试把每条 action 的 effects 逐位钉成
`[.requestPermission, .none, .beginListening(true), .none, .stopListening, .presentForReview(...)]`，
并断言 reviewing 之后 `.tick` / `.stop` 均为 `[.none]`。

## 表格未定义处的取舍（需要 lead 知道的 6 个点）

1. **final 空文本时 `text = ""`**：每次 `.transcript` 都写入 trim 后的值，空即空。理由：「text 存 trim 首尾后的值」
   是统一规则；若改为「保留上一句 partial」，同一 action 就有两种 text 语义。若 test agent 期望保留 partial，
   冲突只在这一条（`partialThenEmptyFinal` 断言了 `""`）。
2. **`usedOnDevice` 不被 `.transcript` 覆盖**：表格 transcript 行只列 `text`；端上/在线由 availability /
   allowOnline 决定。`VoiceTranscript.usedOnDevice` 不反向写 state（`partialTranscript` 用 `usedOnDevice: true`
   的 transcript 钉住了这一点）。
3. **`.tick` 不把 `elapsed` 夹到 `maxDuration`**：表格字面 `elapsed += delta`；61 的测试断言 `elapsed == 61`。
4. **`maxCharacters <= 0`**：`limit = max(0, …)`，非空文本会被截成空串并进入 reviewing —— 只为避免
   `String.prefix` 负数 trap；默认 5000 走不到这条分支。
5. **`.stop` 无文本连 `usedOnDevice` 一起重置**：表格写「`.idle`」，即默认状态。
6. **`.cancel` 从 `.requestingPermission`**：`[.none]`（尚未开始录音，无 recognizer 可停）。

## 测试证据（真实输出）

```bash
# 基线（实现前）
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 316 tests in 29 suites passed
✔ Test run with 174 tests in 22 suites passed            # 490

# Red：stub 上先跑新套件
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox --filter VoiceCaptureMachine
✘ Test run with 53 tests in 1 suite failed after 0.004 seconds with 92 issues.

# Green：只改 handle 函数体之后
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox --filter VoiceCaptureMachine
✔ Test run with 53 tests in 1 suite passed after 0.003 seconds.

# 全量（最终）
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 316 tests in 29 suites passed after 0.266 seconds.
✔ Test run with 227 tests in 23 suites passed after 0.148 seconds.
$ grep -c '✘' /tmp/backend4-test-v04.log
0

# 构建
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **        # exit=0

# 禁用模式
$ grep -rn "fatalError\|try!" <Voice.swift> <VoiceCaptureMachineTests.swift>
# (无匹配，grep exit=1)
```

- **543 = 490 + 53**，0 failure；旧 490 条一条未改（本轮测试全在新文件）。
- 红→绿灵敏度：stub 上 53 条里 92 个 issue（「非法组合」组本来就是 `[.none]`，是唯一在 stub 上也通过的组），
  实现后全绿。
- 过程中发现并修复了 2 条**测试自身**缺陷（`start`/`tick` 的「非法组合」列表误含合法 phase，
  例：`.tick` 在 `.listening` 合法）；修复后删掉了因此不再使用的 `nonIdlePhases` 辅助属性。

边界证据摘要：

| 边界 | 断言 |
|---|---|
| 59.9 s | `phase == .listening`，`abs(elapsed − 59.9) < 1e-9`，`[.none]` |
| 60.0 s 有文本 | `.reviewing` + `[.stopListening, .presentForReview("时间到了")]`，`elapsed == 60` |
| 60.0 s 无文本 | `.failed(.tooLong(seconds: 60))`，整状态 `== .init(phase:elapsed:60, usedOnDevice:true)` |
| 120 × 0.5 s | 前 119 次 `[.none]`、仍 listening；第 120 次进 reviewing |
| 101 个 family emoji | `text.count == 100`，等于 `String(repeating: family, count: 100)` |
| 101 个 `e+U+0301` | 100 个组合字符，`unicodeScalars.count == 200`（按 Character 而不是 scalar） |
| 100 个 🇨🇳 | 不截断（按 Character 计数；按 UTF-16 会砍半） |
| 恰好 100 字 | partial 不截断仍在 listening；final 整段 reviewing |
| final `"   "` | `.failed(.recognitionFailed("没有识别到内容"))` |
| cancel × 6 phase | listening/awaiting → `[.stopListening]`；其余 `[.none]`；全部回到 `.idle` |
| retry | 累计 60s 失败后 retry → `.init(phase: .requestingPermission)` 全字段归零 |

## 变更文件清单

```
M Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift              (+103 / −1，仅 handle 函数体)
A Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/VoiceCaptureMachineTests.swift   (53 tests)
A docs/agent/tasks/backend/plan-v0.4.md
A docs/agent/tasks/backend/progress-v0.4.md
A docs/agent/tasks/backend/report-v0.4.md
```

（`build/DerivedData`、`ios/ReadDeep.xcodeproj` 由 `verify.sh build` 生成，已被 .gitignore 忽略。）

## 建议 commit message

```
feat(core): implement the voice capture state machine

Fill in VoiceCaptureMachine.handle exactly as SPEC-v0.4 §3 specifies: the
permission -> availability -> listening -> reviewing flow, the 60 s cap, the
maxCharacters truncation and the online-consent detour. Types, signatures and
the effect vocabulary are untouched; only the reducer body changes.

- only the phases the table allows act on each action; every other combination
  returns [.none] and leaves phase, text, elapsed and usedOnDevice unchanged.
- text is stored trimmed (inner newlines kept) and is treated as absent when
  empty, so an empty final transcript fails with recognitionFailed.
- truncation is by Character (grapheme clusters are never split) and outranks
  the final verdict: cut first, then enter reviewing.
- elapsed only accumulates on tick; reaching maxDuration reviews when there is
  text and fails with tooLong(maxDuration) when there is none.
- cancel stops the recognizer only from listening/awaitingOnlineConsent and
  resets the state; no path emits anything that sends a turn.
- 53 new tests in ReadDeepCoreBackendTests pin every row of the table plus the
  59.9/60.0 s boundary, the 100-Character limit (emoji, combining marks), an
  empty final, cancel from every phase, retry reset and the allowOnline effect
  order. 490 existing tests unchanged and green (543 total).
```

## 风险与后续

- 6 处表格未定义字段的取舍（见上）是本轮唯一可能与 test agent 解读分歧的地方；全部按
  「只改表格列出的字段」原则裁决，冲突时以 SPEC 为准集中改一处即可。
- `handle` 是纯函数，无并发/IO 风险；UI 侧若在 `.reviewing` 之后继续 `tick`，会得到 `[.none]`（已有测试）。
- App target 的真实 `SpeechTranscribing` 由 frontend 负责；Core 仍不 import Speech/AVFoundation（G6 不适用本轮）。

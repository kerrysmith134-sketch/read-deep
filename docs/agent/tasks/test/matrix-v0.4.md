# test matrix v0.4 — 语音状态机 `VoiceCaptureMachine`（SPEC §3 逐行）

> 依据 `SPEC-v0.4.md` §3（唯一真相）+ `Voice/Voice.swift` 冻结类型；**不参考 backend 实现**。
> 文件：`Packages/ReadDeepCore/Tests/ReadDeepCoreTests/VoiceMachineTests.swift`。
> 每行 = 一条 `@Test`（名为字面量，便于 `--filter` 定位）；共 **65 条**（A 33 / B 8 / C 9 / D 5 / E 5 / F 5），分 6 套；本 worktree 的 stub 态 2 通过、63 预期失败，main 实现态 65/65 通过。

## 1. §3 表格逐行映射（A 套 25 条；表中 4 行在 B/C 套验证）

| §3 行 | Action / 前置 phase | 期望 | 用例 |
|---|---|---|---|
| 初始 | — | 四字段全零、phase `.idle` | `initial state is idle with every field zeroed` |
| .start | `.idle` | `requestingPermission` + `[.requestPermission]` | `start from idle requests permission` |
| .start | `.failed` | 同上，且 text/elapsed/usedOnDevice 归零（SPEC 补充 2） | `start from failed resets text elapsed and usedOnDevice` |
| .retry | `.failed` | 同 `.start` | `retry from failed behaves exactly like start` |
| .permission(false) | `.requestingPermission` | `failed(.permissionDenied)` + `[.fail]` | `permission denied fails with permissionDenied and emits fail` |
| .permission(true) | `.requestingPermission` | 四字段不变 + `[.none]` | `permission granted leaves the state untouched and waits` |
| .availability(available(onDevice:true)) | `.requestingPermission` | `listening`、`usedOnDevice=true`、`[.beginListening(true)]` | `availability on-device starts listening with the on-device preference` |
| .availability(available(onDevice:false)) + prefer | 同上 | `awaitingOnlineConsent`、`[.requestOnlineConsent]`（**不** listening） | `availability off-device with preferOnDevice asks for online consent` |
| .availability(available(onDevice:false)) + !prefer | 同上 | `listening`、`usedOnDevice=false`、`[.beginListening(false)]` | `availability off-device without preferOnDevice listens online` |
| .availability(.permissionDenied) | 同上 | `failed(.permissionDenied)` + `[.fail]`（与 `.permission(false)` 同码但不同入口） | `availability permissionDenied fails with permissionDenied` |
| .availability(.unsupported(msg)) | 同上 | `failed(.unsupportedDevice(msg))`，msg 透传 | `availability unsupported carries the message into unsupportedDevice` |
| .allowOnline | `.awaitingOnlineConsent` | `listening`、`usedOnDevice=false`、`[.beginListening(false), .announce("已改用在线识别")]` | `allowOnline switches to online listening and announces it` |
| .transcript 部分 | `.listening` | `text = trim(t.text)`、`[.none]`、仍 listening | `a partial transcript replaces the text and emits nothing` |
| .transcript 部分（trim） | 同上 | 首尾空白去掉、内部换行保留 | `a partial transcript trims the edges and keeps inner newlines` |
| .transcript final 非空 | 同上 | `reviewing` + `[.stopListening, .presentForReview(text)]` | `a final transcript enters review with the full text` |
| .transcript final 空 | 同上 | `failed(.recognitionFailed("没有识别到内容"))` + `[.stopListening, .fail]` | `a final empty transcript fails with recognitionFailed` |
| .transcript final 全空白 | 同上 | 视同空 → 同上（补充 1） | `a final whitespace-only transcript counts as empty` |
| .transcript 超长 | 同上 | 截断到 `maxCharacters`（按 Character）→ `reviewing` + `[.stopListening, .presentForReview(截断)]` | `a 120-character partial is truncated to 100 and reviewed`（C 套） |
| .tick 未到上限 | `.listening` | `elapsed += delta` + `[.none]` | `a tick below the cap accumulates elapsed and emits nothing`（B 套） |
| .tick 到上限有文本 | 同上 | `reviewing` + `[.stopListening, .presentForReview(text)]` | `exactly 60.0 seconds with text enters review`（B 套） |
| .tick 到上限无文本 | 同上 | `failed(.tooLong(seconds: maxDuration))` + `[.stopListening, .fail]` | `exactly 60.0 seconds without text fails tooLong`（B 套） |
| .stop 有文本 | `.listening` | `reviewing` + `[.stopListening, .presentForReview(text)]` | `stop with text enters review` |
| .stop 无文本 | `.listening` | `.idle` + `[.stopListening]`，`elapsed = 0` | `stop without text returns to idle and resets elapsed` |
| .cancel | `.listening` | `.idle` 全字段归零 + `[.stopListening]` | `cancel from listening stops listening and resets everything` |
| .cancel | `.awaitingOnlineConsent` | `.idle` + `[.stopListening]` | `cancel from awaitingOnlineConsent stops listening` |
| .cancel | `.reviewing` | `.idle` + `[.none]` | `cancel from reviewing emits nothing and resets` |
| .cancel | `.failed` | `.idle` + `[.none]` | `cancel from failed emits nothing` |
| .cancel | `.requestingPermission` | `.idle` + `[.none]` | `cancel from requestingPermission emits nothing` |
| .cancel | `.idle` | 属"其他组合"：`[.none]` + 状态不变 | `cancel from idle is a no-op` |

## 2. 非法 phase no-op（A 套尾，8 条）

每个 action 在**不允许的 phase** 下必须 `[.none]` 且 phase/text/elapsed/usedOnDevice **逐字段不变**
（listening / reviewing / failed 夹具带非零 `text`/`elapsed`/`usedOnDevice`，能抓到"误重置"）。

| Action | 允许 phase | 断言为 no-op 的 phase |
|---|---|---|
| `.start` | idle、failed | requestingPermission、awaitingOnlineConsent、listening、reviewing |
| `.retry` | failed | idle、requestingPermission、awaitingOnlineConsent、listening、reviewing |
| `.permission` | requestingPermission | idle、awaitingOnlineConsent、listening、reviewing、failed |
| `.availability` | requestingPermission | idle、awaitingOnlineConsent、listening、reviewing、failed |
| `.allowOnline` | awaitingOnlineConsent | idle、requestingPermission、listening、reviewing、failed |
| `.transcript` | listening | idle、requestingPermission、awaitingOnlineConsent、reviewing、failed |
| `.tick` | listening | idle、requestingPermission、awaitingOnlineConsent、reviewing、failed |
| `.stop` | listening | idle、requestingPermission、awaitingOnlineConsent、reviewing、failed |

> 注：`requestingPermission` / `awaitingOnlineConsent` 的字段天然为零（无法在此之前写入文本），
> 故这两相只断言不变；listening/reviewing/failed 三相加强为"非零字段不得被清"。

## 3. 60s 边界（B 套，8 条）

| 用例 | 输入 | 断言 |
|---|---|---|
| `a tick below the cap accumulates elapsed and emits nothing` | tick(30) | elapsed 30、listening、`[.none]` |
| `59.9 seconds is still listening` | tick(59.9) | elapsed 59.9、listening、`[.none]`（严格 `< 60` 不触发） |
| `exactly 60.0 seconds with text enters review` | 文本 + tick(60) | reviewing、elapsed 60、`[.stopListening, .presentForReview(text)]` |
| `exactly 60.0 seconds without text fails tooLong` | tick(60) | `failed(.tooLong(seconds: 60))`、`[.stopListening, .fail]` |
| `120 UI ticks of 0.5 s cross the cap exactly at 60` | 0.5×119 / 第 120 次 | 119 次后 listening（59.5）；第 120 次 reviewing、elapsed 60.0 精确 |
| `ticking past the cap with text still reviews with the last text` | tick(59)+tick(2) | reviewing、elapsed 61、presentForReview 用最后文本 |
| `tooLong carries the policy duration not the elapsed time` | policy 2s、tick(5) | `.tooLong(seconds: 2)`（≠ elapsed 5） |
| `a custom maxDuration still reviews at its own boundary` | policy 2s、文本 + tick(1.5)+tick(0.5) | 1.5s listening；2.0s → reviewing |

浮点策略：只用 0.5 / 60 / 59.9 这类**可精确表示或单次赋值**的量，避免累加漂移导致假红。

## 4. maxCharacters=100（C 套，9 条）

| 用例 | 输入 | 断言 |
|---|---|---|
| `a 120-character partial is truncated to 100 and reviewed` | 120 汉字 partial | text.count==100、reviewing、`[.stopListening, .presentForReview(截断)]` |
| `truncation counts Characters not UTF-16 units` | 120 × `👨‍👩‍👧‍👦`（每簇 7 个 scalar） | count==100、`== String(prefix(100))`、不以 ZWJ 结尾（不截半） |
| `truncation keeps the leading characters` | 120 字符（前 10 个已知） | prefix 前 10 个字符一致 |
| `a final transcript is truncated the same way` | final 150 字符 | reviewing、presentForReview 长度 100 |
| `text exactly at the limit is not truncated` | final 100 字符 | text==原文（100）、reviewing |
| `a partial transcript exactly at the limit keeps listening` | partial 100 字符 | listening、`[.none]`、text 100 |
| `one character over the limit drops only the excess` | final 101 字符 | text.count==100、reviewing |
| `truncation applies after trimming` | `"  " + 120 + "  "` | 先 trim 后截：count==100、等于 trim 后前缀 |
| `the default policy caps at 5000 characters` | 5001 字符 | text.count==5000、reviewing |

## 5. 「不会自动发送」（D 套，5 条）

| 用例 | 证据 |
|---|---|
| `the full flow ends in review and never emits a send-like effect` | start→permission(true)→availability(onDevice:true)→partial×2→final，**逐 effect 断言完整序列**；且 `isSendLike` 全覆盖 switch（effect 词表一旦多出 send 类用例即编译失败）；`presentForReview` 全流程仅 1 次且为最后一个 effect |
| `every terminal path stops listening before presenting for review` | final / tick 到顶 / stop 三条终点均 `[.stopListening, .presentForReview(...)]`，顺序固定 |
| `no failure path presents text for review` | final 空、tooLong 两条失败路径不含 `.presentForReview` |
| `a second final transcript in review is ignored and sends nothing` | reviewing 下再收 final → `[.none]`、状态不变（不得二次 present/自动提交） |
| `the online fallback still waits for a final transcript` | allowOnline 后仅 listening，未产生 `.presentForReview` |

## 6. trim 语义（E 套 5 条 + A 套内 2 条）

| 用例 | 断言 |
|---|---|
| `trim removes leading and trailing whitespace` | `"  你好  "` → `"你好"` |
| `trim preserves inner newlines and spaces` | `"  第一行\n第二行  "` → `"第一行\n第二行"`（换行不被折成空格） |
| `a whitespace-only final transcript fails instead of reviewing` | 先有 partial 文本，再 final `"  \n "` → recognitionFailed |
| `a whitespace-only stop is treated as no text` | partial `"   "` + tick(10) → text ""；stop → idle、elapsed 0、`[.stopListening]` |
| `ticking to the cap with whitespace-only text fails tooLong` | partial `"   "` + tick(60) → `.tooLong(60)`（不是 reviewing 空文本） |

## 7. 冻结边界（F 套，5 条；main §3 "边界" 补充 6 条）

> main 的 `74badcc` 把实现已接受的边界写进了 §3。本 worktree 的 `SPEC-v0.4.md` 停在 `b70a5fa`（少这 6 条），
> 但断言的仍是 main 的 §3 文本，故不受影响。

| 用例 | §3 边界 | 断言 |
|---|---|---|
| `a final empty transcript clears the text` | final 空文本时 `text = ""` | 先有 partial `"半句"`，final 空 → `.failed(.recognitionFailed)` 且 `text == ""` |
| `a transcript never changes usedOnDevice` | `.transcript` 不改 `usedOnDevice` | on-device → `true`；partial/final 的 `usedOnDevice: false` 均不得覆盖 |
| `elapsed is not clamped when it passes the cap` | `.tick` 不夹 `elapsed` | policy 2s、tick(65) → `.failed(.tooLong(2))` 且 `elapsed == 65` |
| `maxCharacters of zero truncates to an empty review` | `maxCharacters <= 0` 视为 0 | policy 0、final `"一些字"` → `reviewing`、`text == ""`、`presentForReview("")` |
| `stop without text also resets usedOnDevice` | `.stop` 无文本连 `usedOnDevice` 一起重置 | 整个 state `== .idle`（含 `usedOnDevice == false`） |

（第 6 条 `.cancel` 从 `.requestingPermission` 返回 `[.none]` 已在 A 套 `cancel from requestingPermission emits nothing` 覆盖。）

## 8. 有意不测（缺口）

- **reviewing 态 `elapsed` 是否继续累加**：§3 未规定，只断言 phase/effects/text（tick 到顶的 60/61 有断言）。
- **`.stop` 进入 reviewing 后的 `elapsed`**：未规定，不 assert。
- **真实麦克风/Apple Speech**：Core 不 import Speech（SPEC §2），App 层由 frontend 覆盖。

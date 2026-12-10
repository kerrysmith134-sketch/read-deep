# SPEC v0.4 — 第四轮：语音输入（Apple Speech，端上优先）

> 状态：冻结（2026-12-10）。Owner：lead。基础行为见 v0.1–v0.3；冲突时本文优先。

---

## 0. 目标

会话输入支持语音：麦克风 → 权限 → 端上优先识别 → 60 秒上限 → **转写文本进入可编辑确认** →
用户点「发送」才进入陪读。权限拒绝 / 端上模型缺失 / 识别失败都必须退回文字输入，不阻塞。

不做：语音播报（TTS）、多语言、真机识别质量调参、音频持久化。

---

## 1. 契约（`Voice/Voice.swift` 已冻结）

类型：`VoiceAvailability`、`VoiceTranscript`、`VoiceError`、`SpeechTranscribing`、`VoicePolicy`、
`VoiceCapturePhase`、`VoiceCaptureState`、`VoiceCaptureAction`、`VoiceCaptureEffect`、
`VoiceCaptureMachine`。

- backend 只替换 `VoiceCaptureMachine.handle` 的函数体；签名/类型/枚举不许改。
- 其他 agent 只读。
- `SpeechTranscribing` 的真实实现放 **App target**（frontend），Core 不 import Speech/AVFoundation。

---

## 2. 所有权

| Agent | 分支 | worktree | 范围 |
|---|---|---|---|
| backend | `backend` | `.agents/worktrees/backend` | `Voice/Voice.swift` 的 `handle` 实现 + 自有测试（Backend target） |
| frontend | `frontend` | `.agents/worktrees/frontend` | App：`AppleSpeechTranscriber`、会话输入 UI、`-screen voice` |
| test | `tests` | `.agents/worktrees/tests` | `Tests/ReadDeepCoreTests/VoiceMachineTests.swift` |
| lead | `main` | 主工作区 | 契约、SPEC、Info.plist、合并推送 |

冻结：`Contracts.swift`、`Transport.swift`、`Voice/Voice.swift` 的类型部分、`Package.swift`。

---

## 3. 状态机行为（逐字契约）

初始 `state = .idle`，`elapsed = 0`，`text = ""`，`usedOnDevice = false`。`handle` 返回 effect 数组。

| Action | 允许的 phase | 结果 |
|---|---|---|
| `.start` | `.idle`、`.failed` | `state = .init(phase: .requestingPermission)`；effects `[.requestPermission]` |
| `.retry` | `.failed` | 同 `.start` |
| `.permission(granted: false)` | `.requestingPermission` | `phase = .failed(.permissionDenied)`；`[.fail(.permissionDenied)]` |
| `.permission(granted: true)` | `.requestingPermission` | 状态不变；`[.none]`（等 `.availability`） |
| `.availability(.available(onDevice: true))` | `.requestingPermission` | `phase = .listening`，`usedOnDevice = true`；`[.beginListening(preferOnDevice: true)]` |
| `.availability(.available(onDevice: false))` + `policy.preferOnDevice` | `.requestingPermission` | `phase = .awaitingOnlineConsent`；`[.requestOnlineConsent]` |
| `.availability(.available(onDevice: false))` + `!preferOnDevice` | `.requestingPermission` | `phase = .listening`，`usedOnDevice = false`；`[.beginListening(preferOnDevice: false)]` |
| `.availability(.permissionDenied)` | `.requestingPermission` | `phase = .failed(.permissionDenied)`；`[.fail(.permissionDenied)]` |
| `.availability(.unsupported(msg))` | `.requestingPermission` | `phase = .failed(.unsupportedDevice(msg))`；`[.fail(...)]` |
| `.allowOnline` | `.awaitingOnlineConsent` | `phase = .listening`，`usedOnDevice = false`；`[.beginListening(preferOnDevice: false), .announce("已改用在线识别")]` |
| `.transcript(t)`，`!t.isFinal` | `.listening` | `text = t.text`（trim 首尾空白）；`[.none]` |
| `.transcript(t)`，`t.isFinal`，trim 后非空 | `.listening` | `phase = .reviewing`；`[.stopListening, .presentForReview(text)]` |
| `.transcript(t)`，`t.isFinal`，trim 后为空 | `.listening` | `phase = .failed(.recognitionFailed("没有识别到内容"))`；`[.stopListening, .fail(...)]` |
| `.transcript` 使 `text.count > policy.maxCharacters` | `.listening` | 截断到 `maxCharacters`（按 Character），`phase = .reviewing`；`[.stopListening, .presentForReview(截断后)]` |
| `.tick(delta)` | `.listening` | `elapsed += delta`；未到上限 → `[.none]`；`elapsed >= maxDuration` 且有文本 → `.reviewing` + `[.stopListening, .presentForReview(text)]`；无文本 → `.failed(.tooLong(seconds: maxDuration))` + `[.stopListening, .fail(...)]` |
| `.stop` | `.listening` | 有文本 → `.reviewing` + `[.stopListening, .presentForReview(text)]`；无文本 → `.idle` + `[.stopListening]`（`elapsed = 0`） |
| `.cancel` | 任意非 `.idle` | `state = .idle`；若原 phase 是 `.listening` 或 `.awaitingOnlineConsent` → `[.stopListening]`，否则 `[.none]` |
| 其他组合 | — | `[.none]`，状态不变 |

补充：

- `text` 存 trim 首尾后的值（内部换行保留）；空文本视为无文本。
- `.start`/`.retry` 重置 `text`、`elapsed`、`usedOnDevice`；`.cancel` 全部重置。
- **任何路径都不会自动发送**；只有 `.presentForReview` 之后由 UI 显式确认。
- `policy.maxDuration` 默认 60 秒；`tick` 只累加，不自行定时。
- 边界（backend 实现为准，已接受）：
  - final 空文本时 `text = ""`（先清空再进 `.failed`）；
  - `.transcript` 不改 `usedOnDevice`（该值只由 availability/allowOnline 决定）；
  - `.tick` 不夹 `elapsed`（允许超过 60 用于断言）；
  - `maxCharacters <= 0` 视为 0（防 trap）；
  - `.stop` 无文本时连 `usedOnDevice` 一起重置；
  - `.cancel` 从 `.requestingPermission` 返回 `[.none]`（尚未开始录音）。

---

## 4. frontend（App）

1. `AppleSpeechTranscriber: SpeechTranscribing`（App target，`import Speech`、`AVFoundation`）：
   - locale `zh-CN`；`SFSpeechRecognizer.requestAuthorization` + `AVAudioApplication.requestRecordPermission()`；
   - `availability()`：未授权/受限 → `.permissionDenied`；识别器 nil → `.unsupported`；
     `supportsOnDeviceRecognition == true` → `.available(onDevice: true)`，否则 `.available(onDevice: false)`；
   - `start`：`AVAudioSession` `.record/.measurement`，`installTap` 到 input node，`SFSpeechAudioBufferRecognitionRequest`
     （`requiresOnDeviceRecognition = prefer && supports`，`shouldReportPartialResults = true`），
     以 `AsyncThrowingStream` 吐 partial/final；
   - `stop`：endAudio + 移除 tap + deactivate session；`cancel`：额外 `task.cancel()`；
   - 错误映射：`kAFAssistantErrorDomain` 1101 → `.onDeviceModelMissing`；1110/1117 等 → `.recognitionFailed`；
   - 不写音频文件、不打印转写内容；不使用第三方 SDK。
2. 会话输入（`SessionView`）：
   - 输入框左侧麦克风按钮（`accessibilityIdentifier("session.mic")`）；
   - 按住/点击开始：先权限，再按状态机 effect 驱动；录音条显示计时（0–60s）、部分转写、停止按钮；
   - `.awaitingOnlineConsent`：弹确认「端上模型未安装，改用在线识别？」→ 允许/取消；
   - `.reviewing`：底部 sheet 显示可编辑全文 + 「发送」「取消」；**只有点发送才调用 `sendTurn`**；
   - `.failed`：toast 文案 + 保持文字输入；权限拒绝给「去设置」提示（可用 `UIApplication.openSettingsURLString`）；
   - 计时用 0.5s tick 驱动 `VoiceCaptureMachine.tick`；
   - 无障碍：录音中提供停止按钮 identifier `voice.stop`，确认发送 `voice.review.send`。
3. `-screen voice`：用 App 内 `DemoSpeechTranscriber`（逐字吐假转写，不请求麦克风）驱动同一状态机，
   截图展示录音中 + 确认 sheet 两个状态（`build/screens/voice-listening.png`、`voice-review.png`）。
4. 其他界面不变；启动不请求麦克风权限（只在用户点麦克风时请求）。

---

## 5. test

`Tests/ReadDeepCoreTests/VoiceMachineTests.swift`（≥30 条）：

- 上表每一行一条（正常/错误/非法 phase no-op）；
- 60 秒上限：58s → listening、61s 有文本 → reviewing、61s 无文本 → failed(.tooLong)；
- 100 个字符上限截断（按 Character，含 emoji）；
- final 空文本 → `.recognitionFailed`；
- cancel 从 listening/awaitingOnlineConsent/reviewing/failed 各一条，effect 与状态正确；
- retry 从 failed 重置 text/elapsed；
- 全流程：start → permission(true) → availability(onDevice:true) → partial → final → reviewing（断言不自动发送）。

回归：490 条不许退化。

---

## 6. 验收门

- **G1** `swift test` 全绿（490 + 新增）。
- **G2** `xcodebuild build` 成功。
- **G3** `-screen voice` 两张截图非空白；真机/模拟器不请求权限于启动路径。
- **G4** 会话发送路径上「语音→`sendTurn`」只发生在确认之后（代码 + 测试证据）。
- **G5** `Contracts.swift`/`Transport.swift`/`Voice.swift` 类型部分/`Package.swift` 未改。
- **G6** 无音频落盘、无转写日志、无第三方 SDK。

## 7. Git

同前：worktree 内改，不 commit/push；report 给变更清单 + 建议 commit message。

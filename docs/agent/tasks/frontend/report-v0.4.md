# frontend report v0.4 — 语音输入（Apple Speech，端上优先）

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 计划 → [plan-v0.4.md](plan-v0.4.md)，过程 → [progress-v0.4.md](progress-v0.4.md)。
> **未 commit / 未 push**，改动全部留在工作区。`Packages/**`、`ios/project.yml` 0 diff。

## 1. 交付（一句话）

会话输入接上语音：`AppleSpeechTranscriber`（`zh-CN`、端上优先、音频不落盘、转写不进日志）
→ 冻结的 `VoiceCaptureMachine` → 录音条（0–60 s 计时 + 部分转写）→ 可编辑确认 sheet →
**只有点「发送」才 `sendTurn`**；权限拒绝 / 端上模型缺失 / 识别失败都退回文字输入，不阻塞；
`-screen voice` / `-screen voiceReview` 用 App 内 `DemoSpeechTranscriber` 驱动同一状态机。

## 2. 接线点（文件 + 行号）

### 2.1 识别器 `ios/ReadDeep/Voice/AppleSpeechTranscriber.swift`

| 事项 | 位置 |
|---|---|
| locale `zh-CN` | `:16` |
| `availability()`：未授权/受限 → `.permissionDenied`；识别器 nil → `.unsupported`；`supportsOnDeviceRecognition` → `.available(onDevice:)` | `:32-43` |
| `requestPermission()` = `SFSpeechRecognizer.requestAuthorization` + `AVAudioApplication.requestRecordPermission()` | `:45-84` |
| `start(onDevicePreferred:)`：`.record/.measurement` + `installTap` + `SFSpeechAudioBufferRecognitionRequest`（`requiresOnDeviceRecognition = prefer && supports`、`shouldReportPartialResults = true`）→ `AsyncThrowingStream` | `:86-147` |
| 模拟器/占空输入（`sampleRate == 0`）先拒绝，不让 AVAudioEngine 抛 ObjC 异常 | `:124-129` |
| `stop()` = `endAudio` + 移 tap + 停引擎 + deactivate session + 关流 | `:152-154`（`finish` `:195`、`teardownAudio` `:210`） |
| `cancel()` = 额外 `recognitionTask.cancel()` | `:156-163` |
| 错误映射：1101 → `.onDeviceModelMissing`；1110/1117 → `.recognitionFailed("识别被中断了…")`；203/216 → 「这次没听清」；`NSURLErrorCancelled` → `.cancelled` | `:238-256` |
| 不落盘 / 不打印 | 文件内无 `FileManager`/`AVAudioFile`/`write`/`print`/`Logger` |

### 2.2 UI 侧解释器 `ios/ReadDeep/Voice/VoiceCaptureModel.swift`

| 事项 | 位置 |
|---|---|
| 状态机唯一持有者（`VoiceCaptureMachine(policy:)`） | `:53-56` |
| `.start` / `.stop` / `.cancel` / `.allowOnline` / `.denyOnline` | `:67-91` |
| `takeReviewText()`：trim 非空才返回，随后 `.cancel` 收状态 | `:94-101` |
| effect 解释器 | `:123-152` |
| 0.5 s ticker（只在 `.listening` 累加，离开即停） | `:188-199` |
| 转录流消费；流内报错先 `.stop`（有文本进 reviewing）再 toast，不丢字 | `:154-177` |
| 无 `AppContainer` 引用、无 `sendTurn` 调用 | 全文 |

### 2.3 会话页 `ios/ReadDeep/Features/Session/SessionView.swift`

| 事项 | 位置 |
|---|---|
| `@State private var voice = VoiceCaptureModel()` | `:20` |
| 麦克风按钮（输入框左侧，`session.mic`） | `:447-468` |
| 录音条 `VoiceRecordingBar`（`voice.timer`/`voice.partial`/`voice.stop`/`voice.cancel`） | `:430-438` |
| 权限拒绝行 `VoicePermissionHint`（`voice.settings` → `UIApplication.openSettingsURLString`） | `:441-445`、`:597-600` |
| 在线识别确认 alert（允许/取消） | `:70-75` |
| 确认 sheet（`voice.review.text`/`voice.review.send`/`voice.review.cancel`） | `:62-69` |
| 注入识别器 + 演示路由自动开始 | `:575-586` |
| `sendVoiceReview()`：取文本 → 填进 `input` → 调 `send()` | `:589-595` |
| **`send()` 仍是本文件唯一 `app.sendTurn` 调用点** | `:618-624` |
| `.failed` 文案 → toast；文字输入全程可用 | `:602-616` |

### 2.4 注入与演示路由 `ios/ReadDeep/App/AppContainer.swift`

| 事项 | 位置 |
|---|---|
| `let speech: any SpeechTranscribing` | `:96` |
| 真机 → `AppleSpeechTranscriber()`；`-screen voice` → `DemoSpeechTranscriber(completes: false)`；`-screen voiceReview` → `(completes: true)` | `:192-200` |
| `ScreenshotScreen` 新增 `.voice` / `.voiceReview` | `:30-31` |
| 两个路由复用 `prepareSessionScreenshot()` | `:455-457` |

## 3. 状态机 effect 处理表（App 侧）

| effect | 谁处理 | 行为 |
|---|---|---|
| `.requestPermission` | `VoiceCaptureModel.run` `:129-135` | `transcriber.requestPermission()` → `.permission(granted:)`；拒绝即 `.fail(.permissionDenied)`，不再问 availability |
| `.beginListening(prefer)` | `:137-138` → `beginListening` `:154-177` | `start(onDevicePreferred:)` 取流并消费 → `.transcript(_)`；同时起 0.5s ticker |
| `.stopListening` | `:139-140` → `:179-186` | 停 ticker → `transcriber.stop()` → 取消流任务 |
| `.requestOnlineConsent` | `:141-142` | `isConsentPresented = true`（系统 alert），文案「端上模型未安装，改用在线识别？」 |
| `.presentForReview(text)` | `:143-145` | `reviewText = text`；`isReviewPresented = true`（可编辑 sheet） |
| `.fail(error)` | `:146-147` | `onFailure` → `app.showToast`；`.permissionDenied` 额外渲染「去设置」行 |
| `.announce(text)` | `:148-149` | `onAnnounce` → `app.showToast`（如「已改用在线识别」） |
| `.none` | `:127-128` | 忽略 |

补充：`tick` 由 UI 每 0.5 s 发起（`:188-199`），机器只累加；转录流中断时 App 补 `.stop`
再 toast（`:167-175`），所以「有文本就先给确认，没有文本才回 idle」。

## 4. 三个设计决策

1. **识别器用 class + NSLock，不用 actor**：`installTap` 回调在音频实时线程，只能碰局部捕获的
   `request`；其余 6 个短状态（request/task/continuation/usesOnDevice/isTapped/…）由锁保护。
2. **效果解释器在 App，不在 Core**：`handle` 保持纯函数；UI 负责把 effect 翻译成
   `await transcriber.*`、sheet、toast。Core 不 import Speech/AVFoundation。
3. **只有确认才发送**：`VoiceCaptureModel` 拿不到 `AppContainer`；确认 sheet 的「发送」把文本
   填回输入框，复用 `send()`（唯一 `sendTurn` 调用点）。`.reviewing` 期间取消 → `.cancel` →
   `.idle`，文本丢弃且明确告知「不发送就什么都不发生」。

## 5. 截图（真实执行 + `read_image` 目检）

两张图都是 `bash scripts/verify.sh ui` 装好之后，用同一份二进制、只换启动参数截的；
识别器是 `DemoSpeechTranscriber`，状态机是 backend 的最终实现（见 §5.1）。

```bash
cd /Users/kerrychu/read-together/.agents/worktrees/frontend
bash scripts/verify.sh ui
D=278C8585-8633-4061-B856-9F7CC235C5C0
xcrun simctl terminate $D com.readdeep.app 2>/dev/null
xcrun simctl launch $D com.readdeep.app -screen voice
sleep 5 && xcrun simctl io $D screenshot build/screens/voice-listening.png
xcrun simctl terminate $D com.readdeep.app
xcrun simctl launch $D com.readdeep.app -screen voiceReview
sleep 8 && xcrun simctl io $D screenshot build/screens/voice-review.png
```

| 文件 | 状态 | 目检结论 |
|---|---|---|
| `build/screens/voice-listening.png` | 录音中 | 录音条在输入框上方：`● 正在听` + `端上识别` pill + `0:04 / 1:00` 计时（0.5s tick 真的在走）+ 进度条 + 部分转写「差序格局。他把中国人的关系讲成水波纹，一圈圈推出去，越推越…」+ `取消` 与停止按钮；麦克风按钮变朱砂色；会话内容与 v0.3 一致（未被遮挡） |
| `build/screens/voice-review.png` | 确认 sheet | 标题「确认这段文字」+ 副标题「改好再发送 · 语音不会自己发出去」；可编辑全文（31 字，光标在末尾，键盘已起）；`端上识别` + `录了 2 秒` + `31 字`；「发送」主按钮与「取消」；说明文案「发送后，这段字会原样进入陪读；不发送就什么都不发生。」 |

为什么两个延时不同：demo 逐字吐 90ms/字，`-screen voice`（`completes: false`）永远停在
listening，取 5 s 时计时约 0:04；`-screen voiceReview`（`completes: true`）要吐完 31 字再发
final，模拟器上大约 5.2 s 才进 reviewing，取 8 s 稳定拿到 sheet（同一延时 5 s 会截到转场前的
录音条，本报告如实记录这次试错）。

### 5.1 `Voice.swift` 的处理（重要）

本 worktree 的 `Voice/Voice.swift` 原本是冻结契约里的 stub（`handle` 返回 `[.none]`），
截图前由 lead 把 main 上 backend4 的最终实现同步进来**仅用于编译与截图**：

```bash
git show main:Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift \
  > Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift
```

截完已按 lead 要求还原：

```bash
git show HEAD:Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift \
  > Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift   # 回到 :138 的 stub
git diff --stat HEAD -- Packages     # 空 → Packages/** 最终 0 diff
```

（`git checkout -- …` 在本会话被沙箱挡住 `.git/worktrees/frontend/index.lock`，改用等价的
`git show HEAD:path > path` 还原；只写工作区文件，不碰 index。）**签名/逻辑一行未改**：
同步进来的内容与 main 逐字一致（`git diff main -- Packages/…/Voice.swift` 空）。

> 合并提示：还原后本分支的 `Voice.swift` 是 stub，merge 到 main 时请保留 main 的实现
> （`git checkout main -- Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift`）。
> 截图里行为来自 backend 的最终实现，不是本地临时实现。

### 5.2 「语音 → sendTurn 只在确认后」的代码证据

- 本文件 `send()`（`SessionView.swift:618-624`）是**唯一** `app.sendTurn` 调用点。
- 语音路径：`sendVoiceReview()`（`:589-595`）→ `takeReviewText()`（`VoiceCaptureModel.swift:94-101`，
  trim 后非空才返回）→ 把文本写回 `input` → 调 `send()`。
- `VoiceCaptureModel` 全文没有 `AppContainer` 引用、没有 `sendTurn`，状态机也不会产生
  「发送」效果（`VoiceCaptureEffect` 里没有这一类）。
- 局限：Xcode 27 无 Simulator.app，无法注入触摸，所以「点发送」这一步没有 UI 自动化证据，
  只有代码路径 + 状态机单测（tests 分支）两组证据。

## 6. 真机未验证项

- **真机/真麦克风未跑过**：本轮所有验证都在 iPhone 17 模拟器（iOS 27.2 runtime）上，识别器
  的真实采集路径（AVAudioSession 激活、`installTap` 的 sampleRate、Apple Speech 端上模型是否
  已装）无法在模拟器证明；模拟器只验证了「构建 + 路由 + 权限前的 UI」。
- **端上模型缺失分支（1101）未真机复现**：模拟器无离线模型，但走不到真实识别，错误映射只有
  代码依据。
- **`AVAudioApplication.requestRecordPermission()` 的首次弹窗**：模拟器无法代表真机的授权流程。
- **识别质量 / 60 s 上限的真实到达**：靠状态机 + Demo 逐字转写验证逻辑，未做 60 秒真录音。

## 7. 变更文件清单

新增：

```
ios/ReadDeep/Voice/AppleSpeechTranscriber.swift      255 行
ios/ReadDeep/Voice/VoiceCaptureModel.swift           198 行
ios/ReadDeep/Features/Session/VoiceCaptureViews.swift 255 行
ios/ReadDeep/Demo/DemoSpeechTranscriber.swift         90 行
docs/agent/tasks/frontend/plan-v0.4.md
docs/agent/tasks/frontend/progress-v0.4.md
docs/agent/tasks/frontend/report-v0.4.md
```

修改：

```
ios/ReadDeep/App/AppContainer.swift          +speech / +2 截图路由 / +prepareScreenshot 分支
ios/ReadDeep/Features/Session/SessionView.swift  +麦克风按钮 / 录音条 / 确认 sheet / 权限行 / toast
```

未改：`Packages/**`（含 `Voice/Voice.swift`，截图用的同步已还原，`git diff HEAD -- Packages` 为空）、
`ios/project.yml`、`Info.plist` 相关键（usage string 由 lead 在 main 上加好）。

构建：`bash scripts/verify.sh build` → `** BUILD SUCCEEDED **`（交付状态、Voice.swift 已还原后跑的
最后一次）；全程 0 Swift warning（仅 appintents 元数据提示）。

## 8. 建议 commit message

```
feat(voice): add Apple Speech input with confirm-before-send

- AppleSpeechTranscriber: zh-CN, on-device first, 1101/1110/1117 mapped,
  audio never persisted, transcripts never logged
- VoiceCaptureModel drives the frozen VoiceCaptureMachine: permission,
  availability, 0.5 s tick, partials, review gate
- Session composer: mic button (session.mic), recording bar (voice.stop),
  editable review sheet (voice.review.send); sendTurn stays confirm-only
- demo: DemoSpeechTranscriber behind -screen voice / voiceReview
```

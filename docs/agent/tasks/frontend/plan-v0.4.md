# frontend plan v0.4 — 语音输入（Apple Speech，端上优先）

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 依据：SPEC-v0.4 §3/§4、`Voice/Voice.swift`（只读契约）、v0.3 report。
> 模式：MiMo Plan → Build → Verify → Review。

## 1. 现状（读代码确认，带行号）

- 契约已冻结在 `Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift`：
  `VoiceAvailability`(24)、`VoiceTranscript`(30)、`VoiceError`(43)、`SpeechTranscribing`(53-59)、
  `VoicePolicy`(62)、`VoiceCapturePhase`(84)、`VoiceCaptureState`(98)、`VoiceCaptureAction`(115)、
  `VoiceCaptureEffect`(129)、`VoiceCaptureMachine`(140)。`handle` 目前是
  `[.none] // STUB`（`Voice.swift:138`），由 backend 实现；本 App 只消费。
- `SessionView`（`ios/ReadDeep/Features/Session/SessionView.swift:1-556`）：输入框
  `TextField` + 发送按钮的 `HStack`（`composerArea`，`:330-390`），`send()`（`:545`）只做
  「trim → 清空 → `app.sendTurn`」。**本轮唯一的 `sendTurn` 调用点必须仍然是这里**（语音只负责把
  文本填进来，然后走同一个 `send()`）。
- `AppContainer`（`App/AppContainer.swift`）：`@Observable @MainActor` 注入点；
  `ScreenshotScreen`（`:13-31`）枚举 + `prepareScreenshot()`（`:395-460`）分支；
  `prepareSessionScreenshot()`（`:470-495`）已经能造出一段完整会话。
- Core 源码直接编进 App target（`ios/project.yml` sources 含 `../Packages/.../ReadDeepCore`），
  因此 App 与 Core 同模块：**不能 `import ReadDeepCore`**，直接用类型名。
- Info.plist 两条 usage string 已在 `ios/project.yml:47-48`（lead 已加，本轮不动）。
- 图标 `.mic`/`.stop` 已在 `DesignSystem/Icons.swift:7/139/204`。

### 1.1 依赖缺口（已报 lead）

本 worktree 的 `handle` 仍是 stub，状态机永远停在 `.idle`。UI/识别器可以照契约写、build 能绿，
但 `-screen voice` 的截图必须让状态机真的走（permission → availability → listening → tick →
final → reviewing）。**最终交付要求 `Packages/**` diff = 0**，所以不手写 `handle`；等 backend 的
实现在 main 上后用 `git checkout main -- …/Voice.swift` 单向同步（不改一行），再截图。

## 2. 结构（新增 4 个文件，改 3 个）

```
ios/ReadDeep/
├── Voice/
│   ├── AppleSpeechTranscriber.swift   SpeechTranscribing 的真实实现（Speech + AVFoundation）
│   └── VoiceCaptureModel.swift        @MainActor @Observable：状态机 effect → UI 状态
├── Features/Session/VoiceCaptureViews.swift
│                                      录音条 / 确认 sheet / 权限提示（纯视图）
├── Demo/DemoSpeechTranscriber.swift   截图演示用识别器（逐字吐假转写，不碰麦克风）
└── (改) App/AppContainer.swift        +let speech、+ScreenshotScreen .voice/.voiceReview、+prepareScreenshot 分支
   (改) Features/Session/SessionView.swift  +麦克风按钮、录音条、确认 sheet、失败 toast
```

## 3. 设计决策

### 3.1 识别器：final class + NSLock，而不是 actor

`SpeechTranscribing` 是 `Sendable` 协议，`start` 要返回 `AsyncThrowingStream`，而 `installTap`
的回调在音频实时线程上。actor 会让「音频线程把 buffer 追加给 request」变成跨隔离访问；
用 `final class AppleSpeechTranscriber: SpeechTranscribing, @unchecked Sendable` + `NSLock`
保护 6 个短状态（request / recognitionTask / continuation / usesOnDevice / isTapped / isLive），
音频线程只碰**局部捕获**的 `request`，是这条路上最不会出现数据竞争的形状。

### 3.2 效果处理：UI 侧异步解释器

`VoiceCaptureMachine.handle` 是纯函数，App 侧 `VoiceCaptureModel` 做唯一解释器：

| effect | App 行为 |
|---|---|
| `.requestPermission` | `transcriber.requestPermission()` → `handle(.permission(granted:))` |
| `.beginListening(prefer)` | `transcriber.start()` → 消费流（`transcript`）；同时起 0.5s ticker |
| `.stopListening` | 停 ticker → `transcriber.stop()` → 关流 |
| `.requestOnlineConsent` | `isConsentPresented = true` |
| `.presentForReview(text)` | `reviewText = text`；`isReviewPresented = true` |
| `.fail(error)` | `onFailure(error)` → `app.showToast` + 权限拒绝时额外给「去设置」行 |
| `.announce(text)` | `onAnnounce(text)` → `app.showToast` |

识别流中途报错时：先 `.stop`（有文本就进 reviewing，不丢字）再 toast，绝不静默。

### 3.3 只有确认才发送

`VoiceCaptureModel` 没有 `sendTurn` 的引用；会话页 `send()` 仍是唯一发送入口。
确认 sheet 的「发送」→ `takeReviewText()`（trim 后非空）→ `app.sendTurn(text)`。
`.reviewing` 期间取消 → `.cancel` → `.idle`，文本丢弃（明确告知：取消即不发送）。

### 3.4 启动不请求权限

`AppleSpeechTranscriber()` 的 init 只创建 `AVAudioEngine` 与 `Locale`，不碰
`requestAuthorization` / `requestRecordPermission` / `AVAudioSession`。权限只在
`VoiceCaptureModel.start()` → `.requestPermission` effect 时请求。

### 3.5 演示路由

`-screen voice` / `-screen voiceReview` 与真机走**同一个** `VoiceCaptureModel` +
`VoiceCaptureMachine`，只换注入的 `SpeechTranscribing`（`DemoSpeechTranscriber`）。
`DemoSpeechTranscriber(completes:)`：`voice` 只吐 partial（停在 listening 好截录音条），
`voiceReview` 吐完 partial 再吐 final（自动进 reviewing，截确认 sheet）。

## 4. 成功判据

- [x] `bash scripts/verify.sh build` → BUILD SUCCEEDED，0 Swift warning。
- [x] `bash scripts/verify.sh ui` → 安装启动。
- [x] `-screen voice` / `-screen voiceReview` 两张截图非空白，且分别是「录音中」与「确认 sheet」。
- [x] `Packages/**`、`ios/project.yml` 0 diff；App 内 0 `import ReadDeepCore`；0 第三方。
- [x] 无 `fatalError`/`try!`/`as!`；不写音频文件；`print` 里没有转写文本；启动路径不请求权限。

## 5. 风险

| 风险 | 处置 |
|---|---|
| `AVAudioApplication.requestRecordPermission` 在 iOS 18 SDK 的 Swift 签名与预期不同 | 用 completion-handler + `withCheckedContinuation`，编译即验证 |
| 模拟器无输入设备，`inputNode.outputFormat(forBus: 0).sampleRate == 0` | `start` 里显式 guard，return `.unsupportedDevice` 而不是让 AVAudioEngine 抛 ObjC 异常 |
| `removeTap` 被调两次 | `isTapped` 标志位，teardown 幂等 |
| 状态机 stub 导致截图空白 | 见 §1.1：等 backend 的 `handle` 落 main 后单向同步 |

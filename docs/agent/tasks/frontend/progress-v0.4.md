# frontend progress v0.4 — 语音输入

> 分支 `frontend`，worktree `.agents/worktrees/frontend`（`pwd` 已确认）。
> 计划 → [plan-v0.4.md](plan-v0.4.md)，报告 → [report-v0.4.md](report-v0.4.md)。

## 1. Plan

| 步骤 | 结果 |
|---|---|
| 读 SPEC-v0.4 §3/§4、`Voice/Voice.swift`、`SessionView`、`AppContainer` | 契约 10 个类型逐个对过；`handle` 仍是 stub（`Voice.swift:138`） |
| 读 v0.3 report + 现有 Demo 层 | Demo 仓库/DemoCoachClient 的注入方式可复用，识别器用同一套注入 |
| 选型 | 识别器 `final class + NSLock`（音频线程只碰局部 request）；UI 侧一个 `@MainActor @Observable VoiceCaptureModel` 做效果解释器 |
| 报 lead 依赖缺口 | `handle` stub → 截图必须等 backend 实现；lead 裁决「方案 1：同步 main 上的实现，不做本地临时实现」 |

## 2. Build

| 步骤 | 文件 | 结果 |
|---|---|---|
| 1 | `ios/ReadDeep/Voice/AppleSpeechTranscriber.swift`（新增 264 行） | zh-CN；`requestAuthorization` + `AVAudioApplication.requestRecordPermission()`；`availability()` 三态；`.record/.measurement` + `installTap` + `SFSpeechAudioBufferRecognitionRequest`；`stop`/`cancel` 语义分离；1101→`.onDeviceModelMissing`，1110/1117/203/216→`.recognitionFailed` |
| 2 | `ios/ReadDeep/Voice/VoiceCaptureModel.swift`（新增 202 行） | 状态机 effect 解释器 + 0.5s ticker + 转录流消费；失败先 `.stop` 保文本；**无 `sendTurn` 引用** |
| 3 | `ios/ReadDeep/Features/Session/VoiceCaptureViews.swift`（新增 251 行） | 录音条（计时/进度/部分转写/停止/取消）、确认 sheet（可编辑 + 发送/取消）、权限提示行 |
| 4 | `ios/ReadDeep/Demo/DemoSpeechTranscriber.swift`（新增 92 行） | 逐字吐假转写；`completes: false` 停在 listening，`true` 吐 final 进 reviewing；**不请求权限** |
| 5 | `ios/ReadDeep/Features/Session/SessionView.swift`（改） | 输入框左侧 `session.mic`；录音条/权限行/确认 sheet/在线确认 alert；`send()` 仍是唯一 `sendTurn` 调用点 |
| 6 | `ios/ReadDeep/App/AppContainer.swift`（改） | `let speech`（真机 → `AppleSpeechTranscriber`，`-screen voice|voiceReview` → Demo）；两个新截图路由 |

## 3. Verify（真实执行）

```text
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **                  # 0 Swift warning（仅 appintents 元数据提示）
$ bash scripts/verify.sh ui
screenshot: build/screens/launch.png
```

- `-screen voice` / `-screen voiceReview` 冒烟启动（stub 阶段）：不崩、落到会话页。
- `-screen session` 目检：麦克风按钮在输入框左侧、与发送键同高，输入框宽度正常。
- lead 同步 `Voice.swift` 最终实现后 rebuild：
  - `-screen voice` + `sleep 5` → `build/screens/voice-listening.png`：录音条 0:04 / 1:00、
    部分转写、`取消` + 停止。`read_image` 目检通过。
  - `-screen voiceReview` + `sleep 8` → `build/screens/voice-review.png`：可编辑全文（31 字）、
    键盘已起、`发送`/`取消`。`read_image` 目检通过。
  - 试错：先用 `sleep 5` 截 review，截到的是转场前的录音条（demo 吐完 31 字 ≈ 5.2 s），
    改 `sleep 8` 后稳定；同一命令重跑两次均一致。
- 截完还原 `Voice.swift` → `git diff --stat HEAD -- Packages` 空；再跑一次
  `bash scripts/verify.sh build` → `** BUILD SUCCEEDED **`（交付状态可编译）。

## 4. 约束自检

| 项 | 证据 |
|---|---|
| `Packages/**` 0 diff | `git diff --stat -- Packages` 空 |
| `ios/project.yml` 0 diff | `git diff --stat -- ios/project.yml` 空 |
| 无 `import ReadDeepCore` | `grep` 全部新增/改动文件 → none |
| 无 `fatalError` / `try!` / `as!` | `grep` → none |
| 无音频落盘 | `AppleSpeechTranscriber.swift` 内无 `FileManager`/`AVAudioFile`/`write`/`URL(fileURLWithPath:)` |
| 转写不进日志 | 整个 Voice 目录无 `print(`/`os.Logger`；错误文案里只有固定句子，不带文本 |
| 启动不请求权限 | `AppleSpeechTranscriber.init` 只建 `AVAudioEngine` 与 `Locale`；`AVAudioSession`/授权只出现在 `start`/`requestPermission` |

## 5. 完成

- [x] `build/screens/voice-listening.png`（0:04 计时 + 部分转写 + 停止/取消）
- [x] `build/screens/voice-review.png`（确认 sheet：可编辑全文 + 发送/取消）
- [x] `Voice.swift` 已还原为分支原本的 stub；`Packages/**` diff = 0
- [x] 最终 `bash scripts/verify.sh build` 通过
- 截图后未再改动 App 代码；两张图与交付状态唯一差别就是 `Voice.swift` 的实现（见 report §5.1）

# backend plan v0.4 — 语音输入状态机（`VoiceCaptureMachine.handle`）

日期：2026-12-10 · 分支：`backend` · 工作区：`.agents/worktrees/backend`
契约：[SPEC-v0.4.md](../../../../SPEC-v0.4.md) §3（逐字表，唯一真相）· §1（冻结类型）
基线：`b70a5fa feat(core): freeze the voice capture contract and add usage strings`，`swift test` = **316 + 174 = 490 全绿**

## 目标（可验收）

只实现 `Packages/ReadDeepCore/Sources/ReadDeepCore/Voice/Voice.swift` 里
`VoiceCaptureMachine.handle` 的**函数体**（`[.none] // STUB` 那一行），让 §3 表格每一行逐字成立：

1. 允许的 phase 才生效；非法组合 `[.none]` 且状态**逐字段不变**。
2. 字段更新只按表格：`text` / `elapsed` / `usedOnDevice` / `phase`。
3. effect 数组**内容与顺序**与表格一致（如 `allowOnline` = `[.beginListening(false), .announce(...)]`）。
4. `text` 存 trim 首尾后的值；空文本视为无文本；截断按 `Character`。
5. `maxCharacters` 截断优先于 final 判定；final 非空 → `reviewing`，final 空 → `failed(.recognitionFailed)`。
6. 任何路径都不产生「自动发送」effect（枚举里没有该 effect，也不调 `sendTurn`）。
7. 新增自有测试（`Tests/ReadDeepCoreBackendTests/`），覆盖表格每行 + 指定边界；旧 490 条一条不改。

不改类型 / 签名 / 枚举 / 其他文件；无 `fatalError` / `try!`；不 commit / push。

## 现状

`handle` 是纯 stub：`[.none]`，任何 action 都不改状态。冻结的类型已经把状态、action、effect
全部定义好，所以本轮是**纯 reducer 填空**，无并发、无 IO、无依赖——可完全用表驱动测试钉住。

## 逐行映射（实现决策，先定后写）

| §3 行 | phase 前置 | 状态写入 | effects |
|---|---|---|---|
| `.start` | `.idle` / `.failed` | `state = .init(phase: .requestingPermission)`（text/elapsed/usedOnDevice 全重置） | `[.requestPermission]` |
| `.retry` | `.failed` | 同 `.start` | `[.requestPermission]` |
| `.permission(false)` | `.requestingPermission` | `phase = .failed(.permissionDenied)` | `[.fail(.permissionDenied)]` |
| `.permission(true)` | `.requestingPermission` | 不变 | `[.none]` |
| `.availability(.available(onDevice: true))` | `.requestingPermission` | `phase = .listening`，`usedOnDevice = true` | `[.beginListening(preferOnDevice: true)]` |
| `.availability(.available(onDevice: false))` + `preferOnDevice` | `.requestingPermission` | `phase = .awaitingOnlineConsent` | `[.requestOnlineConsent]` |
| 同上 + `!preferOnDevice` | `.requestingPermission` | `phase = .listening`，`usedOnDevice = false` | `[.beginListening(preferOnDevice: false)]` |
| `.availability(.permissionDenied)` | `.requestingPermission` | `phase = .failed(.permissionDenied)` | `[.fail(.permissionDenied)]` |
| `.availability(.unsupported(msg))` | `.requestingPermission` | `phase = .failed(.unsupportedDevice(msg))` | `[.fail(.unsupportedDevice(msg))]` |
| `.allowOnline` | `.awaitingOnlineConsent` | `phase = .listening`，`usedOnDevice = false` | `[.beginListening(preferOnDevice: false), .announce("已改用在线识别")]` |
| `.transcript(!final)` | `.listening` | `text = trim(t.text)` | `[.none]` |
| `.transcript(final)` 非空 | `.listening` | `text = trim`，`phase = .reviewing` | `[.stopListening, .presentForReview(text)]` |
| `.transcript(final)` 空 | `.listening` | `text = ""`，`phase = .failed(.recognitionFailed("没有识别到内容"))` | `[.stopListening, .fail(...)]` |
| `.transcript` 超长 | `.listening` | `text = prefix(maxCharacters)`，`phase = .reviewing` | `[.stopListening, .presentForReview(截断后)]` |
| `.tick(delta)` 未到上限 | `.listening` | `elapsed += delta` | `[.none]` |
| `.tick` 到上限有文本 | `.listening` | `elapsed += delta`，`phase = .reviewing` | `[.stopListening, .presentForReview(text)]` |
| `.tick` 到上限无文本 | `.listening` | `elapsed += delta`，`phase = .failed(.tooLong(seconds: maxDuration))` | `[.stopListening, .fail(...)]` |
| `.stop` 有文本 | `.listening` | `phase = .reviewing` | `[.stopListening, .presentForReview(text)]` |
| `.stop` 无文本 | `.listening` | `state = .idle`（elapsed = 0） | `[.stopListening]` |
| `.cancel` | 任意非 `.idle` | `state = .idle`（全重置） | 原 phase 为 `.listening`/`.awaitingOnlineConsent` → `[.stopListening]`，否则 `[.none]` |
| 其他 | — | 不变 | `[.none]` |

判定顺序（`.transcript`，必须与「截断优先于 final」一致）：

```
guard phase == .listening else [.none]
text' = trim(t.text)
if text'.count > limit            -> 截断 + reviewing + [stop, present]       # 不论 isFinal
else if !t.isFinal                -> text = text' + [.none]
else if text'.isEmpty             -> failed + [stop, fail]
else                              -> text = text' + reviewing + [stop, present]
```

`limit = max(0, policy.maxCharacters)`：负数配置下 `String.prefix` 会 trap，故夹到 0；
默认 5000 走不到这条分支，行为与表格一致。

## 歧义与取舍（逐条记录，供 review 拍板）

| 点 | 选择 | 理由 |
|---|---|---|
| `text` 在 final 空文本时 | 写成 `""`（trim 后） | 「text 存 trim 首尾后的值」是**统一**规则：每次 `.transcript` 都写入 trim 后的值，空即空；表格该行只改 phase，不另设例外，避免同一 action 两种 text 语义 |
| `text` 在 final 非空时 | 写成 trim 后文本再 `presentForReview` | 表格 `presentForReview(text)` 指 trim 后的文本；reviewing 要展示「可编辑全文」 |
| `usedOnDevice` 是否被 `.transcript` 覆盖 | 不动 | 表格 transcript 行只列 `text`；`usedOnDevice` 记录本次录音是否走端上，由 availability/allowOnline 决定，转写结果不反向改它 |
| `.tick` 是否把 `elapsed` 夹到 `maxDuration` | 不夹，按 `elapsed += delta` | 表格字面只写累加；到上限后 phase 已离开 `.listening`，显示不再读 elapsed，夹值属未规定的额外行为 |
| `.availability(.available(onDevice: false))` + `preferOnDevice` 的 `usedOnDevice` | 不动（保持 false） | 表格该行只列 phase；状态在 `.start` 已全重置，值必为 false |
| `.stop` 无文本 | `state = .idle` 全重置（含 `usedOnDevice`） | 表格写「`.idle`」= 默认状态，且明确 elapsed = 0 |
| `.cancel` 从 `.requestingPermission` | `[.none]` | 表格只把 `.listening` / `.awaitingOnlineConsent` 列为需 `stopListening`；尚未开始录音 |
| `.cancel` 从 `.idle` | `[.none]`，状态不变 | 表格写「任意非 `.idle`」；`.idle` 落入「其他组合」 |

## 测试计划（TDD：先红后绿）

新文件 `Tests/ReadDeepCoreBackendTests/VoiceCaptureMachineTests.swift`（Swift Testing，沿用 `@Suite`/`@Test`/`#expect`）：

- **表格逐行**：每行至少一条，断言 **phase + text + elapsed + usedOnDevice 全字段**与 effects 数组（含顺序）。
- **非法组合**：以真实 action 序列种出 6 种 phase（idle / requestingPermission / awaitingOnlineConsent /
  listening / reviewing / failed），对不相容 action 断言 `[.none]` 且 `state == before`（逐字段）。
- **60 秒**：59.9 → listening `[.none]`；60.0 有文本 → reviewing；61.0 无文本 → `failed(.tooLong(seconds: 60))`；
  61.0 有文本 → reviewing；58 累加仍 listening。
- **100 字符**：`VoicePolicy(maxCharacters: 100)`；101 个 `Character`（含 family emoji / 组合字符）→ 截断到 100，
  `prefix` 不劈开字素；恰好 100 不进截断；partial 超长同样进 reviewing（截断优先于 final）。
- **final 空文本**：`""` 与纯空白 `" \n "` 各一条 → `failed(.recognitionFailed("没有识别到内容"))`。
- **cancel 各 phase**：listening / awaitingOnlineConsent → `[.stopListening]`；reviewing / failed /
  requestingPermission / idle → `[.none]`；状态全重置。
- **retry 重置**：failed（走 availability 前失败、已累加 elapsed）→ retry 后 `requestingPermission` 且
  text/elapsed/usedOnDevice 归零。
- **partial 不进 reviewing**：多次 partial 后仍 `.listening`，effects 恒 `[.none]`。
- **allowOnline 顺序**：`[.beginListening(preferOnDevice: false), .announce("已改用在线识别")]` 逐位相等。
- **全流程**：start → permission(true) → availability(true) → partial → final → reviewing；断言最后 effects
  只有 `[.stopListening, .presentForReview(text)]`，且 reviewing 之后再无 effect 会发送（不自动发送）。

预计新增 45–55 条；总数 490 → ~540。

## 验证命令

```bash
swift test --package-path Packages/ReadDeepCore --disable-sandbox   # 期望 316+新 / 174+新，0 failure
bash scripts/verify.sh build                                        # 期望 BUILD SUCCEEDED
grep -rn "fatalError\|try!" ...Voice.swift ...BackendTests/VoiceCaptureMachineTests.swift  # 无匹配
```

## 风险

- 表格未定义的字段写法（上表「歧义与取舍」）若 test agent 有不同解读，冲突点集中在那 6 行；
  全部按「只改表格列出的字段」这一条原则裁决。
- 整数/浮点：`elapsed` 是 `TimeInterval`，59.9/60.0 用精确二进制可表示值（59.9 不精确但比较是 `>=`，
  用 59.5 亦可；测试用 59.9 与 60.0 时以 `elapsed >= maxDuration` 语义为准）。

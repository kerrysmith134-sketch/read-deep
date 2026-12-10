# test plan v0.2 — 网络层测试套件

> 分支 `tests` / worktree `.agents/worktrees/tests`，基线 `637e7e7`（main，含 v0.2 stub）。
> 唯一依据：`SPEC-v0.2.md` §2/§4/§5。**不读 backend 实现来校准断言**（backend 在并行 worktree）。
> 模式：Plan → Build → Verify（mimo-code-workflow）。

## 1. 输入

| 输入 | 用途 |
|---|---|
| `SPEC-v0.2.md` §2.1/§2.2/§2.3 | client / transport / keychain 的**唯一**行为契约 |
| `Transport.swift` | `TransportEvent`、`LLMTransport`、`KeychainError` 形态（冻结） |
| `Contracts.swift` §LLM | `ChatRequest`、`ChatMessage`、`LLMStreamEvent`、`LLMError`、`TokenUsage`、`SSEParser` |
| `Engine.swift` §LLMHTTPErrorMapper | 状态码映射表（401/402/429/5xx，其他 nil） |
| 既有 `Tests/ReadDeepCoreTests/**` | 风格（Swift Testing、英语测试名、`#expect`）与回归基线 365 |

## 2. 方案取舍

### 2.1 假 transport 的形态

- `FakeTransportRecorder` 用 **actor**：记录 `requests`、`terminations`、`bytesYielded`、
  `producerCancelled`。原因：`LLMTransport.stream` 是同步函数，无法 `await` actor，
  所以 transport 本身是 `struct`，内部起 `Task` 生产事件、用 `AsyncThrowingStream`
  的 `onTermination` 把取消传回生产任务。
- 事件脚本 `FakeTransportScript{events, error, hangsAfterEvents}`：
  `events` 精确控制分块边界（这是跨块断行测试的唯一手段）；
  `error` 用 `any Error & Sendable`，因为 `Error` 本身不 Sendable；
  `hangsAfterEvents` 让流"挂住"以观察取消。
- **不联网**：不碰 `URLProtocol`、不解析 DNS、`URLSessionTransportTests` 只构造不迭代
  （`AsyncThrowingStream` 的 builder 惰性，但仍不调用 `stream`，零风险）。

### 2.2 取消测试的机制（先验证再写）

取消链是三层：外层 stream 的 `onTermination` → client 取消内层消费任务 →
内层 `next()` 被唤醒 → 内层 `onTermination` → transport 生产任务 `Task.isCancelled`。

先用一次性探针（`ZZProbeCancellation.swift`，交付前删除）验证该链在本工具链成立：

- 消费端 `break` → 生产者 12ms 后观测到取消 ✅
- `Task.cancel()` → 61ms ✅
- **负对照**：不转发取消的 client（无 `onTermination`）→ 生产者 2s 内**未**观测到取消 ✅
  （证明断言不是空转，符合 v0.1 复盘"测试自身缺陷"教训）

因此正式用例用"轮询 + 1s 上限"，既有界又不 flaky。

### 2.3 有界 drain

`drain(stream)` 用 `withTaskGroup` 与 `sleep(2s)` 竞速：被测实现若永不结束，
用例在 2s 内失败而不是挂死整套（G1 需要 lead 能一次跑完）。
`withTaskGroup` 退出前会等待子任务，而 `next()` 对取消敏感（2.2 已验证），故不会二次挂死。

### 2.4 Keychain 的环境不可用

`KeychainError.status ∈ {-34018, -25300, -25291, -25292, -25293, -25308, -25299}` 时
`return` 跳过并打一条 pass 注释（SPEC §4 明确"不算失败"）；
`CoreError.notImplemented` **不**跳过——那是 stub 未实现，必须计入失败。

## 3. 影响面（只新增，不改既有）

新增：`Packages/ReadDeepCore/Tests/ReadDeepCoreTests/`
- `OpenAICompatibleClientTests.swift`
- `KeychainAPIKeyStoreTests.swift`
- `URLSessionTransportTests.swift`
- `NetworkingTestSupport.swift`（假 transport / 夹具 / 有界 drain）

不动：`Sources/**`、`Contracts.swift`、`Transport.swift`、`Package.swift`、
既有 13 个测试文件、`Tests/ReadDeepCoreBackendTests/**`（backend 自有）。

## 4. 成功判据

1. `swift test --package-path Packages/ReadDeepCore --disable-sandbox` 能完整跑完（不挂死）。
2. 既有 365 条仍全绿。
3. 新套件在 stub 下的失败**全部**可归因于 stub（`notImplemented`）、且逐条列进报告；
   不得出现"断言写错导致的失败"或"空转通过"（每个成功类用例同时断言无 error）。
4. 报告中给出合并后复跑命令与给 backend 的缺陷清单。

## 5. 停止条件 / 回退

- 若某条断言无法从 SPEC 唯一推导（例如 `.network(description)` 的具体文案），
  只断言可判定的部分（case + 非空），并在报告注明"有意放宽"。
- 若发现 v0.1 遗留缺陷：只报告，不改既有断言。
- 不做：真实网络、真实 Key、XCTest、改 Sources、commit/push。

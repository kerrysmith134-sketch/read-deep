# SPEC v0.2 — 第二轮：把 Core 接进 App + BYOK 网络层

> 状态：冻结（2026-12-10）。Owner：lead。基础行为仍以 [SPEC v0.1](SPEC-v0.1.md) §3 为准；
> 本文只覆盖增量。冲突时本文优先。

---

## 0. 目标

v0.1 交付了「Core 测试全绿 + App 可跑 Demo」，但两者没接线。本轮打通两件事：

1. **BYOK 网络层**：`OpenAICompatibleClient` + `URLSessionTransport` + `KeychainAPIKeyStore`，
   可在无网络环境下用假 transport 完整测试。
2. **App 真接线**：会话走真实 `CoachService`（真 Prompt / 真护栏 / 真 JSON 解析 / 真兜底 /
   真 `CoachMoveLibrary`），书目搜索走 `SearchRanker`，Key 走 Keychain；Demo 仓库可保留，
   但陪读链路不得再走 `DemoCoachService`。

不做：CloudKit、语音、周复盘、App Store。

---

## 1. 所有权

沿用 v0.1 §1，分支/worktree 不变：

| Agent | 分支 | worktree | 本轮范围 |
|---|---|---|---|
| backend | `backend` | `.agents/worktrees/backend` | 新增 `AI/URLSessionTransport.swift`、`AI/OpenAICompatibleClient.swift`、`AI/KeychainAPIKeyStore.swift`；可在 `Tests/ReadDeepCoreBackendTests/` 加自有测试 |
| frontend | `frontend` | `.agents/worktrees/frontend` | `ios/ReadDeep/**`：接真 CoachService、SearchRanker、Keychain |
| test | `tests` | `.agents/worktrees/tests` | `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/**` 增网络层套件 |
| lead | `main` | 主工作区 | `Transport.swift`、`SPEC-v0.2.md`、合并推送 |

冻结（本轮不许改）：`Contracts.swift`（连 `SSEParser` 也不许再动）、`Transport.swift`、
`Package.swift`、`ios/project.yml`。

`AI/{URLSessionTransport,OpenAICompatibleClient,KeychainAPIKeyStore}.swift` 是**签名已冻结的 stub**，
backend 只替换函数体 / 私有实现，不改 public 签名；其余 agent 只读。

---

## 2. 新增契约（`Transport.swift` 已冻结）

```swift
public enum TransportEvent: Sendable, Equatable { case response(statusCode: Int); case bytes(Data) }
public protocol LLMTransport: Sendable {
    func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error>
}
public struct KeychainError: Error, Equatable, Sendable { public let status: Int32 }
```

### 2.1 `OpenAICompatibleClient`（backend 新建，签名冻结）

```swift
public struct OpenAICompatibleClient: LLMClient {
    public init(baseURL: URL, apiKey: String, transport: any LLMTransport = URLSessionTransport())
    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error>
}
```

行为：

1. **URL**：`baseURL` 末尾斜杠归一化后拼 `chat/completions`。
   - `https://api.deepseek.com` → `https://api.deepseek.com/chat/completions`
   - `https://api.deepseek.com/v1/` → `https://api.deepseek.com/v1/chat/completions`
2. **请求**：`POST`；头 `Content-Type: application/json`、`Accept: text/event-stream`、
   `Authorization: Bearer <apiKey>`；body 键：`model`、`messages`（`[{role, content}]`）、
   `stream: true`、`temperature`、`max_tokens`；`jsonMode == true` 时加
   `response_format: {"type":"json_object"}`。
3. **状态码**：`.response(status)` 非 200 → 抛 `LLMHTTPErrorMapper.map(status) ?? .server(status)`，
   结束流。
4. **SSE**：`.bytes` 追加进缓冲，按 `\n` 切行（保留不完整尾行）；对完整行用
   `SSEParser.event(from:)`；`.done` → 正常结束；`.json` 载荷解码：
   - `choices[0].delta.content` 为 String → `yield .delta(content)`；
   - 顶层 `usage.prompt_tokens`/`completion_tokens` → `yield .usage(.reported(input:output:))`；
   - 其他/坏 JSON → 跳过该行，不失败。
5. **结束**：流自然结束但没收到 `[DONE]` → 正常结束（不报错）。
6. **错误映射**：transport 抛 `URLError.cancelled` → `.cancelled`；`.timedOut` → `.timeout`；
   其他 `URLError` → `.network(description)`；其他 Error → `.network(String(describing:))`。
7. **取消**：消费端取消时 `onTermination` 取消底层任务；不得泄漏 continuation。

### 2.2 `URLSessionTransport`（backend 新建，签名冻结）

```swift
public struct URLSessionTransport: LLMTransport {
    public init(session: URLSession = .shared)
    public func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error>
}
```

- 用 `session.bytes(for:)`；先 yield `.response(statusCode:)`，再按块（≤4KB）yield `.bytes`。
- 底层错误原样抛出（由 client 映射）。

### 2.3 `KeychainAPIKeyStore`（backend 新建，签名冻结）

```swift
public struct KeychainAPIKeyStore: APIKeyStoring {
    public init(service: String = "com.readdeep.llm")
    public func save(_ key: String, for providerID: String) throws
    public func key(for providerID: String) throws -> String?
    public func removeKey(for providerID: String) throws
}
```

- `kSecClassGenericPassword`，`kSecAttrService = service`，`kSecAttrAccount = providerID`，
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`，默认不同步 iCloud。
- `save`：`errSecDuplicateItem` → `SecItemUpdate`；其他非 `errSecSuccess` → `throw KeychainError(status:)`。
- `key`：`errSecItemNotFound` → `nil`。
- `removeKey`：`errSecItemNotFound` 视为成功。
- 任何日志/错误信息不得包含 Key 内容。

---

## 3. 前端接线（frontend）

必须做到：

1. **陪读走真管线**：`AppContainer` 里用
   `OpenAICompatibleClient(baseURL:apiKey:transport: DemoTransport())` +
   `CoachService` + `CoachMoveLibrary.builtIn()`。
   - 发送一轮时：`ContextBuilder` 组装 L0（目标/最近 6 轮/≤3 卡/≤3 偏好）→
     `library.candidates(for:stage:)` → `coach.respond(context:candidates:)` →
     把 `CoachOutput`（acknowledgment + question）逐字流式展示 → 落 Turn →
     `StageMachine.resolve` 推进阶段。
   - `DemoTransport` 放 App target：实现 `LLMTransport`，按当前阶段返回一段合法
     `CoachOutput` JSON 的 SSE 字节（可 30–60ms 分块），含 `data: ...\n\n` 与 `data: [DONE]`。
   - **删除/停用** `DemoCoachService` 在会话中的使用（可留作预览，但会话主链路必须是
     `CoachService`）。
2. **搜索走真排序**：`SearchRanker.rank` 作用于 `DemoCatalog` 的 `BookSnapshot`（保留拼音字段），
   空查询仍按热度。
3. **Key 走 Keychain**：设置页保存 Key 用 `KeychainAPIKeyStore`（service `com.readdeep.llm.dev`），
   失败（如模拟器受限）回退内存并明确提示；展示时只显示后 4 位。
4. 其余界面保持 v0.1 行为与视觉；截图模式 `-screen` 继续可用。
5. 若时间允许再把 Shelf/Session/Card 仓库切到 Core `InMemory*`/`ReadDeepStore`；**做不完不阻塞**，
   但 report 必须写清楚哪些还是 Demo。

验证：`bash scripts/verify.sh build`、`bash scripts/verify.sh ui`、
`build/screens/{session,session-stream-done,settings}.png` 人工目检（会话仍能完成一轮，Key 状态正确）。

---

## 4. 测试（test）

在 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/` 新增（用假 transport，不联网）：

- `OpenAICompatibleClientTests`：
  - URL 拼接（无斜杠/有斜杠/带 `/v1`）；
  - 请求方法/头/body 键（`stream:true`、`json_mode` 开关、temperature/max_tokens）；
  - SSE：单块、跨块断行、多事件、`[DONE]`、`usage`、坏行跳过、无 `[DONE]` 自然结束；
  - 状态码 401/402/429/500/418 → 对应 `LLMError`；
  - transport 抛 `URLError(.timedOut/.cancelled/.notConnectedToInternet)` → `.timeout/.cancelled/.network`；
  - 取消：消费端 break 后底层 transport 被取消（用 actor 记录）。
- `KeychainAPIKeyStoreTests`：save/read/overwrite/remove 往返；环境不可用（`KeychainError.status` 为
  `-34018`/`-25300` 等）时**跳过**并在报告中说明，不算失败。
- `URLSessionTransportTests`：**不要联网**；只测它能被构造、类型符合协议（其余留集成）。
- 回归：既有 224 + 141 条必须继续全绿。

---

## 5. 验收门

- **G1** `swift test` 全绿（旧 365 + 新增，0 failure）。
- **G2** `xcodebuild build` 成功。
- **G3** App 启动 + 会话完成一轮的截图非空白；Key 保存后设置页显示"已保存（Keychain）"或回退提示。
- **G4** 会话主链路不再调用 `DemoCoachService`（grep 证据）；`CoachService`/`CoachMoveLibrary`/
  `SearchRanker`/`OpenAICompatibleClient` 在 App 代码中有实际调用点。
- **G5** `Contracts.swift`、`Transport.swift`、`Package.swift`、`project.yml` 未改。
- **G6** 无密钥硬编码、无网络请求在启动路径、无 fatalError。

---

## 6. Git

同 v0.1：在自己的 worktree 改，**不要 commit/push**（沙箱限制），改动留在工作区；
report 末尾给 `## 变更文件清单` + 建议 commit message。lead 统一提交、合并、推送。

# backend report v0.2 — BYOK 网络层

日期：2026-12-10 · 分支 `backend` · 工作区 `.agents/worktrees/backend`
契约：[SPEC-v0.2.md](../../../../SPEC-v0.2.md) §2；基础行为沿用 SPEC-v0.1 §3.9/§3.10

## 交付

| 文件 | 内容 |
|---|---|
| `Sources/ReadDeepCore/AI/URLSessionTransport.swift` | `session.bytes(for:)`；先 `.response(statusCode:)` 再 ≤4KB `.bytes`；错误原样抛；`onTermination` 取消底层 `Task` |
| `Sources/ReadDeepCore/AI/OpenAICompatibleClient.swift` | URL 归一化、POST/头/body、非 200 错误映射、SSE 逐行缓冲解码、`delta`/`usage`、坏行跳过、无 `[DONE]` 自然结束、`URLError` 映射、取消传播 |
| `Sources/ReadDeepCore/AI/KeychainAPIKeyStore.swift` | add / copy / update / delete；`service`+`account`；`AfterFirstUnlockThisDeviceOnly`；非 iCloud 同步；`duplicate`→update、`notFound`→nil/成功；Key 不进日志与错误文本 |
| `Tests/ReadDeepCoreBackendTests/FakeTransport.swift` | 脚本化假 transport、挂起 transport、采集/轮询辅助 |
| `Tests/ReadDeepCoreBackendTests/OpenAICompatibleClientTests.swift` | 14 组用例（URL 5 形态 / 请求头与 body / jsonMode 开关 / SSE / usage / 坏行 / 自然结束 / 状态码 6 种 / URLError 映射 / 取消） |
| `Tests/ReadDeepCoreBackendTests/URLSessionTransportTests.swift` | 构造 + 协议 + Sendable（不联网） |
| `Tests/ReadDeepCoreBackendTests/KeychainAPIKeyStoreTests.swift` | 读路径常跑；写往返探测门控 |

## 关键技术决策

1. **URL 归一化**：`absoluteString` 循环去尾斜杠后拼 `/chat/completions`（`endpoint(for:)` 为 internal static，便于直接断言）；不用 `appendingPathComponent`，避免 Foundation 对含 `/` 组件的编码差异。三种形态 + `///` 均有测试。
2. **请求**：私有 `Encodable` + `CodingKeys`（`max_tokens`/`response_format`）；`jsonMode == false` 时 `response_format` 为 nil，synthesized `encode(to:)` 自动省略该键。
3. **流驱动**：`AsyncThrowingStream { continuation in Task { await consume(...) } }`，`onTermination` 里 `task.cancel()`。所有结束路径（`[DONE]` / 自然结束 / 抛错 / 取消）都 `finish`，不泄漏 continuation。取消灵敏度已实测：把 `task.cancel()` 临时去掉，取消用例 2s 超时失败；恢复后通过。
4. **SSE 缓冲**：`Data` 追加后按首个 `0x0A` 切整行，尾行留在缓冲；**按完整行做 UTF-8 解码**，所以多字节中文/emoji 被 chunk 切断也不会坏（用 5 字节切片测过）。`\r\n` 由 `SSEParser` 的 trim 处理。
5. **解码容错**：`try? JSONDecoder().decode(Chunk.self)` 失败即返回空数组（跳过该行）；`delta.content` 为 `String`（含空串，按 SPEC 字面）→ `.delta`；`usage.prompt_tokens`+`completion_tokens` 均存在 → `.usage(.reported)`；同一 chunk 同时含两者时先 delta 后 usage。
6. **状态码**：`.response` 非 200 → `LLMHTTPErrorMapper.map(status) ?? .server(status)`，抛错结束流（之后字节不再解码）。
7. **错误映射**：`LLMError` 原样透传；`CancellationError` → `.cancelled`；`URLError.cancelled/.timedOut/其他` → `.cancelled/.timeout/.network(String(describing:))`；其他 `Error` → `.network(String(describing:))`。
8. **Keychain**：`identity(service:account:)` 统一 4 个查询的匹配键（含 `kSecAttrSynchronizable: false`）；写用 add-first，`errSecDuplicateItem` 时用同一 identity 做 `SecItemUpdate` 只改 `kSecValueData`；`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` 在 add 时设置。**不**加 `kSecUseDataProtectionKeychain`：iOS 本身即 data protection keychain，macOS 上加它需要 entitlement（本机 -34018）。错误只携带 `OSStatus`，Key 不出现在任何字符串里。

## 测试证据

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 224 tests in 19 suites passed after 0.033 seconds.
➜ Suite "Backend/KeychainAPIKeyStore" skipped.        # 写往返（环境不可用）
✔ Test "reading a missing key returns nil" passed after 0.024 seconds.
✔ Test "removing a missing key is not an error" passed after 0.024 seconds.
✔ Suite "Backend/KeychainAPIKeyStore (read paths)" passed after 0.028 seconds.
✔ Test "breaking out of the consumer stream cancels the transport" passed after 0.004 seconds.
✔ Test run with 161 tests in 20 suites passed after 0.029 seconds.
```

- 旧基线 224 + 141 = 365 全绿未回归；新增 20 个测试函数（其中 18 执行、2 写往返 skip）。
- 取消灵敏度：去掉 `task.cancel()` 后
  `✘ Test "breaking out of the consumer stream cancels the transport" failed ... Expectation failed: stopped`，恢复后绿。

```bash
$ bash scripts/verify.sh build
** BUILD SUCCEEDED **

$ grep -rn "STUB\|notImplemented" Packages/ReadDeepCore/Sources
Packages/ReadDeepCore/Sources/ReadDeepCore/Contracts.swift:17:    case notImplemented(String)

$ grep -rn "try!\|fatalError\|print(" Packages/ReadDeepCore/Sources/ReadDeepCore/AI/
# (无匹配)
```

冻结文件未改：`git status --short` 只有上述 3 个 AI 源文件 + 4 个测试 + 3 个 docs；
`Contracts.swift` / `Transport.swift` / `Package.swift` / `ios/**` 无改动（G5）。

## Keychain 可用性结论

本机 `swift test` 进程实测（`swift /tmp` 独立脚本与测试进程一致）：

| 操作 | 状态 |
|---|---|
| add（legacy keychain + `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`） | `100001` UNIX[Operation not permitted]（沙箱拒绝 keychain 写） |
| add（+ `kSecUseDataProtectionKeychain`） | `-34018` A required entitlement is not present |
| copy missing | `-25300` → 返回 `nil`（已执行断言） |
| delete missing | `-25300` → 视为成功（已执行断言） |

结论：**本机（agent 沙箱下的 macOS 命令行测试）只能验证读/删路径，写往返不可用**，
按 SPEC §4 由探测自动 skip；iOS App/模拟器环境具备 data protection keychain，写往返应在那里生效。
frontend 按 SPEC §3.3 仍需处理 `KeychainError`：模拟器受限时回退内存并明确提示。
未验证写往返是实现环境限制，不是跳过验收；实现严格按 §2.3 的字面语义。

## 已知缺口 / 给 lead 的提示

- `URLSessionTransport` 只做了构造/协议测试（SPEC §4 明确不联网）；真实分块行为留集成。
- 空 `content` 会 yield `.delta("")`（SPEC 字面「为 String → yield」）；若前端希望丢弃空串，请在消费端过滤。
- 流使用默认 `.unbounded` 缓冲：消费端长时间不迭代时内存随回复增长，符合常规 SDK 行为，未做背压。

## 变更文件清单

修改：
- `Packages/ReadDeepCore/Sources/ReadDeepCore/AI/URLSessionTransport.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/AI/OpenAICompatibleClient.swift`
- `Packages/ReadDeepCore/Sources/ReadDeepCore/AI/KeychainAPIKeyStore.swift`

新增：
- `Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/FakeTransport.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/OpenAICompatibleClientTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/URLSessionTransportTests.swift`
- `Packages/ReadDeepCore/Tests/ReadDeepCoreBackendTests/KeychainAPIKeyStoreTests.swift`
- `docs/agent/tasks/backend/plan-v0.2.md`、`progress-v0.2.md`、`report-v0.2.md`

## 建议 commit message

1. `feat(core): implement BYOK transport, SSE client and keychain store`
2. `test(core): cover the BYOK client with a scripted transport`
3. `docs(agent): record the round-2 backend plan, progress and report`

# backend plan v0.2 — BYOK 网络层

日期：2026-12-10 · 分支：`backend` · 工作区：`.agents/worktrees/backend`
契约：[SPEC-v0.2.md](../../../../SPEC-v0.2.md) §2 · 基础行为沿用 SPEC-v0.1 §3.9/§3.10

## 目标（可验收）

替换三个已冻结签名的 stub 的函数体，让 Core 能在**无网络**下完整测试 BYOK 链路：

1. `URLSessionTransport`（§2.2）：`session.bytes(for:)` → 先 `.response(statusCode:)`，再按 ≤4KB `.bytes`；
   错误原样抛；消费端取消 → 取消底层 `Task` 并结束流（`onTermination`）。
2. `OpenAICompatibleClient`（§2.1）：URL 归一化、请求构造、非 200 错误映射、SSE 增量缓冲切行、
   `delta.content` / `usage` 解码、坏行跳过、无 `[DONE]` 自然结束、`URLError` 映射、取消传播。
3. `KeychainAPIKeyStore`（§2.3）：add/copy/update/delete，`service`+`account`，
   `AfterFirstUnlockThisDeviceOnly`，不 iCloud 同步，`duplicate`→update，`notFound` 读 nil / 删成功；
   任何路径不把 Key 写进日志或错误文本。

不改 public 签名；不改 `Contracts.swift` / `Transport.swift` / `Package.swift` / `ios/**`。

## 现状与根因

三个文件所有方法都 `throw CoreError.notImplemented(...)`，因此：

- App 无法接真 `CoachService`（G4 断链）；
- 网络层零测试覆盖（无 fake transport 可注入点以外的实现）。

`Contracts.swift` 已冻结，`ChatRequest`/`LLMStreamEvent`/`LLMError`/`SSEParser`/`LLMHTTPErrorMapper`
全部现成，无需新增契约。

## 选项与取舍

| 决策点 | 选项 | 取舍 | 选择 |
|---|---|---|---|
| URL 拼接 | A `URL.appendingPathComponent` / B 字符串拼接 `absoluteString` 去尾斜杠 | A 依赖 Foundation 对含 `/` 组件的处理，跨平台有差异；B 完全确定、可测 | **B** |
| 流驱动 | A `AsyncThrowingStream(unfolding:)` 手写状态机 / B `Task` + `for try await` + `onTermination` 取消 | A 无自然取消点，资源释放难；B 取消语义清晰、错误集中映射 | **B** |
| body 编码 | A `[String: Any] + JSONSerialization` / B 私有 `Encodable` struct | A 键名靠字符串、易漂移；B 编译期键名、`snake_case` 用 CodingKeys | **B** |
| SSE 解码 | A `JSONSerialization` 逐行 / B 私有 `Decodable` chunk | B 类型安全、缺失字段自然为 nil | **B**（失败即跳过该行） |
| 取消传播 | `onTermination` 取消 `Task`；依赖 `AsyncStream` 迭代器在任务取消时向 transport 的 `onTermination(.cancelled)` 传播 | 无 leak；用 actor 记录的假 transport 断言 | **采用** |
| Keychain 属性 | 严格写 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`，不加 `kSecUseDataProtectionKeychain` | macOS 命令行测试可能被 keychain 拒绝（-34018/-50/-25308），按 SPEC 跳过并说明 | **采用** |

## 计划步骤（TDD：先红后绿）

1. 写 `Tests/ReadDeepCoreBackendTests/` 下的假 transport + 三组测试（先跑，红）。
2. 实现 `URLSessionTransport`（最小代码）。
3. 实现 `OpenAICompatibleClient`（URL/请求/状态码/SSE/错误/取消）。
4. 实现 `KeychainAPIKeyStore`；本机探测 Keychain 可用性，不可用则测试跳过。
5. 绿：`swift test`（365 旧 + 新增）→ `scripts/verify.sh build` → stub grep。
6. 自审 diff（三个源文件 + 测试），更新 progress/report。

## 成功判据（引用验收门）

- G1：`swift test` 0 failure，含新增用例；旧 224 + 141 不回归。
- G5：`git status` 中 `Contracts.swift`/`Transport.swift`/`Package.swift`/`ios/**` 无改动。
- `grep -rn "STUB\|notImplemented" Packages/ReadDeepCore/Sources` 只剩 `CoreError.notImplemented` 定义本身。
- 无 `try!` / `fatalError` / `print`，无 Key 进入日志。

## 已知风险

- Keychain 在 macOS 测试进程可能返回 -34018（无 entitlement）或交互不允许；SPEC 允许跳过，报告写明依据。
- 取消断言存在时序：用轮询等待（有上限）而不是固定 sleep。

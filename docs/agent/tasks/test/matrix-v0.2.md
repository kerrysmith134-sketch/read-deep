# test matrix v0.2 — 网络层 × 正常 / 边界 / 对抗

> 依据 `SPEC-v0.2.md` §2/§4（不参考 backend 实现）。每条场景 = `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/`
> 中一个 `@Test`（name 为测试名字面量）。全部用 `FakeTransport`，**零网络**。

| # | 组件 | 正常 | 边界 | 对抗 / 负面 |
|---|---|---|---|---|
| 1 | **URL 拼接** `OpenAICompatibleClientTests` | `a bare base URL gets /chat/completions appended`（`api.deepseek.com`）；`a /v1 base URL keeps the version segment`（`/v1/`） | `a single trailing slash does not double the separator`；`a /v1 base URL without a slash…`（`/v1`）；`an explicit port survives the join`（`:8080/v1`） | `repeated trailing slashes are normalized away`（`/base//` → 单斜杠） |
| 2 | **请求方法与头** | `the request is a POST`；`the key is sent as a bearer token`（`Bearer sk-…`）；`the request asks for JSON in and SSE out`（`Content-Type` 前缀 `application/json`、`Accept: text/event-stream`） | `exactly one Authorization header is present`（大小写不敏感去重） | `the API key never appears in the body`（canary 不泄漏） |
| 3 | **请求 body** | `the body carries model, stream flag, temperature and max_tokens`（`stream:true`、0.7、128）；`messages preserve order, role and text`（system→user 原文） | `jsonMode adds a json_object response_format`；`jsonMode false omits response_format entirely`（键必须**不存在**，不是 `null`） | `each stream call hits the transport exactly once`（无缓存/无重复请求） |
| 4 | **SSE 缓冲** | `a single event in a single chunk yields one delta`；`several events in one chunk arrive in order` | `a line split across three chunks yields one delta`（一行切 3 段）；`a chunk may end in the middle of a multi-byte character`（0xE8 后截断，**强制字节级缓冲**） | `the data prefix works without a space`；`an empty response body finishes cleanly`；`metadata, comment and blank lines are ignored`（`:`、`event:`、`id:`、空行） |
| 5 | **SSE 载荷** | `a usage event yields reported token usage`（`reported(11,7)`）；`escaped characters in content are decoded verbatim`（`\n`、引号） | `usage and delta can share one event`（同块同时产出 delta + usage） | `a malformed JSON line is skipped without failing the stream`；`a delta whose content is not a string is skipped`（缺 content / null / 数字）；`DONE ends the stream and drops later data`（同块内 `[DONE]` 之后的数据必须丢弃）；`a stream that ends without DONE still finishes cleanly` |
| 6 | **状态码** | `non-200 statuses map to LLMError`（参数化 5 例：401/402/429/500/418） | 418 → `.server(418)`（mapper 返回 nil 时兜底，非 500 也进 server） | `a rejected status stops the stream before any delta reaches the app`（401 后跟合法 delta 字节 → 0 delta） |
| 7 | **transport 抛错** | `a timed-out transport maps to timeout`；`a cancelled transport maps to cancelled`；`an offline transport maps to network with a description` | `a non-URLError transport failure maps to network`（`String(describing:)` 非空） | `a failure after a delta keeps the delta and maps the error`（半程数据不丢） |
| 8 | **取消（§2.1.7）** | `breaking out of the stream cancels the transport's task` | `cancelling the consuming task cancels the transport's task` | 负对照已在临时探针中验证：不转发 `onTermination` 的 client **无法**通过本组（见 report §5） |
| 9 | **URLSessionTransport** | `it constructs with no arguments and satisfies LLMTransport`；`a custom session can be injected` | `the client's default transport is URLSessionTransport`（默认参数接线） | `it is Sendable and therefore legal inside the client`；**全部用例不调用 `stream(_:)`**，物理上不可能联网 |
| 10 | **KeychainAPIKeyStore** | `the default service is the documented identifier`（`com.readdeep.llm`）；`a saved key reads back unchanged` | `saving again overwrites through the duplicate-item path`（连写 3 次）；`key text is stored verbatim…`（首尾空格/制表/中文不裁剪）；`two provider ids hold independent keys`；`a custom service identifier is kept` | `an unknown provider id reads as nil`（`errSecItemNotFound` → nil）；`removing a key that was never saved does not throw`；`removing a key clears it and is idempotent`；环境不可用 → `SecItemAdd` 探针判定后跳过（SPEC §4，不算失败） |

## 覆盖缺口（有意）

- 真实 HTTP 语义（重定向、gzip、超时计时、连接复用）：属 `URLSessionTransport` 集成，SPEC §4 明确不在本轮。
- `SSEParser` 自身（`data:` 前缀、`[DONE]`、注释）已由 v0.1 `SSEParserTests` 13 条覆盖，本套件只断言 client 的**使用**结果。
- 真 Keychain 落盘：本机 `SecItemAdd` 被拒（100001），写路径本地不可满足；见 report §6。
- 未新增 XCTest / XCUITest / `ios/**` 用例（PTY 被禁）。

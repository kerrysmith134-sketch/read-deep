# test report v0.2 — BYOK 网络层测试套件

> 分支 `tests` / worktree `.agents/worktrees/tests`，基线 `637e7e7`（main：v0.1 全绿 + v0.2 stub）。
> 验收依据：`SPEC-v0.2.md` §2（行为）、§4（测试要求）、§5（验收门）。
> **只改 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/**` 与 `docs/agent/tasks/test/**`**；未 commit / 未 push。

## 1. 摘要

| 项 | 值 |
|---|---|
| 新增套件 | 3 个（`OpenAICompatibleClient` / `KeychainAPIKeyStore` / `URLSessionTransport`）+ 1 个共享夹具文件 |
| 新增 `@Test` | **52 条**（39 + 9 + 4；其中 1 条参数化展开 401/402/429/500/418 五例） |
| 旧用例回归 | **224 + 141 全绿，0 issue**（未改动任何既有断言/文件） |
| stub 下 | 276 tests / 64 issues：**41 条失败全部来自新网络套件**，旧 224 条 0 失败 |
| 参考实现下 | **52/52 通过**（整套 276 + 141 全绿）→ 断言可满足，非空转 |
| 结论 | 套件可用；合并 backend 后预期 276 + 141 = **417 tests / 0 failure** |

## 2. 交付

| 文件 | `@Test` | 覆盖 |
|---|---|---|
| `OpenAICompatibleClientTests.swift` | 39 | URL 拼接 6 形态；方法/头/body 键；jsonMode 开关；SSE 单块/多事件/一行切 3 段/UTF-8 中间截断/`[DONE]` 截断/坏 JSON 跳过/空 body/无 `[DONE]` 自然结束/usage；状态码 401·402·429·500·418；`URLError` 映射；取消传播 |
| `KeychainAPIKeyStoreTests.swift` | 9 | 默认 service、往返、覆盖（连写 3 次）、双 provider 独立、逐字保存、未知 id → nil、删除幂等、缺省删除不抛；环境不可用时按 §4 跳过 |
| `URLSessionTransportTests.swift` | 4 | 仅构造 + 协议一致性 + 默认参数接线；**不调用 `stream(_:)`**，不可能联网 |
| `NetworkingTestSupport.swift` | — | `FakeTransport(actor recorder)`、SSE/JSON 夹具、有界 `drain`、`waitUntil`、Keychain 环境探针 |

矩阵见 [matrix-v0.2.md](matrix-v0.2.md)；方案取舍见 [plan-v0.2.md](plan-v0.2.md)。

## 3. 证据

### 3.1 回归基线（改动前）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✔ Test run with 224 tests in 19 suites passed after 0.048 seconds.
✔ Test run with 141 tests in 16 suites passed after 0.032 seconds.
```

### 3.2 stub 态（当前工作区，新增 52 条）

```bash
$ swift test --package-path Packages/ReadDeepCore --disable-sandbox
✘ Test run with 276 tests in 22 suites failed after 3.021 seconds with 64 issues.
✔ Test run with 141 tests in 16 suites passed after 0.052 seconds.

✘ Suite "OpenAICompatibleClient" failed after 3.020 seconds with 62 issues.
✘ Suite "KeychainAPIKeyStore"   failed after 0.056 seconds with  2 issues.
✔ Suite "URLSessionTransport"   passed after 0.005 seconds.
```

- 失败用例 41 条（39 + 2），通过 235 条（旧 224 + 新 11）。
- **旧套件 0 issue**；`✘ Suite` 仅上述两个新套件 → 未影响 v0.1 契约。
- 全套 ~3.0s（其中 ~2s 是 stub 下两条取消用例等不到首个 delta 的有界超时；实现到位后为毫秒级）。

### 3.3 可满足性验证（关键，防止 v0.1 那类"测试自身缺陷"）

断言是否只是"写给自己看的空话"？我按 SPEC 写了一份**参考实现**（仅用于验证，已完全还原）：

1. 把 `AI/OpenAICompatibleClient.swift`、`AI/KeychainAPIKeyStore.swift` 临时替换为 SPEC 参考实现；
2. 跑全套：

```bash
✔ Test run with 279 tests in 23 suites passed after 2.089 seconds.   # 276 正式 + 3 临时探针
✔ Test run with 141 tests in 16 suites passed after 0.049 seconds.
```

→ **52/52 新用例通过**，说明每条断言都能被一个合规实现满足（`Content-Type` 前缀、`.network` 文案等被有意放宽的部分见 §7）。

3. 还原 stub 并用只读 plumbing 验证字节一致：

```bash
$ git rev-parse HEAD:<file>   vs   $ git hash-object <file>
OpenAICompatibleClient.swift  2280ef4deb82872dc8cd63d4cfe600c31f7da0f1  == 2280ef4d…0f1
KeychainAPIKeyStore.swift     ca969fb9d4e73494245f2453c604b5122c7e8c52  == ca969fb9…c52
```

> 注：`git checkout --` 在本沙箱被拒（`index.lock` 位于 workspace 外，且本会话审批被禁用），
> 故用写回 + 上述 blob hash 校验实现等价的还原，`Sources/**` 与 HEAD 逐字节一致。

### 3.4 取消测试不是空转（负对照）

临时探针（已删除）实测本工具链的取消链：外层 `onTermination` → 取消内层消费任务 →
内层 `next()` 被唤醒 → transport 生产任务 `Task.isCancelled`。

| 场景 | 结果 |
|---|---|
| 消费端 `break` | 生产者在 12ms 内观测到取消 ✅ |
| `Task.cancel()` | 61ms ✅ |
| **负对照**：不转发 `onTermination` 的 client | 2s 内**永不**观测到取消 ✅（用例如期失败） |

## 4. 预期失败清单（stub 下，按组件）

分类口径：**A = stub 未实现**（`CoreError.notImplemented` 或 transport 从未被调用）；
**B = 真实断言失败**（实现存在但行为不符 SPEC）。

| 组件 | 失败数 | 失败形态 | 分类 |
|---|---|---|---|
| URL 拼接 | 6 | `#require(recorder.lastRequest)` 为 nil：client 根本没调用 transport | A |
| 方法与头 / body | 10 | 同上 9 条；`each stream call hits the transport exactly once` 记录 0 ≠ 2 | A |
| SSE 缓冲 / 载荷 | 14 | `outcome.isClean == false`（stub 的 `.notImplemented` 以非 `LLMError` 形式透出）+ deltas 为空 | A |
| 状态码 | 2（6 case） | `outcome.error` 为 nil，期望 `.unauthorized/.insufficientBalance/.rateLimited/.server(500)/.server(418)` | A |
| transport 抛错 | 5 | 期望 `.timeout/.cancelled/.network(non-empty)`，实得 nil | A |
| 取消 | 2 | 首个 delta 永不出现（2s 有界等待后失败） | A |
| Keychain | 2 | `Caught error: .notImplemented("KeychainAPIKeyStore.key"/".removeKey")` | A |

**B 类：0 条。** 依据：§3.3 参考实现下 52 条全通过；§3.2 旧套件 0 issue。

**跳过（不算失败，SPEC §4）**：Keychain 5 条写路径用例——本机 `SecItemAdd` 返回 `100001`，
探针判定环境不可用后 `return`（用例以 pass + 注释形式记录，见 §6）。

## 5. 给 backend 的契约清单（实现时必须满足的点）

按"最容易被写错"排序，每条都能被上面的用例钉住：

1. **取消必须转发**：`continuation.onTermination = { _ in task.cancel() }`。漏了它，两条取消用例必红
   （负对照已证明）。且不要泄漏内层 continuation，否则 transport 侧 `onTermination` 不触发。
2. **字节级缓冲**：`.bytes` 追加到 `Data`，只在最后一个 `\n` **之前**解码。按块 `String(decoding:)`
   会在 `a chunk may end in the middle of a multi-byte character` 上失败（真实 socket 边界会这样切）。
3. **`[DONE]` 立即收尾**：同一块里 `[DONE]` 之后的行必须丢弃（`DONE ends the stream and drops later data`）。
4. **URL 归一化**：剥离**所有**尾部 `/` 再拼 `chat/completions`；`/base//` 不得产出双斜杠。
   `URL.appendingPathComponent("chat/completions")` 会把 `/` 编码成 `%2F`，不要用。
5. **非 200 先于任何字节结束**：`.response` 非 200 立即 `finish(throwing: map(status) ?? .server(status))`；
   418 必须落 `.server(418)`（不是 `.invalidResponse`、不是忽略）。
6. **载荷判定严格**：`choices[0].delta.content` 仅当 `String` 才 yield（null/数字/缺失 → 跳过该行）；
   `usage` 取**顶层** `prompt_tokens`+`completion_tokens`，两者都能取 Int 才 yield `.reported`。
7. **body 键名精确**：`max_tokens`（非 `max_completion_tokens`）、`stream: true` 布尔；
   `jsonMode == false` 时 `response_format` 键**不得存在**（写 `null` 也算失败）。
8. **错误映射优先级**：`URLError.cancelled → .cancelled`、`.timedOut → .timeout`、其他 `URLError →
   .network(localizedDescription)`、非 URLError → `.network(String(describing:))`。别把 `CancellationError`
   映射成 `.network` 以外的值（本套件不强制，但 CoachService 会看到）。
9. **Key 只在 `Authorization` 头**：不得进 body、不得进日志/错误文案。
10. **Keychain 语义**：`key(for:)` 的 `errSecItemNotFound` → `nil`（不是 throw）；
    `removeKey` 的 `errSecItemNotFound` → 成功；`save` 的 `errSecDuplicateItem` → `SecItemUpdate`。
    未知 status 一律 `KeychainError(status:)` 透出，不要静默吞。

## 6. 环境发现（影响 Keychain 用例强度）

- 本机（含本沙箱）**无法写入 Keychain**：`SecItemAdd` 返回 `100001`（非标准 OSStatus，
  非 `-34018`），`SecItemCopyMatching` 返回 `-25300`。原始探针输出：

```
add(plain): 100001      add(sync=false): 100001      add(accessible): 100001
copy: -25300 nil        delete: -25300               copy-after-delete: -25300
```

- 处理：`KeychainProbe`（测试侧，一次性探针）判定不可用 → 5 条**写路径**用例跳过（SPEC §4 允许）。
  2 条**读路径**用例仍真实执行并断言 `-25300 → nil` / `-25300 → 成功`——
  这两条在当前受限环境也能红/绿，是 Keychain 套件里真正有效力的部分。
- 因此合并后 Keychain 套件在 CI/模拟器（有 keychain 权限）才会真正跑写路径；
  **本机复跑看到的是"7 绿 + 2 绿（真实读）"，不代表写路径已被验证**——需在 App/模拟器侧补验。
- 建议 lead 在 G3 验收时，于模拟器里手工确认一次"保存 Key → 设置页显示已保存"，
  因为 `swift test` 宿主无法覆盖写路径。

## 7. 有意放宽的断言（避免过度约束 backend）

| 位置 | 放宽方式 | 理由 |
|---|---|---|
| `Content-Type` | 断言 `hasPrefix("application/json")` | SPEC 写 `application/json`，但实现常带 `; charset=utf-8`，加 charset 不算违约 |
| `.network(description)` | 只断言 case + 非空 | SPEC 未规定文案（`localizedDescription` vs `String(describing:)` 都合规） |
| 非 `URLError` | 只断言 `.network` + 非空 | 同上 |
| `usage` / `delta` 同块顺序 | 不断言两者先后 | SPEC 未规定顺序，只规定各自产出 |

## 8. 合并后复跑（lead 用）

```bash
cd /Users/kerrychu/read-together            # 合并后的主工作区
swift test --package-path Packages/ReadDeepCore --disable-sandbox
# 期望：276 tests / 0 issue  +  141 tests / 0 issue  （合计 417）

# 只看新套件
swift test --package-path Packages/ReadDeepCore --disable-sandbox \
  --filter "OpenAICompatibleClient|KeychainAPIKeyStore|URLSessionTransport"
# 期望：52 tests / 0 issue；Keychain 5 条以 pass+注释形式跳过
```

红灯时的分诊顺序：先看是否 `#require(recorder.lastRequest)` 为 nil（=client 未调用 transport），
再看 `outcome.error` 是否为 nil（=异常没被映射），最后才怀疑断言本身（参考 §3.3 先跑一遍对照）。

## 9. 未做 / 风险

- 未验证真实 HTTP（重定向、超时计时、`URLSession.bytes` 分块行为）——SPEC §4 排除，留集成。
- Keychain 写路径在本机不可满足（§6），靠探针跳过；需模拟器人工补验。
- 取消用例在"实现缺失"时各耗 2s（有界，不会挂死）；实现到位后为毫秒级。
- 未改 `docs/agent/checkpoint.md` / `MEMORY.md`（属 lead 的合并态文件，避免冲突）；
  本轮无 v0.1 遗留缺陷需要上报（旧 224 条复跑全绿，未动其断言）。

## 10. 变更文件清单

```
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/OpenAICompatibleClientTests.swift
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/KeychainAPIKeyStoreTests.swift
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/URLSessionTransportTests.swift
新增  Packages/ReadDeepCore/Tests/ReadDeepCoreTests/NetworkingTestSupport.swift
新增  docs/agent/tasks/test/plan-v0.2.md
新增  docs/agent/tasks/test/matrix-v0.2.md
新增  docs/agent/tasks/test/report-v0.2.md
```

未触碰：`Sources/**`（blob hash 已校验）、`Contracts.swift`、`Transport.swift`、`Package.swift`、
`ios/**`、既有 13 个测试文件、`Tests/ReadDeepCoreBackendTests/**`。

建议 commit message：

```
test(core): v0.2 BYOK networking suites (client SSE, transport, keychain)

- OpenAICompatibleClientTests: URL join, request shape, SSE buffering,
  status mapping, transport error mapping, cancellation forwarding
- KeychainAPIKeyStoreTests: round trip, overwrite, per-provider isolation,
  environment probe skip
- URLSessionTransportTests: construction + conformance only (no network)
- NetworkingTestSupport: actor-recorded fake transport, bounded drain
```

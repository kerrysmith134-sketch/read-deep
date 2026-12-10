# backend progress v0.2 — BYOK 网络层

分支 `backend` · 工作区 `.agents/worktrees/backend` · 2026-12-10

## 阶段记录

| 阶段 | 动作 | 结果 |
|---|---|---|
| Plan | 读 SPEC-v0.2、SPEC-v0.1 §2/§3.9/§3.10、`Transport.swift`、三个 stub、`Contracts.swift`、`Engine.swift` | `plan-v0.2.md` 落盘，选定 URL 字符串拼接 / Task+onTermination / 私有 Encodable / 逐行 Data 缓冲 |
| Baseline | `swift test` | 224 + 141 全绿（365），确认无预置失败 |
| Build (red) | 先写 `FakeTransport.swift` + 3 个测试文件 | 红：全部报 `.notImplemented(...)`；Keychain suite 因探测失败 skipped |
| Build (green) | 实现 `URLSessionTransport` | 编译通过；client 测试仍红 |
| Build (green) | 实现 `OpenAICompatibleClient` | 全绿（此时 Keychain 未实现，但其测试 skip） |
| Build (green) | 实现 `KeychainAPIKeyStore` | 全绿 |
| Verify | `swift test` → 224 + 161；`verify.sh build` → BUILD SUCCEEDED；stub grep 只剩 `CoreError.notImplemented` 定义 | 见 report |
| Review | 自审 diff（3 源文件 +305/−11）；把 Keychain 读路径从「整包跳过」拆成「读路径常跑 + 写路径探测门控」 | 读/删路径 2 条真实执行 |
| 灵敏度 | 临时把 `task.cancel()` 换成 `_ = task` → 取消测试失败（2s 超时），恢复后绿 | 证明取消断言不是空转 |

## 环境探测（Keychain）

本机 `swift test` 进程内：

```
SecItemAdd(legacy keychain, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly) = 100001  // UNIX[Operation not permitted]
SecItemAdd(+ kSecUseDataProtectionKeychain)                                  = -34018 // A required entitlement is not present.
SecItemCopyMatching(missing)                                                = -25300 // errSecItemNotFound
SecItemDelete(missing)                                                      = -25300
```

→ 写路径不可用（沙箱 + 无 entitlement），读/删路径可用；写往返测试按 SPEC §4 探测后 skip。

## 阻塞 / 风险

- 无阻塞。
- Keychain 写往返在本机未执行（环境限制），代码路径靠实现审查 + iOS 真机/模拟器环境执行；已在 report 说明。
- 未 commit/push（按分工由 lead 统一处理）。

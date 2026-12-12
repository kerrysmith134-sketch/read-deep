# CloudKit 双机同步：启用步骤与验收手册

> 状态：脚手架就绪，**未启用**（当前构建无 iCloud entitlement，App 以本地模式运行）。
> 对应 [SPEC v0.4](SPEC-v0.1.md) 之后的 v0.4.1，与 PRD v0.5.3 §5.4 / 架构 §5 一致。

## 现在已完成（不依赖账号）

- **模型兼容性可执行校验**：`CloudKitReadiness.audit(model)` 检查 CloudKit 的硬规则
  （属性必须 optional 或带默认值、关系必须 optional 且有反向、禁用唯一约束、禁用 Transformable），
  `ReadDeepModel.make()` 已修到 0 issue，由 `swift test` 守住。
- **同步状态探测**：`SyncStatusProviding` + App 的 `CloudKitSyncProbe`，
  设置页「记忆与隐私 → iCloud 同步」显示 `iCloud 可用 / 未登录 · 本地模式 / 本地模式 · 未启用 iCloud`。
  未启用时**完全不构造 `CKContainer`**（无 entitlement 时 `CKContainer.default()` 会抛 ObjC 异常，Swift 接不住）。
- **降级语义**：任何非 `.available` 都视为本地模式，全部功能可用，只是不跨设备。

## 启用步骤（需要 Apple Developer 团队）

1. **容器**：在 Apple Developer Portal 创建 CloudKit 容器，例如 `iCloud.com.readdeep.app`
   （与 `ios/ReadDeep.entitlements` 模板一致；换名就同步改两个文件）。
2. **Project**：`ios/project.yml` 的 `ReadDeep` target 增加：
   ```yaml
   CODE_SIGN_ENTITLEMENTS: ReadDeep.entitlements
   ```
   并把 `ios/ReadDeep.entitlements` 里的 `TEAMID` 占位换成团队 ID（如用 CloudKit 共享则再加 shared 容器）。
3. **Info.plist 开关**：增加布尔 `ReadDeepCloudKitEnabled = YES`，
   否则 `CloudKitSyncProbe` 会一直返回本地模式（这是刻意的安全闸）。
4. **Store**：`ReadDeepStore` 已支持
   `.cloudKit(containerIdentifier:url:)`，App 启动也已接好：
   - 打开 `ReadDeepCloudKitEnabled`（Info.plist 布尔）后，启动会先尝试 CloudKit；
   - 容器名取 `ReadDeepCloudKitContainer`，缺省 `iCloud.com.readdeep.app`；
   - 缺少 entitlement / 容器 / 网络时**自动回退本地库**并 toast
     「iCloud 同步没启起来，这次先用本地库。」，不阻塞使用（`-cloudKit` 可强制复现该回退）。
   该模式**失败关闭**：macOS 读自身 `SecTask` entitlement、iOS 读构建开关，
   不满足时抛 `CoreError.cloudKitUnavailable`，不会构造 CloudKit 容器。
5. **Schema**：真机跑一次写操作 → CloudKit Console 看到 Development schema →
   **Deploy Schema to Production**（TestFlight 用的是 Production）。
6. **entitlements**：`aps-environment`（CloudKit 静默推送）+ `UIBackgroundModes: remote-notification`。

## 双机验收（M1 gate，必须真机）

| # | 步骤 | 通过标准 |
|---|---|---|
| 1 | 两台真机同一 Apple ID、TestFlight 包 | 都能看到对方的书架变更 |
| 2 | A 加书 → B 等 30s | B 出现同一本书，状态一致 |
| 3 | 双机同时改同一张卡 → 各自保存 | 生成两个 v2，双方都可见，提示选择/合并 |
| 4 | A 删除卡片 → B 离线 10 分钟 → 联网 | B 的卡被 tombstone 删除，不复活 |
| 5 | A 飞行模式写 turn → 恢复网络 | turn 补齐，顺序正确 |
| 6 | iCloud 未登录设备 | 显示「未登录 · 本地模式」，功能完整 |
| 7 | 冲突后的 `ReviewEvent` | 绑定具体 `versionID`，不绑“第 N 版” |

## 已知限制

- 没有团队/容器时，只能验证模型规则、状态文案与降级路径；**真实同步、冲突、删除不可验证**。
- `ReadDeepStore` 尚未实现 CloudKit 容器模式（见步骤 4），这是启用前唯一缺的代码块。
- CloudKit 生产 schema 只能增量演进：新增字段可以，禁止删字段/改类型。

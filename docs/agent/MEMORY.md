# MEMORY — ReadDeep 开发约定

> 长期有效的事实与坑。新增约定请追加，不要覆盖。

## 产品红线（来自 PRD v0.5.3）

- 书盲：App 不主动向模型注入书名/作者/章节/全文；只传 `genre`/`subgenre`/`mode` 三个短标签。
- 不替读、不判对错、不打分、不做心理咨询；输出只问一个问题。
- 思考卡未确认不入档；已确认卡编辑生成不可变 `CardVersion`，并发保留双方。
- 外部试点只 BYOK；共享 Key 只进内部包，永不入库。
- 事件只写白名单、无内容；导出必须用户主动触发。

## 工程约定

- Core 包 `Packages/ReadDeepCore` 是唯一领域实现；App target 直接编译同一份源码（见
  `docs/ADR/0001-core-sources-in-app-target.md`）。
- `Contracts.swift` 冻结：改签名 = 停止并报告 lead。
- 零第三方依赖（SwiftPM 无远程依赖）；不引 SDK、不引埋点。
- 并发：Swift 6；跨 actor 传值类型；Core Data 放在 actor 内。
- 命名：类型 `Snapshot` 后缀表示跨层 DTO；持久化实体不带 Snapshot。

## 环境坑（macOS + 本机 sandbox）

| 现象 | 原因 | 处理 |
|---|---|---|
| `sandbox-exec: sandbox_apply: Operation not permitted` | 嵌套 sandbox 被禁 | SwiftPM 加 `--disable-sandbox`；编译加 `-Xfrontend -disable-sandbox`（project.yml 已设） |
| `Malformed response` / `ObservableMacro could not be found` | 宏插件宿主也被 sandbox | 同上，确认 `OTHER_SWIFT_FLAGS` 生效 |
| `out of pty devices` / `Pseudo Terminal Setup Error` | PTY 被禁 | 不跑 `xcodebuild test`；用 `swift test` |
| `~/Library/...swiftpm` 不可写 | 用户缓存目录在沙箱外 | 忽略警告；必要时加 `--scratch-path` |
| `Missing package product` | Xcode 本地包解析在沙箱内不稳 | 已改为源码直编，不用 Xcode package |
| 默认 DerivedData 不可写 | 同上 | 统一 `-derivedDataPath build/DerivedData` |

## 常用命令

```bash
swift test --package-path Packages/ReadDeepCore --disable-sandbox
cd ios && xcodegen generate && xcodebuild -project ReadDeep.xcodeproj -scheme ReadDeep \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath ../build/DerivedData \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build
```

模拟器 `ReadDeep-17` = `278C8585-8633-4061-B856-9F7CC235C5C0`。

```bash
bash scripts/verify.sh core|build|ui|all   # 常规验收（build 会校验隐私清单）
bash scripts/verify_byok.sh                # 本地 SSE 假服务端 → 真 URLSession/客户端/CoachService
```

`verify_byok.sh` 不需要真实 Key 或外网：`scripts/sse_stub_server.py` 在 127.0.0.1 上返回分块的
OpenAI 兼容 SSE（故意跨 TCP 写切 UTF-8），测试断言流式内容、请求头、body 的 `stream/json_mode`，
以及 prompt 里不含书名。

## Git

- 主干 `main`；功能分支 `feat/*`；Conventional Commits。
- `ReadDeep.xcodeproj`、`build/`、`.worktrees/` 不入库。

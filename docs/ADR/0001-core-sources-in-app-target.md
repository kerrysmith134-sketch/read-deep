# ADR 0001 — Core 源码同时编入 App target；不使用 Xcode SwiftPM 集成

- 日期：2026-12-10
- 状态：已采用
- 决策人：lead

## 背景

本机（以及三个 agent 的工作环境）运行在文件沙箱内：

1. 嵌套 `sandbox-exec` 被禁 → Xcode 的本地 SwiftPM 包解析/清单编译不稳定，出现
   `Missing package product 'ReadDeepCore'`；
2. `~/Library/Developer/Xcode/DerivedData` 不可写；
3. 模拟器可以安装/启动 App，但 XCTest 因 PTY 被禁无法运行。

同时我们希望：Core 用 `swift test` 在 macOS 上快速 TDD，而 App 用 `xcodebuild` 编译验证。

## 决策

- `Packages/ReadDeepCore` 保持标准 SwiftPM 包（`swift build/test` 可用），**同时**在
  `ios/project.yml` 中把 `Packages/ReadDeepCore/Sources/ReadDeepCore` 作为 App target 的源码目录。
- 因此 Core 不能 `import UIKit/SwiftUI`，也不能依赖 `Bundle.module`；提示词/招式数据以生成源码
  （`Generated/CoachMoves.generated.swift`）形式内置。
- 不使用 Xcode 的 package reference；`ReadDeep.xcodeproj` 由 `xcodegen` 生成且不入库。
- 宏（`@State`/`@Observable`/`#expect`）需要 `-Xfrontend -disable-sandbox`，已在 project.yml 全局设置。

## 后果

- 好处：单一源码、无 Xcode 包解析、`swift test` 快、CI 友好。
- 代价：Core 里不能放 UI/资源加载；App 侧单元测试（XCTest）当前跑不了，验收依赖
  `swift test` + `xcodebuild build` + 模拟器截图。
- 若未来环境允许，可切回 package product 依赖，源码无需改动。

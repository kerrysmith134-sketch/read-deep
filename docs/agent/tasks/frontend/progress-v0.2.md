# frontend progress v0.2

> 分支 `frontend`，worktree `.agents/worktrees/frontend`。计划见 [plan-v0.2.md](plan-v0.2.md)。

## 步骤

| # | 动作 | 结果 |
|---|---|---|
| 1 | 读 SPEC v0.2 §3/§5、v0.1 §2 | 环境坑确认（SwiftPM `--disable-sandbox`、DerivedData 走 `build/`、XCTest 不可用） |
| 2 | 读 Core 真实 API | `CoachService`/`CoachMoveLibrary`/`ContextBuilder`/`StageMachine`/`SearchRanker` 全部真实现；`AI/*` 仍是 backend stub |
| 3 | 统计招式库分布 | `practical`/`science` 无 `clarify`，`mathematics` 无 `challenge`；`subgenre` 是英文方法标签 → 见 plan §3.1/§3.2 |
| 4 | 删 `DemoCoachService.swift`、`DemoCoachLLM.swift` | 会话主链路不再有 Demo 服务；`DemoMoveLibrary`/`DemoPacing` 一并消失 |
| 5 | 新增 `DemoCoachClient`（`LLMClient`）| 读真 prompt → 合法 `CoachOutput` JSON → 6–14 字节/块、30–60ms，首字 150–250ms |
| 6 | 新增 `DemoCoachScript` | 解析 `[Profile] genre:`、`[Methodology] 当前阶段：`/候选、`[Context] 用户：`；招式→阶段查 `CoachMoveLibrary.builtIn()` |
| 7 | 改 `AppContainer` | coach 改 `CoachService`；候选 `builtIn()`；`ContextBuilder.build`；`StageMachine.resolve`；打字机 `reveal`；错误文案 |
| 8 | 改 `DemoCatalog.search` | 改调 `SearchRanker().rank(books, query:limit:)`；删本地 tier 排序与 `normalize` |
| 9 | 改 Key 链路 | `KeychainAPIKeyStore(service: "com.readdeep.llm.dev")`；三态 `KeyStatus`；只显示后 4 位 |
| 10 | 改 Settings/AddBook/Onboarding 文案 | Key 状态与提示、搜索占位符（`SearchRanker` 不支持作者搜索）、BYOK 文案与 `keyStatus.isSaved` |
| 11 | `bash scripts/verify.sh build` | `** BUILD SUCCEEDED **`，0 warning（除 appintents 元数据提示） |
| 12 | `bash scripts/verify.sh ui` | 安装 + 启动 + `build/screens/launch.png`，非空白 onboarding |
| 13 | `-screen session` / `sessionStream` / `settings` 截图 | 会话走完一轮、阶段 挑战→迁移；settings 显示回退态 Key |
| 14 | `bash scripts/verify.sh core` | 224 + 141 = 365 tests passed（Core 未改，回归证据） |
| 15 | 自检 | 无 `fatalError`/`try!`/`as!`/`print(`/`UserDefaults`；冻结文件 0 diff；无 `import ReadDeepCore` |

## 证据文件

- 构建日志：`/tmp/build2.log`（本次会话临时文件，不入库）
- Core 测试：`Test run with 224 tests` / `Test run with 141 tests` 均 passed
- 截图：`build/screens/{launch,session,session-stream-done,settings,addBook,shelf}.png`

## 试错记录

1. 第一次跑 `-screen addBook` 只截到书架（sheet 尚未呈现），把等待从 3s 调到 7s 后正常——
   与本次改动无关，是启动时序。
2. `-screen settings` 最初用真 `saveKey()` 造状态，担心 backend 落地 Keychain 后把假 Key
   写进模拟器钥匙串、影响后续启动联网，改为 `prepareSettingsScreenshot()`
   直接复现「Keychain 不可用」的内存态，不向任何存储写入。

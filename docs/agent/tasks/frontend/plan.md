# frontend plan — ReadDeep iOS 界面

> 分支 `frontend`，worktree `.agents/worktrees/frontend`。
> 依据：SPEC v0.1 §4、docs/03-UI-UX.md、docs/agent/MEMORY.md、prototype/ios-v053。

## 1. 现状与约束

- App 壳只有 `RootView` 占位；Core 源码直接编入 App target，因此 **App 与 Core 同模块**，
  不能写 `import ReadDeepCore`。
- `Packages/ReadDeepCore/**` 当前是 stub：`InMemory*` 仓库、`CoachService`、`SearchRanker`、
  `CoachMoveLibrary` 都抛 `notImplemented` 或返回空。**不能依赖其运行时行为**（lead 明确要求）。
- 冻结：`Contracts.swift`、`project.yml`、`Package.swift`、`docs/**`（除本任务目录）。
- 环境：模拟器 `ReadDeep-17` = `278C8585-…`；构建走 `scripts/verify.sh build|ui`。

## 2. 方案选项

| 选项 | 说明 | 取舍 |
|---|---|---|
| A. 直接依赖 Core 的 `InMemory*` / `CoachService` | 省事 | 合并前全是 stub，界面全空/报错 → 不可演示。**否决** |
| B. App target 实现 Demo 仓库 + Demo 服务，按 Core 协议注入 | 与 Core 实现同名协议，合并后只换注入 | 多写约 600 行 Demo 层；但截图与交互真实。**选择** |
| C. 等 backend 合并后再做界面 | 无返工 | 阻塞本轮交付。**否决** |

## 3. 选择与结构

```
ios/ReadDeep/
├── App/ReadDeepApp.swift       字体注册 + AppContainer 生命周期
├── App/RootView.swift          三 Tab / Onboarding / 会话 / 卡片路由；读 `-screen`
├── App/AppContainer.swift      @Observable @MainActor 注入点 + 缓存 + 动作
├── App/ScreenshotMode.swift    launch argument 解析
├── Demo/                       Demo 仓库（actor）、DemoCoachLLM、DemoCoachService、种子数据
├── DesignSystem/               Tokens / Typography / Icons / Components / FontLoader（移植 v0.5.3）
├── Features/                   Onboarding / Shelf / AddBook / BookDetail / Session /
│                               CardDraft / CardDetail / Archive / Settings / Privacy
└── Resources/catalog.json      30 本演示书目（含 pinyin/pinyinInitials/hotScore）
```

Demo 层实现：

- `DemoShelfRepository`（actor）：2 本在读上限，抛 `ShelfError.activeReadingLimitReached(limit: 2)`；
  额外 `advanceProgress` 供演示「读完本章」。
- `DemoSessionRepository`（actor）：create/append/turns/advanceStage/finish。
- `DemoCardRepository`（actor）：草稿、confirm（v1）、edit（version+1、parent 链）、versions、review、软删。
- `DemoCoachNoteRepository`（actor）。
- `DemoCoachLLM`（`LLMClient`）：`AsyncThrowingStream` 逐字吐合法 `CoachOutput` JSON，
  200–400ms 首字延迟；`DemoCoachService`（`CoachResponding` + App 侧 `StreamingCoach`）：
  选招 → 流式 JSON → 解码 → `CoachTurnResult`，解码失败走安全兜底，永不 throw 到 UI。
- `DemoCatalog`：读 `Resources/catalog.json`，contains + 拼音前缀排序（Core `SearchRanker` 为 stub 不能用）。

## 4. 成功标准

1. `bash scripts/verify.sh build` → `BUILD SUCCEEDED`。
2. `bash scripts/verify.sh ui` → 安装启动、`build/screens/launch.png` 非空白。
3. `-screen onboarding|shelf|session|card|settings` 各出一张非空白、布局正确的截图；
   至少 onboarding / shelf / session 三张经 `read_image` 亲自确认。
4. 主流程可点：Onboarding → 书架（空态/三组/加书）→ 加书搜索 → 详情 → 会话（目标/阶段/流式/反馈/结束）
   → 思考卡（5 字段/来源/确认）→ 归档 → 回看四态 → 设置（Key/偏好/导出/隐私/清空）。
5. 第 3 本在读被拒并给出可操作选择；错误态有下一步动作；关键控件有 `accessibilityIdentifier`。
6. 不触碰冻结文件；不 `import ReadDeepCore`；无 `fatalError`、无网络请求。

## 5. 验证与自检

- Build → UI → 逐屏截图 → `read_image` 目检 → 修 → 复跑。
- 自检 diff：无 stub 文案、无占位 View、无强制解包（常量 URL 除外）。
- 小步 commit：`feat(ui): ...`；最终写 `report.md` 并把 Core 需要的 API 缺口交回 lead。

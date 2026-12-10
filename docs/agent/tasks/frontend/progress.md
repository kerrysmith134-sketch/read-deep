# frontend progress

## 2026-12-10 18:xx — Plan

- 读 SPEC §1/§2/§4/§6、MEMORY、docs/03、Core Contracts/Engine、prototype 设计系统与关键屏幕。
- 确认 Core 为 stub → 采用「App 内 Demo 仓库实现同名协议」方案（lead 已确认）。
- 进入 worktree `.agents/worktrees/frontend`，分支 `frontend`。

## 2026-12-10 18:1x — Build

- [x] DesignSystem 移植（Tokens/Typography/Icons/Components/FontLoader）。
- [x] Demo 层：4 个仓库 + DemoCatalog + DemoCoachLLM（流式合法 JSON）+ DemoCoachService
      （`StreamingCoach` 边流边显示）+ DemoSeed/DemoDraftBuilder + catalog.json（36 本）。
- [x] AppContainer（@Observable，注入 Core 协议）+ ScreenshotMode + RootView。
- [x] 界面：Onboarding 3 屏 / 书架（空态、三组、草稿横幅）/ 加书（搜索、状态选择、第 3 本在读拦截）/
      书详情 / 陪读（目标、阶段胶囊、流式、四选一反馈、结束生成草稿）/ 思考卡草稿（5 字段 + 逐字段来源）/
      回看（四态 + 版本历史 + 编辑 +1）/ 档案 / 设置（Provider/模型/Key/偏好/导出/隐私/清空）。
- [x] 可访问性标识：`shelf.empty`、`shelf.add`、`session.input`、`session.send`、`card.confirm`、
      `settings.export` 等 40+ 个。
- [x] 额外演示路由：`-screen bookDetail|addBook|readingLimit|archive|cardDetail|onboardingByok|
      sessionStream|cardConfirm|cardEdit` 与 `-empty`（空态验证）。

## 2026-12-10 18:2x — Verify

- `bash scripts/verify.sh build` → `** BUILD SUCCEEDED **`（多次）。
- `bash scripts/verify.sh ui` → BUILD SUCCEEDED + 安装启动 + `build/screens/launch.png` 非空白。
- 逐屏截图并用 `read_image` 目检：onboarding / onboarding-byok / shelf / shelf-empty / bookDetail /
  addBook / readingLimit / session / card / cardDetail / archive / settings / launch。
- 最终 `bash scripts/verify.sh ui`（18:27）再次通过，`build/screens/launch.png` 非空白。
- 真实动作验证：`sessionStream` 跑通流式→解析→阶段推进；`cardConfirm` 入档第 5 张卡；
  `cardEdit` 生成第 2 版。
- 期间修掉：ChatRequest 参数顺序、`entry` 参数遮蔽、会话不自动滚底、阶段胶囊随内容滚走、
  详情页 TabBar 遮挡、加书面板重复「未配置」、Onboarding BYOK 裁切与「稍后配置」入口。
- 限制：Xcode 27 无 Simulator.app，无法注入触摸；用同源演示路由验证关键状态（见 report）。

## 完成

- 交付物、截图、缺口、Core API 建议见 `report.md`；按 lead 指示未 commit，全部改动留在 worktree。

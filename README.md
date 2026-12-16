# 读透 ReadDeep

> **状态（2026-12-16）**：v0.5 本地优先骨架完成，补上逐张旧卡授权、卡片「最近删除」30 天恢复、章节管理与陪读记录删除。Core 领域引擎 + SwiftUI 全链路（引导/书架/加书/陪读/卡片/回看/周复盘/语音/设置）、SQLite 持久化、BYOK 客户端、本地反馈/安全/诊断事件均已落地；**690+ 条测试全绿**。CloudKit 真实双机同步、TestFlight 与公开上架仍需 Apple Developer 账号。
>
> **一句话**：AI 不替你读书，只陪你想。它看不到书，只根据你的表达，按体裁用不同方法追问；书、思考卡和数据都在你的 iPhone 与 iCloud 里。

## 现在能做什么

- 本地优先：SQLite 持久化，重启不丢；可选 iCloud 私有库（代码就绪，等账号启用）。
- 陪读：六阶阶段机、6 个 GenreProfile、110 条招式、真 Prompt/护栏/JSON 输出/兜底；Demo LLM 离线可跑。
- BYOK：OpenAI 兼容流式客户端 + Keychain；`scripts/verify_byok.sh` 用本地假 SSE 服务端跑真链路。
- 语音：Apple Speech 端上优先，60 秒上限，转写必须确认才发送。
- 卡片与回看：五字段、不可变版本、四态表态、周复盘（纯本地聚合）。
- 记忆授权：设置里的「AI 记得什么」逐卡开关；每次陪读顶部的「本次发送」列出实际会发送的旧卡与已开启偏好，可逐项取消（默认最近 2 张，最多 3 张）。
- 删除与恢复：卡片详情底部可删除；进入 档案 → 最近删除，30 天内可恢复，过期后连同版本与回看记录彻底删除。
- 章节管理：书详情 → 章节，可改名、删除、追加（最多 200 章）；删除会同步调整阅读进度。
- 陪读记录：书详情按书列出历史会话（目标、轮数、时间），单次可删除；「直接离开」不再把未完成会话留下。
- 隐私：本地诊断/反馈/安全事件（白名单 + 保留期）、Markdown/JSON/诊断导出、删除全部数据（含 Key）。
- 无障碍：Dynamic Type、44pt 命中区；QA 报告见 [docs/qa](docs/qa/REPORT-2026-12-10.md)。

## 本地开发

```bash
bash scripts/verify.sh core     # swift test（670+）
bash scripts/verify.sh build    # xcodegen + iOS 模拟器构建 + 隐私清单校验
bash scripts/verify.sh ui       # 构建 + 启动 + 截图
bash scripts/verify_byok.sh     # 本地 SSE 假服务端 → 真实网络客户端 → CoachService
bash scripts/cloudkit_ready.sh  # 报告当前构建能否启用 CloudKit
```

CI：[.github/workflows/ci.yml](.github/workflows/ci.yml)（macOS：Core 测试 + App 构建 + 隐私清单）。
端到端应跑在真机/真账号上的项见 [CloudKit 手册](docs/cloudkit-dual-device.md) 与 [QA 报告](docs/qa/REPORT-2026-12-10.md)。

## 代码结构

| 路径 | 内容 |
|---|---|
| [`Packages/ReadDeepCore`](Packages/ReadDeepCore) | 领域引擎（阶段机/上下文/Prompt/护栏/JSON 教练/卡片/检索/仓库），零依赖，`swift test` |
| [`ios`](ios) | SwiftUI App（xcodegen 生成工程）；直接编译 Core 源码 |
| [`prototype`](prototype) | v0.5.3 静态评审板、截图、旧原型（`prototype/ios-v053`，仅参考） |
| [`SPEC-v0.1.md`](SPEC-v0.1.md) … `SPEC-v0.4.md` | 各轮开发契约、验收门、协作规则 |
| [`docs/agent`](docs/agent) | 长期约定（MEMORY）与进度（checkpoint） |
| [`docs/qa`](docs/qa/REPORT-2026-12-10.md) | 全链路测试报告与修复记录 |
| [`docs/privacy-policy-draft.md`](docs/privacy-policy-draft.md) | 隐私政策草稿（待法务） |
| [`CHANGELOG.md`](CHANGELOG.md) | 版本变更记录 |

开发命令见 [MEMORY](docs/agent/MEMORY.md)；验收：`scripts/verify.sh all`。

## 最终文档

| 文档 | 内容 |
|---|---|
| [PRD v0.5.3](docs/01-PRD.md) | 产品定义、A 类回应、P0 范围、数据/指标/合规、里程碑 |
| [iOS 架构](docs/02-ARCHITECTURE.md) | SwiftUI + Core Data + CloudKit、BYOK、语音、书目、M1 spike |
| [UI/UX 设计系统](docs/03-UI-UX.md) | 纸与墨、令牌、组件、屏幕、v0.5.3 状态矩阵 |
| [方法论引擎](docs/04-METHODOLOGY.md) | 通用动作 + 6 个 GenreProfile、问题库、rubric、失败分类、学习闭环 |
| [类型化阅读方法论](docs/05-GENRE-METHODOLOGY.md) | 从 Adler/Bauer/Foster/Pryor/Greenhalgh 等提取的 6 类读法 |
| [教练内容包](docs/coach/README.md) | playbook、110 条问题库、rubric、失败分类、120 条评测 |
| [盲评报告 v0.1](docs/coach/evals/report-v0.1.md) | 120×7×2 + 60 holdout；P8 自动 100%，独立复核 99.2%，F2 0.83%，holdout 95.0% |
| [陪读姿态修订](docs/coach/coach-stance-revision-v0.1.md) | 接住 → 给一个角度 → 一个具体 invitation；问题不是每轮 KPI |
| [反馈—学习闭环](docs/coach/feedback-learning-loop-v0.1.md) | 静态库只是先验；本读者案例库 + 检索 + 系统方法版本 |
| [20 条姿态样例](docs/coach/stance-examples-v0.1.md) | 情绪/强判断/被淹没/怀疑作者的改写 |
| [姿态 smoke](docs/coach/evals/stance-smoke-v0.2.md) | 20 条；方向成立，1 条 invitation 仍需收单任务 |
| [姿态人工评审包](docs/coach/evals/stance-review-packet-v0.1.md) | 20 条空白评分表：被听见/新角度/不机械/自主 |
| [独立复核包](docs/coach/evals/human-review-packet-v0.1.md) | 20 条 P8 空白评分表，给独立评审员 |
| [独立 AI 复核](docs/coach/evals/independent-ai-review-v0.1.md) | 19/20；发现 `lit_fict_01` 的 F2 | 不是人类 |
| [iOS 可运行原型](ios/README.md) | v0.5.3 六状态原型；不含真实网络/同步/模型调用 |
| [可运行原型截图](prototype/shots/overview.png) | 六屏总览：BYOK、发送范围、版本冲突、偏好、语音回退、设置 |
| [静态评审板](prototype/review.html) | v0.5.3 关键状态：BYOK、发送范围、版本冲突、偏好、语音回退 |

## 当前定版决策

1. **外部试点只 BYOK**；共享 Key 只进内部开发包；公开前薄网关或每用户 Key。
2. **MVP 不做 CloudKit 公共库**；只做本地事件 + 用户主动导出 + 访谈。
3. **最多 2 本在读**；阅读目标开场一行可选；已确认卡可编辑 + 不可变版本。
4. **6 个 Profile 基线全做**，深度优先实用非虚构 + 哲学；混合体裁 1 主 + 1 副。
5. **方法论资产**：110 条招式只是先验，不是产品价值；格式/安全盲评通过，但“被听见/新角度”人工复核失败。已起草[姿态修订](docs/coach/coach-stance-revision-v0.1.md)、[20 条样例](docs/coach/stance-examples-v0.1.md)与[反馈—学习闭环](docs/coach/feedback-learning-loop-v0.1.md)：本读者案例库 + 检索 + 系统方法版本。**不再用单问率当质量证明。**
6. **书目 M0 500 本**；2,000 本验证需求后再扩。
7. **周复盘 P1**；不进 MVP 关键路径。
8. **不承诺"模型不知道书"**：App 不主动注入书籍元数据；用户主动输入的书籍信息/引用可能随对话发送。
9. **不做模型微调**；自学习限于会话内、可见陪读偏好、系统级方法迭代。

## 签署前还差

- [x] 首轮 120 条 ×7 版盲评已跑（P8 自动 100%，独立复核 99.2%，F2 0.83%）；60 条 holdout 95.0%；
- [ ] 独立人类复核 20 条 + holdout 60（F2/F1/X1/F14 已为 0；F4/F5 边界待确认）；
- [ ] M1 双机并发编辑/删除/回看绑定；
- [ ] 外部 TestFlight 包验证不含共享 Key；
- [ ] iOS 18–26 语音真机矩阵；
- [ ] Agnes/供应商书面数据条款；
- [ ] 本读者案例库/反馈采集/检索的 M1 设计验证；
- [ ] 设计冻结包（屏幕/状态/文案/验收）签署。

**在这些证据齐备之前，不写生产代码。**（2026-12-10 例外：按 SPEC v0.1 开发内部可运行骨架，用于验证交互与工程结构；上述证据仍是公开试点/上架的门槛。）

## 目录

```
docs/
  01-PRD.md
  02-ARCHITECTURE.md
  03-UI-UX.md
  04-METHODOLOGY.md
  05-GENRE-METHODOLOGY.md
  coach/
    README.md
    coach-playbook.md
    question-bank.yaml
    rubrics.yaml
    failure-taxonomy.yaml
    evals/seed-cases.yaml
prototype/
  review.html
  shots/overview.png
ios/
  ReadDeep/...（v0.5.3 原型）
```

历史版本、旧评审、旧 HTML 原型、catalog/research 过程文件已移出工作区；v0.1 iOS 工程已恢复并更新为 v0.5.3 原型。备份在 `/tmp/read-together-backup-20261209-214643.tar.gz`，归档目录在 `/tmp/read-together-cleanup-20261209-2146`。

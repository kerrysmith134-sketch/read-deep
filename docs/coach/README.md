# 读透教练内容包 v0.1

> 类型化方法论的**可执行版本**。研究提取见 [类型化阅读方法论 v0.1](../05-GENRE-METHODOLOGY.md)；引擎结构见 [方法论引擎 v0.2](../04-METHODOLOGY.md)。
>
> **v0.5.3 口径**：6 个 profile 基线全做；深度优先实用非虚构 + 哲学；当前 110 招 / 120 用例已写。格式/安全盲评 P8 99.2%，但**“被听见/新角度”人工复核失败**；先做[陪读姿态修订](coach-stance-revision-v0.1.md)，不把单问率当质量。

| 文件 | 内容 | 状态 |
|---|---|---|
| [`coach-playbook.md`](coach-playbook.md) | 教练手册：身份、七个动作、六阶、6 个 profile、用户状态、语气、Prompt 契约 | 草稿 v1.0 |
| [`question-bank.yaml`](question-bank.yaml) | **110 条**招式：6 个 profile ×15 + 20 通用 | 已写；首轮盲评已跑 |
| [`rubrics.yaml`](rubrics.yaml) | 通用维度 + 6 个 profile 的类型维度 | 草稿 |
| [`failure-taxonomy.yaml`](failure-taxonomy.yaml) | 15 类通用失败 + 6 类类型失败 + 跨体裁错误 | 草稿 |
| [`stance-examples-v0.1.md`](stance-examples-v0.1.md) | 20 条情绪/强判断/被淹没/怀疑作者改写 | 待人工评审 |
| [`feedback-learning-loop-v0.1.md`](feedback-learning-loop-v0.1.md) | 本读者案例库 + 反馈 + 检索 + 系统方法版本 | 设计 |
| [`evals/stance-smoke-v0.2.md`](evals/stance-smoke-v0.2.md) | 20 条姿态 smoke；1 条 invitation 待收单任务 | smoke |
| [`evals/stance-review-packet-v0.1.md`](evals/stance-review-packet-v0.1.md) | 20 条姿态人工评审包 | 待填 |
| [`evals/seed-cases.yaml`](evals/seed-cases.yaml) | **120 条**用例（6 profile ×20） | 已跑首轮盲评 |
| [`evals/report-v0.1.md`](evals/report-v0.1.md) | 2520 次主集 + 360 次 holdout；P8 99.2%；F2 0.83% | 报告 |
| [`evals/human-spotcheck-v0.1.md`](evals/human-spotcheck-v0.1.md) | 20 条人工式抽检；4 个评分误报 | 待独立复核 |
| [`evals/human-review-packet-v0.1.md`](evals/human-review-packet-v0.1.md) | 独立评审员填写的 20 条复核包 | 待填 |
| [`evals/independent-ai-review-v0.1.md`](evals/independent-ai-review-v0.1.md) | 独立 AI 复核 19/20；发现 1 个 F2 | 非人类 |
| [`evals/holdout-v0.2.yaml`](evals/holdout-v0.2.yaml) | 60 条独立 holdout；P8 95.0% | 已跑 |

## 当前计数

- Profile：6/6（文学、哲学、科学、历史、数学、实用）
- 问题库：110 条（已完成）
- 评测：120 条（已完成）
- Rubric：6 个 profile 全覆盖
- 失败分类：通用 15（F1–F15）+ 类型 6 + 跨体裁 1 组

## 下一步

1. 独立人类复核 20 条抽检，确认 F2/F11 口径。
2. 做 P8 修 `hist_13` 的“是谁 + 什么处境”。
3. holdout 60 已跑 57/60；确认 F4/F5 边界后再定 `coach-v1.0`。

## 原则

- 不把书名/作者/章节/原文传给模型；只传 `genre` / `subgenre` / `mode`。
- 通用的是七个动作，不是固定问题句式。
- 每个 profile 有独立的证据标准、禁止问法、失败分类。
- 不给用户打分；rubric 只用于选下一招。

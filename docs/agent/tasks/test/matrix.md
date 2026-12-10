# test matrix — 组件 × 正常 / 边界 / 对抗

> 每条场景对应 `Packages/ReadDeepCore/Tests/ReadDeepCoreTests/` 里的一个或多个 `@Test`。
> 断言依据：`SPEC-v0.1.md` §3 的行为契约；不参考 backend 实现。

| # | 组件（文件） | 正常 | 边界 | 对抗 / 负面 |
|---|---|---|---|---|
| 1 | **StageMachine** `StageMachineTests` | 前进 1 步、前进 2 步、后退 1 步、任意阶段 → internalize、原地停留 | 36 对转移真值表（独立按 §3.1 规则实现）；`resolve` 合法返回 proposed / 非法返回 current | internalize 不能去任何其他阶段；跳 3 步（retell→challenge/transfer）；后退 2 步（challenge→retell）；跨级往返 |
| 2 | **Guardrails** `GuardrailsTests` | 干净输出 → 0 violations、details 空；合法 stage/profile/move | 120 字符问题不判超长；121 判超长；单个问号 + 单个疑问词不判多问 | 8 类违规逐条：空问题、多问号、协调词+≥2 疑问词、8 个禁用短语（含 `第 N 页` 正则变体）、profile 不符、非法 stage、move 不在候选、空 acknowledgment；`stop=true` 跳过 5 项内容检查但保留 3 项结构检查；details 与 violations 同长同序；同一违规只记一次 |
| 3 | **ContextBuilder** `ContextBuilderTests` | goal 取首行；turns/cards/notes 正常截取；stage/profile 原样 | 6 轮上限（8 轮取后 6 保持时序）；3 张卡上限；3 条 enabled notes；goal 恰好 120 字符不截断；121+ 截断到 120（Character 计数）；空 goal → nil | goal 只有空白 → nil；notes 混入 disabled 只取 enabled 前 3；上下文结构不含书名/作者/ISBN 字段（Mirror 校验） |
| 4 | **PromptAssembler** `PromptAssemblerTests` | 六段标题齐且顺序正确；profile 三短标签；methodology 阶段 + 候选行；context 目标/轮次/卡/偏好；task JSON 键；guard 四条 | 候选 7 条只取前 5；候选 2 条不补造；六段版本 `coach-v1`；SHA-256 64 位小写 hex 且等于 text 的真实摘要 | 相同输入两次 → text+sha 完全相同；6、7 号候选不得出现；上下文里不得出现未传入的书名 |
| 5 | **SSEParser** `SSEParserTests` | `data: {json}` → .json；`data:[DONE]` → .done | 空行/纯空白 → nil；`data:` 后无空格；载荷首尾空白 trim；`[DONE]` 前后空白 | `:comment` 注释；`event:` / `id:` / `retry:` → nil；`data:` 空载荷 → nil；非 data 前缀行 → nil |
| 6 | **LLMHTTPErrorMapper** `LLMHTTPErrorMapperTests` | 401/402/429 映射到对应错误 | 500、502、599 → `.server(status:)` | 200/204/301/400/404/418/600/0 → nil；600 不属 5xx → nil |
| 7 | **CoachMoveLibrary** `CoachMoveLibraryTests` | builtIn 110 条；候选过滤（stage/genre/subgenre/mode）全部满足；id 字典序 | limit 5/3/1、limit 大于可用数；候选数 ≤5；`count(for:)` 六 profile 各 35（含 any 20；6×15 分布由 CoachAssets 断言） | 不得出现 stage 为 `any`/`orient` 的招式；不得出现别的 genre/subgenre/mode；数学 profile 命名一致性（main 已把资产 `math` 统一为 `mathematics`） |
| 8 | **CoachService** `CoachServiceTests` | 干净 JSON → 返回、`regenerated=false`、`usedSafeFallback=false`、promptVersion、candidateMoveIDs ≤5 | 带 ```json 围栏可解析；`usage` 事件忽略；请求参数 model/maxTokens=300/jsonMode/messages.system | 首次多问号 → 重生成（2 次请求、`[Correction]`）→ 成功；首次坏 JSON → 重生成 → 成功；两次都违规 → 兜底逐字 `uni_example`/「我听到你说的了。」/「你能举一个具体的例子吗？」；空候选 → `invalidContext("no candidates")` 且不发请求；流错误原样透传；`stop=true` 一次返回不重生成 |
| 9 | **CardDraftValidator** `CardDraftValidatorTests` | 五字段按规范顺序输出；文本不改写 | 输入乱序仍按规范顺序；部分字段被丢弃时剩余保序 | 空文本 → `empty:<key>`；无来源 → `no_source:<key>`；来源 id 不属于会话 / 不是 user turn → `invalid_source:<key>`；重复 key → `duplicate:<key>`；dropped/reasons 一一对应且按输入顺序；contentHash 64 位小写、稳定、任一字段变化即变、换 id/title/version 不变 |
| 10 | **SearchRanker** `SearchRankerTests` | 空查询按 hotScore 降序；5 档优先级（精确 > 标题前缀 > 拼音前缀 > 首字母前缀 > 标题包含）；同档 hotScore 降序再标题升序 | limit 生效；大小写/空白/标点归一化后精确命中；拼音与首字母命中 | 无命中被排除；查询只匹配低档时不越级；同分同标题仍确定 |
| 11 | **InMemory repos** `InMemoryRepositoryTests` | shelf add 默认 wantToRead；session create/append/turnCount/advanceStage/finish；card 草案与确认分离、确认生成 v1；edit 生成 v+1、parent 指上一版、旧版不可变；notes 增删查；analytics 按写入顺序 | 在读 2 本时第 3 本 `setStatus(.reading)` → `ShelfError.activeReadingLimitReached(limit: 2)`；释放一个名额后可再转；同一 book.id 重复 add 不重复；编辑两次保留 3 个版本；props 值 64 字符截断 | 软删后 cards() 不含；未确认不入 cards()；未知白名单键丢弃、白名单键保留；review 传合法 versionID 不崩且不改卡片 |
| 12 | **CoachAssets** `CoachAssetsTests` | 解码 `CoachMoveAssets.json` → 110 条 | 6×15 + any 20 分布；id 唯一；stage ∈ 六阶 + `any`/`orient` | 每条 id/move 非空；JSON 可重复解码且结果一致 |
| 13 | **CoreDataStore**（P1）`CoreDataStoreTests` | 未实现 → `try?` 为 nil → 直接 return（不算失败） | — | 已实现时：Book/Shelf/Turn/Card 往返 + 2 本在读上限 |

## 非目标

- 真实网络 / 真实 API Key / CloudKit / XCTest / XCUITest（SPEC §5 明确排除）。
- `ios/ReadDeepTests`、`ios/ReadDeepUITests` 新增用例（PTY 被禁，不可运行，保留占位）。
- 通过读实现来"校准"断言：断言只来自 SPEC。

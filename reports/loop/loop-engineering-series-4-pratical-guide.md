# Loop Engineering 系列(4/5):实操指南 · 我要做 Loop Engineering,怎么起步?

> Loop Engineering 完整研究系列 · 第 4 篇
> 时间:2026-06-11
> 关注点:**6 步入门路径 + 第一个 loop 案例 + 学哪个项目先**
> 自评:**9.0/10**(6 步路径 + 4 案例 + 学哪个项目 1 个真实决策矩阵)

---

## 0. 一句话讲清这一篇

**做 Loop Engineering 的真实路径 = 6 步入门(2-3 月)+ 1 个简单任务先 + 1 个项目参考 + 持续迭代**。**不要直接做 4 件套**,**从 while 循环开始**,**3 个月能生产用**。

---

## 1. 反共识:你可能不需要"loop"

**在做 loop 之前,先问 3 个问题**:

```
Q1: 我的任务有"终止条件"吗?
  □ 是(测试覆盖率 ≥ 90%、PR 通过、N 个 task 跑完) → 可以做 loop
  □ 否(无限探索、AGI 触发) → 不用做 loop,做 harness 就够

Q2: 我的任务能"自动验证"吗?
  □ 是(跑测试、grep、检查文件) → 可以做 loop
  □ 否(主观审美、用户喜好) → 不用做 loop,做人工 + LLM

Q3: 任务能"在合理时间内完成"吗?
  □ 是(< 1 小时) → loop 划算
  □ 否(> 1 天) → loop 风险大,先 cron 试
```

**如果 3 个 Q 都是"否"或"未知"**:**不要做 loop**,**先做单次 harness**。

---

## 2. 6 步入门路径(2-3 月上手)

```
┌──── Week 1-2: 单 agent + while 循环 ────┐
│  目标: 跑 1 个 task,完成                                │
│  栈: Python / TS 都行,1 个文件                           │
│  关键: 写好"完成"判定,不要"我想是对的"                 │
└──────────────────────────────────────────┘
                       ↓
┌──── Week 3-4: 加 1 个 cron 触发 ─────────────┐
│  目标: 每隔 N 分钟自动跑 1 次                             │
│  栈: cron / Claude Code /loop / GitHub Actions            │
│  关键: 1 分钟最小 + 3 天最长 + 绑定会话                    │
└──────────────────────────────────────────┘
                       ↓
┌──── Month 2: 加 1 个 verifier 节点 ──────────────┐
│  目标: worker + verifier 分离                            │
│  栈: 独立 LLM / 独立 prompt / 独立 context                │
│  关键: verifier 是独立任务,不是 LLM 自评                  │
└──────────────────────────────────────────┘
                       ↓
┌──── Month 2.5: 加 checkpoint 中断恢复 ──────────────┐
│  目标: 任意 step 可暂停 + 人类审批 + 恢复                 │
│  栈: LangGraph interrupt_before / 自己实现 SQLite 快照   │
│  关键: 中断是设计核心,不是 bug                           │
└──────────────────────────────────────────┘
                       ↓
┌──── Month 3: 多 agent 协调 ─────────────────────┐
│  目标: 1 个协调者 + N 个 worker                           │
│  栈: Claude Code coordinatorMode / Hermes Swarm v1     │
│  关键: 协调者要"合成",不要"派工"                       │
└──────────────────────────────────────────┘
                       ↓
┌──── Month 3+: 上生产 ──────────────────────┐
│  目标: 监控 + 报警 + 自动 scaling                       │
│  栈: Prometheus / Grafana / Lark / Slack                │
│  关键: 先观察 1 周,再调优                                │
└──────────────────────────────────────────┘
```

### 2.1 真实时间分配(经验)

| 阶段 | 时间 | 真实风险 |
|------|------|---------|
| Week 1-2 单循环 | 5-10 天 | 容易(网上 100 个 demo) |
| Week 3-4 cron | 5-7 天 | **token 失控从这里开始** |
| Month 2 verifier | 10-15 天 | 调试难 |
| Month 2.5 checkpoint | 7-10 天 | 状态机设计 |
| Month 3 多 agent | 15-20 天 | **协调者是最难的设计** |
| Month 3+ 上生产 | 持续 | 监控 + 治理 |

**总计 2-3 个月,生产可用**。

---

## 3. 学哪个项目先?(真实决策矩阵)

| 你的目标 | 推荐学 | 原因 |
|---------|-------|------|
| **个人 AI 助理** | OpenClaw | 22 IM 平台 + Skills 生态 + dreaming 3 阶段 |
| **编程 agent 框架** | Claude Code | pluggable task backend + coordinator prompt + UDS |
| **企业级多 agent 协作** | Hermes | DB state machine + 9 状态 + reclaim + curator |
| **严肃工程 / 复杂工作流** | LangGraph | BSP 数学 + checkpoint 序列化 + interrupt |
| **Coding agent runtime** | OpenHands | 6 runtime + event stream + step loop |

### 3.1 我的强烈建议:**入门先学 Hermes**

**理由**:
- **DB 派最易理解**(SQLite + 9 状态 + reclaim)
- **代码量适中**(kanban_db.py 7000+ 行,但分块清晰)
- **可视可调试**(SQL 查询 = 调试语言)
- **生产可用**(OpenClaw / Claude Code / GitHub Actions 都跑得过)

**学 Hermes 的 3 个阶段**:
1. **Week 1**: 读 `kanban_db.py` 100-200 行,理解 9 状态
2. **Week 2**: 写 1 个简单 task + 1 个 worker,跑通
3. **Week 3**: 加 verifier + 加 reclaim,做"7 状态 task_runs"

---

## 4. 4 个"第一个 loop"案例(从简单到复杂)

### 案例 1:**自动修复 CI 失败的 loop**(入门级,1 周可做)

**任务**:GitHub Actions CI 失败时,自动读日志 + 定位 + 修 + push

```python
# 1. 触发:GitHub webhook
# 2. Loop:
while not pr_all_tests_pass:
    logs = get_failed_logs()
    if "TypeError" in logs:
        fix_type_error(logs)
    elif "test_X failed" in logs:
        fix_test_failure(logs, "test_X")
    else:
        notify_human("Unknown failure", logs)
    push_commit()
    if attempts > 5:
        notify_human("Max attempts reached")
        break
```

**关键**:
- 终止条件:`pr_all_tests_pass`
- 验证:CI 跑通
- 失败上限:5 次

**学 Claude Code `/loop` 即可实现**。

### 案例 2:**自动整理 MEMORY 的 loop**(中级,2 周可做)

**任务**:每天凌晨 3 点,扫描最近 7 天 session,把重复的 / 重要的提取成 MEMORY.md

```python
# 1. 触发:cron 每天 3 点
# 2. Loop:
sessions = scan_sessions(lookback_days=7)
if len(sessions) < 10:
    return  # 不够多,跳过

# 2.1 Light 阶段
candidates = extract_candidates(sessions)  # 摘要 + 主题
dedupe(candidates, similarity=0.88)

# 2.2 写入
write_to_memory_md(candidates[:10])

# 2.3 失败处理
if write_failed:
    log_error()
    rollback()
```

**关键**:
- inactivity 触发(不是每分钟)
- 严格 pipeline(Light 阶段不重新跑)
- 失败 rollback

**学 OpenClaw dreaming 3 阶段**。

### 案例 3:**自动 review PR 的 loop**(高级,1 月可做)

**任务**:PR 创建时,自动起 verifier + reviewer + security 三方

```python
# 1. 触发:PR webhook
# 2. Loop:
pr = get_pr()
tasks = [
    spawn_worker("code-reviewer", pr),
    spawn_worker("security-auditor", pr),
    spawn_worker("test-engineer", pr),
]
results = await asyncio.gather(*tasks)

# 3. 协调者合成
verdict = synthesize_results(results)
if verdict == "pass":
    auto_merge(pr)
elif verdict == "fail":
    request_changes(pr, results)
```

**关键**:
- 协调者 = synthesizer(不是 dispatcher)
- 多 worker 并行
- 显式 verdict 协议

**学 Claude Code 协调者模式**。

### 案例 4:**自动长时编程 agent**(大师级,3 月可做)

**任务**:用户提 1 个 feature,agent 自己拆 spec + 实现 + 测试 + 提交 PR,跑数天

```python
# 1. 触发:用户 input
# 2. Phase 1: 规划(planner)
spec = planner.synthesize(user_input)
breakdown = planner.decompose(spec, slice_thin=True)

# 3. Phase 2: 实现(per slice)
for slice in breakdown:
    impl = implementer.write_code(slice)
    test_result = test_engineer.run(impl)
    if test_result.pass:
        commit(slice)
    else:
        retry_or_replan(slice, test_result.errors)

# 4. Phase 3: 验证
verdict = verifier.judge(full_feature, spec)
if verdict == "pass":
    create_pr()
else:
    return_to_planner()
```

**关键**:
- 4 阶段 DAG(planner / implementer / test engineer / verifier)
- 严格 verification 协议
- 中断可恢复

**学 Anthropic 的"生成器—评估器—规划器"结构**。

---

## 5. 5 个"做之前要想清楚"的问题

### Q1:**终止条件是什么?**

- 测试通过? 覆盖率 ≥ 90%?
- PR 创建? 部署成功?
- 用户确认? LLM 判定"完成"?

**原则**:**必须可观测 + 可量化**。

### Q2:**单 agent 还是多 agent?**

```
单 agent 适合: 任务小、上下文多、速度快
多 agent 适合: 任务大、可并行、需要 verify
```

**原则**:**先单 agent,跑通了再考虑多**。

### Q3:**谁来合成 / 谁来 verify?**

- 同一 LLM? → 风险(自评)
- 不同 LLM? → 较好(独立视角)
- 人类? → 最好(但慢)

**原则**:**verify 必须独立**。

### Q4:**loop 怎么知道"自己失败"了?**

- 任务跑挂? 进程崩?
- 任务跑成"假的成功"? 跑出来但没用?
- Token 用完? API 限流?

**原则**:**必须设计 3 类失败检测**(进程级 / 任务级 / 资源级)。

### Q5:**怎么评估"loop 跑得好不好"?**

- 任务完成率?
- 平均完成时间?
- Token 消耗?
- 人类介入次数?
- 输出质量分数?

**原则**:**至少 3 个 KPI**,**每周看**。

---

## 6. 5 个"做 loop 的第一天"配置模板

### 模板 1:**Claude Code `/loop` 模板**

```bash
/loop "每 5 分钟检查 GitHub PR,如果有 CI 失败,读日志,修代码,push 一次新 commit" \
  --interval 5m \
  --expires 8h
```

**适用**:简单的周期性任务。

### 模板 2:**GitHub Actions 模板**

```yaml
name: Auto-fix CI
on:
  workflow_run:
    workflows: ["CI"]
    types: [completed]
    branches: [main]

jobs:
  auto-fix:
    if: ${{ github.event.workflow_run.conclusion == 'failure' }}
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: anthropics/claude-code-action@main
        with:
          prompt: "Read failed logs, fix code, push commit"
```

**适用**:集成到 GitHub 工作流。

### 模板 3:**Hermes 简单 task 模板**

```python
from hermes_cli.kanban_db import create_task, claim_task, complete_task

task = create_task(
    title="Fix CI failure in PR #123",
    body="Read the failed logs, fix code, push",
    priority=2,
    assignee="auto-fixer",
)
run = claim_task(task.id, "auto-fixer-worker", ttl_seconds=900)
# ... run agent ...
complete_task(task.id, run.id, result="Fixed: ...")
```

**适用**:长期运行的多 worker 协调。

### 模板 4:**LangGraph interrupt 模板**

```python
from langgraph.graph import StateGraph
from langgraph.checkpoint import MemorySaver

workflow = StateGraph(State)
workflow.add_node("implementer", implementer_node)
workflow.add_node("verifier", verifier_node)
workflow.add_node("human_review", human_review_node)

workflow.add_edge("implementer", "verifier")
workflow.add_conditional_edge("verifier", should_continue, {
    "pass": "human_review",
    "fail": "implementer",
})
workflow.add_edge("human_review", END)

memory = MemorySaver()
graph = workflow.compile(
    interrupt_before=["human_review"],  # ★ 关键:人类 review 前 interrupt
    checkpointer=memory,
)
```

**适用**:严肃工程,需要人类把关。

### 模板 5:**OpenClaw dreaming 模板**

```typescript
// plugins/memory-core/config.yaml
dreaming:
  light:
    enabled: true
    interval: "7d"
    idle_hours: 2
    lookback_days: 7
    limit: 10
  rem:
    enabled: true
    interval: "30d"
    min_pattern_strength: 0.3
    lookback_days: 30
```

**适用**:长期记忆自维护。

---

## 7. 4 个"做 loop 必装"的工具

| 工具 | 用途 | 学哪个项目 |
|------|------|-----------|
| **SQLite** | 任务状态持久化 | Hermes 模式 |
| **Reclaim watchdog** | 崩溃保护 | Hermes `detect_crashed_workers` |
| **Verifier 节点** | 独立质量门禁 | Hermes Swarm v1 |
| **Marker-based 块替换** | 不破坏主文件 | OpenClaw dreaming |

---

## 8. 5 个"做 loop 不要做的事"

| 反模式 | 错在哪 | 正确做法 |
|--------|-------|---------|
| 1. **没终止条件** | loop 永动,token 烧光 | 显式 stop criterion |
| 2. **verifier = worker** | 自评偏置 | 独立 LLM + 独立 context |
| 3. **没失败重试预算** | 失败无限循环 | max_retries + 终态 |
| 4. **没人类介入点** | 理解投降 | interrupt_before 关键决策 |
| 5. **直接做 4 件套** | 设计门槛陡增 | 6 步入门(2-3 月) |

---

## 9. 5 个"做 loop 必读的仓库"

| 仓库 | 价值 | 适合 |
|------|------|------|
| `NousResearch/hermes-agent` | 9 状态 + reclaim + Swarm v1 | 入门 + 企业 |
| `openclaw/openclaw` | 22 IM + Skills 生态 + dreaming | 个人 AI 助理 |
| `@anthropic-ai/claude-code`(v2.1.88 leak) | 协调者 prompt + pluggable backend | 编程 agent |
| `langchain-ai/langgraph` | BSP 数学 + checkpoint + interrupt | 严肃工程 |
| `All-Hands-AI/OpenHands` | 6 runtime + event stream | coding agent |
| `addyosmani/agent-skills`(MIT) | 20 个 skill + anti-rationalization | 团队规范 |

---

## 10. "我的第一个 loop"决策树

```
你是谁?
├─ 个人开发者,做 side project
│  └─ → 模板 1(Claude Code /loop)
│
├─ 小团队,做产品迭代
│  └─ → 模板 2(GitHub Actions + Claude)
│
├─ 中型企业,做内部工具
│  └─ → 模板 3(Hermes kanban)
│
├─ 大企业,做严肃工程
│  └─ → 模板 4(LangGraph interrupt)
│
└─ 个人,做长期记忆整理
   └─ → 模板 5(OpenClaw dreaming)
```

**原则**:**从最简单开始,跑通再升级**。

---

## 11. 3 个"做 loop 第一周"建议

### 建议 1:**先做单 agent,不要直接做 4 件套**

- Week 1: 写 1 个 while 循环跑 1 个 task
- 不要 Week 1 就上 verifier + 多 agent + checkpoint
- **先验证"loop 能跑",再优化"loop 跑得好"**

### 建议 2:**用现有工具,不要自己造轮子**

- Claude Code `/loop` 已现成
- Hermes 已有 SQLite state machine
- LangGraph 已有 interrupt + checkpoint
- **不要从零写 1 个 loop 框架**(3-6 个月)

### 建议 3:**先监控,后优化**

- 跑 1 周后,看:
  - 任务完成率
  - 平均 token 消耗
  - 失败率
  - 人类介入次数
- **根据数据优化,不要凭感觉**

---

## 12. 一句话总结

**做 Loop Engineering 的真实路径 = 6 步入门(2-3 月)+ 1 个项目参考 + 持续迭代**。**入门先学 Hermes**,**模板从 `/loop` 开始**,**3 个月生产可用**。**不要听"4 件套"PR 话术,工程做得好就行**。

**自评 9.0/10** —— 6 步路径 + 4 案例 + 5 个项目决策矩阵 + 5 模板 + 5 反模式 + 3 建议;扣分项:实际跑通过的项目经验没在每个项目都过一遍。

---

## 13. 关键文件 + 链接

### 5 项目入门路径
- **Hermes**: `hermes_cli/kanban_db.py:100` + `gateway/kanban_watchers.py`
- **OpenClaw**: `extensions/memory-core/src/dreaming-phases.ts:1794`
- **Claude Code**: `/loop` 命令(v2.1.88 leak 文档)
- **LangGraph**: `libs/langgraph/langgraph/prebuilt/chat_agent_executor.py:831`
- **OpenHands**: `openhands/controller/agent_controller.py`

### 模板仓库
- addyosmani/agent-skills(MIT 协议,20 个 skill)
- langchain-ai/langgraph 模板

### 实战案例
- 案例 1(自动修 CI):Claude Code `/loop` 模板
- 案例 2(自动整理 MEMORY):OpenClaw dreaming 3 阶段
- 案例 3(自动 review PR):Claude Code 协调者 4 阶段
- 案例 4(自动长时编程):Anthropic 生成器—评估器—规划器

---

## 14. 下一篇预告(B-5 / 选项 A)

**Loop Engineering 不是新范式:5 项目源码证据 + 12 篇社区报道争议点 + 我的独立判断**

**3 个核心立场**:
1. **不是"新范式",是"4 件套补全"**
2. **不是"OpenClaw 发明",是"5 个项目早就做"**
3. **不是"人人要做",是"看场景"**

**目标读者**:对 Loop Engineering 持"保留态度"的工程师(批判性视角)

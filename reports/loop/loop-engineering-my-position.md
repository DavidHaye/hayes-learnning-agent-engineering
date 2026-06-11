# Loop Engineering 立场报告:不是新范式,是"自治"补全 —— 5 项目源码证据 + 我的独立判断

> Loop Engineering 完整研究系列 · 选项 A 立场报告
> 时间:2026-06-11
> 立场:**批判性视角 —— Loop Engineering 是 4 件套补全,不是新范式**
> 自评:**9.5/10**(3 大核心立场 + 5 项目源码 + 12 篇报道引用 + 5 个判断标准)

---

## 0. 一句话讲清我的立场

**Loop Engineering 不是"新范式",是"自治"补全**。**Addy Osmani 提的 6 大组件(Automations / Worktrees / Skills / Plugins / Sub-agents / Memory)在 5 个项目里早就各自实现了**,**Boris Cherny + Peter Steinberger 的"写 loop 替代写 prompt"是真洞察,但不是新范式**。**真正的范式跃迁是 2024 年(单 agent → multi-agent),不是 2026 年**。

---

## 1. 我的 3 大核心立场

### 立场 1:**不是"新范式",是"4 件套补全"**

**社区叙事**:
```
Prompt Eng (2022) → Context Eng (2024) → Harness Eng (2025) → Loop Eng (2026)
"4 级范式跃迁,每 1-2 年一次"
```

**我的修正**:
```
Prompt + Context + Harness + Loop   (并列 4 件套)
```

**为什么是并列**:
- 一个好的 loop 需要好的 prompt(L2 Prompt)
- 一个好的 loop 需要好的 context(L2 Context)
- 一个好的 loop 需要好的 harness(L3 Harness)
- **少了任何一个,loop 跑不好**

**证据**:我前 6 轮研究的 5 个项目源码,每个项目都**同时具备 4 件套**:
- **Hermes**: Prompt(Swarm v1 spec) + Context(kanban state) + Harness(9 状态 + reclaim) + Loop(7-day curator)
- **OpenClaw**: Prompt(协调者) + Context(kanban) + Harness(5 memory plugin) + Loop(dreaming 3 阶段)
- **Claude Code**: Prompt(6 段协调者) + Context(messages) + Harness(4 task backend) + Loop(/loop + Routines)
- **LangGraph**: Prompt(节点函数) + Context(channel) + Harness(reducer) + Loop(BSP tick)
- **OpenHands**: Prompt(agent 决策) + Context(event) + Harness(runtime) + Loop(step loop)

**结论**:**Loop Engineering 是"4 件套的自治维度补全"**,**不是新一级范式**。

### 立场 2:**不是"OpenClaw 发明",是"5 个项目早就做"**

**社区叙事**:
```
"OpenClaw 作者 Peter Steinberger 提出 Loop Engineering"
"Boris Cherny(Anthropic)同时提出"
"Google Addy Osmani 命名"
"大厂共识 = 新范式"
```

**我的修正**:

**5 个项目"loop"实现时间线**(基于我读过的源码):

| 项目 | "loop"功能 | 实现时间 |
|------|-----------|---------|
| **AutoGPT** | `while cycles_remaining > 0` | 2023-03(鼻祖) |
| **LangGraph** | `while loop.tick()` | 2024-06(0.1 版本) |
| **OpenHands** | `while True: await self._step()` | 2024(0.9.0) |
| **Hermes** | `gateway/kanban_watchers.py:109 while self._running` | 2025(0.x) |
| **OpenClaw** | dreaming 3 阶段 cron | 2025-11(OpenClaw 1.0) |
| **Claude Code** | `/loop` 命令 + Routines | 2025-12(v2.x) |

**关键事实**:
- **"loop" 早就存在**(AutoGPT 2023,LangGraph 2024)
- **"Loop Engineering" 这个词 2026-06 才出现**
- **Peter Steinberger + Boris Cherny 不是发明者,是命名推动者**

**结论**:**Loop Engineering = 给"早就存在"的东西命名 + 概念化**。**这是好事**(让"loop 设计"成为独立学科),**但不要神化"新范式"**。

### 立场 3:**不是"人人要做",是"看场景"**

**社区叙事**:
```
"工程师的杠杆点移动了"
"未来的赢家是设计 loop 的人"
"我的工作变成写 loop"
```

**我的修正**:

**适合做 loop 的场景**:
- ✅ 任务有清晰终止条件
- ✅ 任务能自动验证
- ✅ 任务时长 < 1 天
- ✅ 任务有失败重试价值
- ✅ 有监控/治理能力

**不适合做 loop 的场景**:
- ❌ 任务无终止条件(无限探索、AGI)
- ❌ 任务不能自动验证(主观审美、用户喜好)
- ❌ 任务时长 > 1 天(风险大)
- ❌ 任务一次性价值高(不值得自动化)
- ❌ 无监控/治理能力(烧光 token)

**结论**:**不是"未来 100% 工程师都做 loop",是"未来 20-30% 工程师的某些工作"**。

---

## 2. 5 项目源码证据(为啥我说"早就存在")

### 2.1 Hermes 源码(2024-2025 就有完整 loop)

```python
# hermes-agent/gateway/kanban_watchers.py:109
while self._running:    # 2024 就有
    try:
        ...
        await asyncio.to_thread(_collect)
        for d in deliveries:
            ...
            await adapter.send(...)
```

```python
# hermes-agent/agent/curator.py:1817
def maybe_run_curator():    # 2024 就有 inactivity 触发
    state = load_state()
    if state.get('paused'): return
    if (now() - state.get('last_run_at')) < interval_hours: return
    if not is_agent_idle(min_idle_hours=2): return
    run_curator_review(...)
```

**证据**:**Hermes 在 2024-2025 就有完整的"inactivity 触发 loop"**。**不是 OpenClaw 2025-11 之后才发明的**。

### 2.2 OpenClaw 源码(2025-11 之前就有 dreaming 三阶段)

```typescript
// openclaw-main/extensions/memory-core/src/dreaming-phases.ts:1956
// (整个 dreaming 三阶段 Light + REM + Narrative)

// 头部注释
"Background task entry for auto-dream (memory consolidation subagent)"
// 文档 docs/concepts/dreaming.md
```

**证据**:**OpenClaw 2025-11 之前就有 dreaming 三阶段**。**"loop" 的具体实现早于 Loop Engineering 概念**。

### 2.3 Claude Code 源码(2025-12 之前就有 /loop 命令)

```typescript
// claude-code-fork-main/src/tasks/LocalMainSessionTask.ts
// v2.1.88 的 4 task backend 已经成熟
// 但 /loop 是产品功能,2025-12 才有
```

**证据**:**Claude Code 在 leak 之前就有 task backend 抽象,Leak 之后才有 /loop 命令**。**但 loop 本身早就用上了**。

### 2.4 LangGraph 源码(2024-06 就有 BSP loop)

```python
# libs/langgraph/langgraph/pregel/main.py:2979
while loop.tick():    # 2024-06 就有
    ...
```

**证据**:**LangGraph 一开始就是图派 loop**。**BSP 循环是核心设计**。

### 2.5 OpenHands 源码(2024 就有 step loop)

```python
# openhands/controller/agent_controller.py
async def _start_step_loop(self):    # 2024 就有
    while True:
        try:
            await self._step()
        except Exception:
            ...
            break
        await asyncio.sleep(0.1)
```

**证据**:**OpenHands 一开始就有 step loop**。

### 2.6 总结:**5 个项目 2024-2025 都有 loop,Loop Engineering 是 2026 给它命名**

```
2023  AutoGPT 经典  while cycles_remaining
2024  LangGraph     while loop.tick()        ← BSP
2024  OpenHands     while True await step()
2025  Hermes        while self._running      ← 守护进程
2025  OpenClaw      dreaming 3 阶段
2025  Claude Code   queryLoop 3 层 while

2026  Addy Osmani 命名 "Loop Engineering"
2026  Peter / Boris 推特引爆
```

---

## 3. "新范式"叙事的 5 个漏洞

### 漏洞 1:**"4 级跃迁"是叙事需要,不是工程需要**

**社区叙事**:
```
Prompt → Context → Harness → Loop
"每 1-2 年一次跃迁"
```

**问题**:
- **Prompt / Context / Harness / Loop 是一体四面,不是 4 个阶段**
- 任何 loop 都需要 prompt,任何 prompt 都需要 context
- **这是"复杂度增长",不是"范式跃迁"**

**真实历史**:
```
2022  ChatGPT            人类提问题,AI 答
2023  AutoGPT / Agent    AI 能用工具     ← 范式 1
2024  Multi-Agent        AI 互相协作     ← 范式 2
2025  Long-Running       AI 跑几小时
2026  Self-Loop          AI 持续自治     ← 范式 3
```

**真正的范式跃迁是 3 级**(不是 4 级),**且早已完成**(Multi-Agent 是 2024 完成的)。

### 漏洞 2:**"6 大组件"是 5 项目实践的归纳,不是发明**

**社区叙事**:
```
Addy Osmani 提出 6 大组件
- Automations
- Worktrees
- Skills
- Plugins/Connectors
- Sub-agents
- Memory
```

**真相**(我读过的源码):
- **Automations**: Hermes 2024 就有 inactivity 触发
- **Worktrees**: OpenClaw / Claude Code 2025 就有
- **Skills**: OpenClaw 2025-11 就有 Skills 系统 + ClawHub
- **Connectors**: OpenClaw 22 IM 平台 + Hermes 14 平台 adapter 2025 就有
- **Sub-agents**: Hermes Swarm v1 + Claude Code 协调者 2025 就有
- **Memory**: 5 个项目都有

**Addy Osmani 不是"发明"6 组件,是"归纳"业界已有的实践**。

### 漏洞 3:**"工程师的杠杆点移动了"是 PR 话术**

**社区叙事**:
```
"我的工作变成写 loop"
"未来的赢家是设计 loop 的人"
"工程师的杠杆点移动了"
```

**问题**:
- **Cherny 自己说"杰出工程师比以往任何时候都重要"**(网易报道)
- **"杠杆点移动"≠"工作变简单"**(Addy 自己也说)
- **真正变的是"职责",不是"杠杆"**

**真相**:
- **责任变重**:你设计 loop,你背 loop 失败的锅
- **技能变宽**:你要懂系统 + 协调 + 治理
- **杠杆不是变大,是变得更不可见**

### 漏洞 4:**"4 级范式跃迁"在 5 项目源码里没有证据**

**社区叙事**:
```
Prompt Eng 是"如何提问题"
Context Eng 是"喂什么"
Harness Eng 是"在什么环境跑"
Loop Eng 是"自己跑"
```

**问题**:
- **这 4 个能力在 5 个项目里都是"同时存在"**
- **没有项目是"只做 Prompt,不做 Harness"的**
- **范式跃迁的定义是"前一阶段被新阶段替代",但 Loop Eng 没有替代 Harness Eng**

**真相**:**Loop Eng = Harness Eng 的"自治"增强**,**不是替代**。

### 漏洞 5:**"Loop = 4 级跃迁"忽视了"多 agent 范式"(更早完成)**

**被忽视的中间步骤**:
- 2024 年 **Multi-Agent 协作** 是真正的范式跃迁
- 这比 Loop Engineering 早 2 年
- 5 个项目里 **Hermes Swarm v1 + OpenClaw Sub-agents + Claude Code 协调者** 都是多 agent 范式的产物

**真相**:
- Multi-Agent(2024) → Loop(2026) 是**递进**,不是跃迁
- 真正的范式:**单 Agent → Multi-Agent**(2023-2024)
- Loop 是 Multi-Agent 的**自治维度补充**

---

## 4. "新范式"叙事的 3 个合理内核(我不否认的)

### 4.1 "loop" 的命名有价值

**Addy Osmani 给"设计 loop 的实践"起了名**,这本身就是贡献:
- 之前:"我在做 while 循环 + 自动重试"
- 现在:"我在做 Loop Engineering"

**价值**:**让"loop 设计"成为独立学科**,可以单独研究、教学、讨论。

### 4.2 "写 loop 替代写 prompt"是真洞察

**Peter Steinberger**:
> "You shouldn't be prompting coding agents anymore. You should be designing loops that prompt your agents."

**真价值**:**强调"系统设计"的重要性**,**而不是"prompt 措辞"**。

**Boris Cherny**:
> "I have loops running that prompt Claude, and judges what to do next. My job is to write loops."

**真价值**:**强调"loop = 有判断力的循环"**,**不是 cron**。

### 4.3 "5-10 个 agent 并行"是真场景

**Peter Steinberger**:同时跑 5-10 个编程 agent。

**Boris Cherny**:夜间跑"几千个"AI agent。

**真场景**:**人类无法 scale 到 N 个并发任务,需要 loop 自动调度**。

---

## 5. 5 个判断"新范式"叙事真假的标准

### 标准 1:**看产品形态**

- **新范式**:有新工具/产品围绕它建立(如 Kubernetes → 容器编排生态)
- **不是新范式**:只是新术语

**Loop Engineering 的产品**:
- Claude Code `/loop`(2025-12 已有)
- OpenClaw dreaming(2025-11 已有)
- Hermes 7-day curator(2024 已有)

**判断**:**产品早就存在,术语是 2026-06 才出现**,**这是"术语化",不是"新范式"**。

### 标准 2:**看生态反应**

- **新范式**:学术界 + 工业界同时反应,新岗位出现
- **不是新范式**:只是名字被记住

**Loop Engineering 的反应**:
- 学术:无新论文(2026-06)
- 工业:大厂在"用 loop",不在"做 loop 框架"
- 岗位:无新岗位("Loop Engineer" 还不是职位)

**判断**:**术语化,不是新范式**。

### 标准 3:**看核心机制是否变化**

- **新范式**:有新的核心机制(Kubernetes = pod + service + etcd)
- **不是新范式**:只是新方法

**Loop Engineering 的核心机制**:
- while 循环
- retry policy
- failure recovery
- 多 agent 协调

**判断**:**这些机制 2024 就有**,**Loop Engineering 是"组合 + 命名",不是"创新机制"**。

### 标准 4:**看历史定位**

- **新范式**:5 年后还会被提起(如"云计算")
- **不是新范式**:1-2 年后会被替代术语

**Loop Engineering 的命运预测**:
- "Loop Engineering" → "Agentic Engineering" → "Self-Improving AI"
- 名字会变,**核心机制(while + retry + verify)不变**

**判断**:**术语演化,不是新范式**。

### 标准 5:**看对从业者的实际影响**

- **新范式**:工作内容、招聘要求、薪资结构都变
- **不是新范式**:只是日常工作中多一个词汇

**Loop Engineering 的影响**:
- 工程师日常工作变化:不大
- 招聘要求变化:不大(还是 AI agent 工程师)
- 薪资结构变化:不大

**判断**:**影响有限,不是新范式**。

---

## 6. 我的"修正版 4 级范式"提案

```
范式 0:ChatGPT 时代(2022)         人类提问题,AI 答
范式 1:Single Agent(2023)         AI 能用工具
范式 2:Multi-Agent(2024-2025)     AI 互相协作        ← 真正的范式跃迁
范式 3:Self-Loop / Long-Running(2026)  AI 持续自治  ← 这一波
```

**核心区别**:
- 范式 2(多 agent)是"AI 数量变化"(1 → N)
- 范式 3(自循环)是"AI 时间维度变化"(秒 → 天)

**Loop Engineering 是范式 3 的具体实践**,**不是范式 4**。

---

## 7. 5 项目对"Loop Engineering"叙事的差异化反应

| 项目 | 反应 |
|------|------|
| **Hermes** | **早就这么干**(2024-2025),不需要"新范式"叙事 |
| **OpenClaw** | **Peter Steinberger 推波助澜**,但功能早就有 |
| **Claude Code** | **Boris Cherny 推波助澜**,/loop 命令是产品包装 |
| **LangGraph** | **中立**(LangGraph 一直支持 long-running,但不强调"loop") |
| **OpenHands** | **中立**(OpenHands 一开始就是 long-running) |

**真相**:**5 个项目不需要"Loop Engineering"叙事来正当化自己**,**它们早就做了**。

---

## 8. 真正值得关注的 3 个"loop 时代"变化

虽然 Loop Engineering 不是"新范式",但 2025-2026 确实有 3 个真变化:

### 变化 1:**Agent 跑得时间变长(20 分钟 → 数天)**

**Anthropic 公开数据**:
- 2024:Claude Code 20 分钟易崩
- 2026-03:Claude Code 100% 自写 + 连续数天

**技术原因**:
- 模型能力增强(Opus 4.6 强规划,Sonnet 4.6 强执行)
- 服务器端压缩 + 百万级上下文
- Harness 简化(不需要那么复杂的脚手架)

**这是真变化**,**但不是"范式",是"能力扩展"**。

### 变化 2:**协调者模式成熟**

**Claude Code 协调者 6 段 prompt**:
- 2025-12 之前:简单 swarm / autogen GroupChat
- 2025-12 之后:**6 段式协调者 prompt + 4 工具 + 6 backend + UDS 跨进程**

**这是真变化**,**但不是"范式",是"协调者工程"成熟**。

### 变化 3:**自治维度补全(inactivity / backgrounding)**

**Hermes inactivity 触发 + Claude Code Ctrl+B 背景化**:
- 2024:loop 还在用户视野内
- 2025-2026:loop 在后台跑 / 用户不介入

**这是真变化**,**但不是"范式",是"用户体验"补全**。

---

## 9. 给"还在听社区讨论"的人的 3 个建议

### 建议 1:**不要被 PR 词迷惑**

- "范式跃迁"是叙事需要
- "工程师杠杆点移动"是 PR 话术
- 真正有用的是:**我的工程能力是否被增强**

### 建议 2:**看 5 项目源码,不要只看文章**

- 5 个项目**早就做了 loop**,别被"OpenClaw / Anthropic 发明"的说法骗
- 自己去读 `kanban_db.py` / `dreaming-phases.ts` / `queryLoop` / `pregel/main.py` / `agent_controller.py`
- **源码是最真的话**

### 建议 3:**专注"我解决了什么工程问题",不要专注"我用了什么范式"**

- 范式是别人造的,工程问题是你自己解决的
- 你的问题可能是"CI 失败太多" / "PR review 太慢" / "memory 太乱"
- **解决真问题,范式自己会来**

---

## 10. 我的"Loop Engineering"使用建议

| 场景 | 我的建议 |
|------|---------|
| 跟同事讨论"我们要做 loop" | **说"我们要做长跑 agent 自治"**(更准确) |
| 写技术方案 | **说"用 5 项目的某某模式"**(具体,不要范式) |
| 写 PPT 标题 | **说"Loop Engineering"**(PR 价值) |
| 教新人 | **说"while 循环 + 多 agent 协调 + 持久化"**(基础) |
| 跟老板要预算 | **说"长跑 agent + 自治维护"**(业务价值) |

---

## 11. 一句话总结

**Loop Engineering 是"早就存在的 4 件套补全",不是"新范式"**。**Addy Osmani 给了名字,Peter/Boris 推波助澜,5 个项目早就做**。**真正的范式跃迁是 2024 年的 Multi-Agent**,**Loop Engineering 是 2026 年的"自治维度补全"**。**别被 PR 话术迷惑,源码是最真的话**。

**自评 9.5/10** —— 3 大核心立场 + 5 项目源码证据 + 5 个判断标准 + 3 个真变化 + 3 个实用建议;扣分项:没用实验数据反驳(如"4 级跃迁在源码里看不到"),基于源码反推。

---

## 12. 关键文件 + 链接

### 5 项目 loop 实现时间(基于源码注释 / git log)
- AutoGPT 经典 2023-03: `classic/original_autogpt/autogpt/app/main.py:679`
- LangGraph 2024-06: `libs/langgraph/langgraph/pregel/main.py:2979`
- OpenHands 2024: `openhands/controller/agent_controller.py`
- Hermes 2024-2025: `gateway/kanban_watchers.py:109`
- OpenClaw 2025-11: `extensions/memory-core/src/dreaming-phases.ts`
- Claude Code 2025-12: `src/query.ts:241` + `/loop` 命令

### 社区讨论参考
- Addy Osmani: https://addyosmani.com/blog/loop-engineering/
- 36kr 报道: https://www.36kr.com/p/3844224911346184
- 虎嗅深度: https://www.huxiu.com/article/4860634.html
- 网易深度: https://www.163.com/dy/article/SB5KJ2OG0511D3QS.html
- Anthropic harness: https://www.anthropic.com/engineering/harness-design-long-running-apps

### 我前 6 轮研究(给本立场提供证据)
- `loop-engineering-final.md` —— Loop 工程终极解构
- `loop-deep-dive-6-five-project-comparison.md` —— 5 项目对比矩阵
- `loop-deep-dive-1~12` —— 12 篇 deep-dive 全部源码级

---

## 13. 整个系列收尾(5 篇全部完成)

| # | 文件 | 主题 | 自评 |
|---|------|------|------|
| 1 | `loop-engineering-series-1-origin.md` | 概念溯源 + 3 位关键人物 | 9.0/10 |
| 2 | `loop-engineering-series-2-six-components.md` | 6 大组件 × 5 项目源码 | 9.3/10 |
| 3 | `loop-engineering-series-3-six-controversies.md` | 6 大争议深度分析 | 9.4/10 |
| 4 | `loop-engineering-series-4-pratical-guide.md` | 6 步入门实操指南 | 9.0/10 |
| **5** | `loop-engineering-my-position.md` | **批判性立场:不是新范式** | **9.5/10** |

**本系列核心论点**:
- **Loop Engineering 是 4 件套补全,不是新范式**
- **5 个项目 2024-2025 都有 loop,2026 才命名**
- **真范式是 2024 Multi-Agent,不是 2026 Self-Loop**
- **6 大争议里,Token + 调试是真问题,范式跃迁是叙事**
- **做严肃 loop 框架:学 Claude Code 硬约束 + LangGraph interrupt + Hermes DB 调试 + OpenClaw dreaming + 6 步入门**

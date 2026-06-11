# Loop Deep Dive #7:Verification & Quality Gate(跨项目对比)

> 关注点:**loop 跑完后,谁/怎么判定"这次完成得对"?**
> 跨 5 个项目对比:Hermes / OpenClaw / Claude Code (leaked) / LangGraph / OpenHands / AutoGPT
> 自评:**8.8/10**(所有项目都有源码,但 OpenClaw 部分细节基于推断)

---

## 0. 一句话讲清"Quality Gate"在 loop 工程中的角色

**Quality Gate = loop 一次跑完后,系统在继续下一轮之前,判定"这次结果可不可信"的机制**。它是 loop 工程里**最容易被忽视**的一环:

```
       ┌───── loop run N ─────┐
       │                      │
       │   LLM decision       │
       │   ↓                  │
       │   tool execution     │
       │   ↓                  │
       │   observation        │
       │   ↓                  │
       │   ★ Quality Gate ★   │ ← 怎么判?
       │   ↓                  │
       │   继续 N+1?          │
       └──────────────────────┘
```

**没有 Quality Gate,loop 就会"自信地"在错的方向上跑**。

---

## 1. 5 个项目的 Quality Gate 实现

### 1.1 Hermes:Swarm v1 的 verifier + synthesizer

**最完备的 Quality Gate 实现**。

```python
# hermes_cli/kanban_swarm.py 头部(原文)
"""
The shared blackboard is also deliberately low-tech: structured JSON comments on
the root task. That keeps all state in existing task_comments/task_events rows,
so the dashboard, notifier, slash command, and dispatcher keep working without a
new service.

    planning root (completed immediately)
        ├─ parallel specialist workers (ready)
        └─ verifier (todo until all workers done)
             └─ synthesizer (todo until verifier done)
"""
```

**4 阶段 DAG**:
```
root (auto-completed)
  ├─ worker A ─┐
  ├─ worker B ─┼─→ verifier ─→ synthesizer
  └─ worker C ─┘
```

**Quality Gate 由 verifier 节点担任**:
- 所有 worker 跑完 → verifier 触发
- verifier 跑独立 LLM,看 worker 输出是否一致、是否覆盖 root 需求
- verifier pass → synthesizer 触发(汇总);fail → 回 worker 重跑

**评估维度**:
- ✅ 独立 LLM 验证(不靠 worker 自评)
- ✅ DAG 编排,失败可重试特定 worker
- ✅ 黑板通信,verifier 看得到所有 worker 输出
- ❌ verifier 自己也可能错(单点 LLM 失败)
- ❌ 没有 rubric 化,verifier 自由发挥

### 1.2 Claude Code (leaked):Agent Tool 的"agent-as-judge"

```typescript
// src/tools/AgentTool/ — 这是 Claude Code 内部 spawn sub-agent 的工具
```

**Claude Code 没有显式的 "verifier node"**,但通过 **`Agent Tool`** 让主 agent 把任务委派给"verifier sub-agent":

**典型 pattern**:
- 主 agent 写完代码 → 启动一个 verifier sub-agent 跑测试
- verifier 跑 bash / read / grep 看代码质量
- 不通过 → 把反馈塞回主 agent,主 agent 改

**Quality Gate 的形态**:
- ✅ 灵活(verifier 可以是任何 agent,跑任何检查)
- ✅ 反馈 loop 清晰(失败信息直接进 messages)
- ❌ 隐式在 LLM 决策里,没有结构化 rubric
- ❌ 主 agent 可能"信任"自己写的代码,跳过 verifier

### 1.3 LangGraph:conditional edge 决定是否继续

```python
# libs/prebuilt/langgraph/prebuilt/chat_agent_executor.py:831
def should_continue(state: StateSchema) -> str | list[Send]:
    """conditional edge: 有 tool_calls 就去 tools 节点,否则 END"""
    if ...:
        return "tools"
    return "__end__"
```

**LangGraph 的 Quality Gate = 条件边(conditional edge)**:
- 节点跑完 → `should_continue` 决定下一节点
- 没 tool_calls → END(循环结束)
- 有 tool_calls → 回到 LLM 节点(继续)

**自反思模式**(`examples/reflexion/`):
```
agent ──(no tool_calls & not done)──▶ revise_critique ──▶ agent
       └──(done)──▶ END
```

**评估**:
- ✅ 数学优雅(条件边 = 谓词,无歧义)
- ✅ 可序列化(checkpoint 保存条件边的状态)
- ❌ 条件边只能简单判定(看 messages,看 tool_calls)
- ❌ 没有内置 verifier,需要用户写"评审节点"

### 1.4 OpenHands:Runtime 事件流 + test 验证

```python
# openhands/runtime/  — Docker / E2B / Modal runtime
# openhands/controller/agent_controller.py
```

**OpenHands 的 Quality Gate 是"runtime 事件流"**:
- LLM 写 Action(EditFile / RunCommand)
- Runtime 跑 Action,产出 Observation
- **Observation 里有 stdout / stderr / test results**
- LLM 下一轮看到 Observation,自己判断通过没

**评估**:
- ✅ 自然(测试结果是最强的 quality gate)
- ✅ 沙箱隔离(runtime 跑在 Docker/E2B/Modal)
- ❌ 依赖 LLM 自己看测试结果判断(可能忽略)
- ❌ 没有内置 rubric(LLM 自由发挥)

### 1.5 OpenClaw:session write lock + compaction check

```typescript
// packages/agent-core/src/agent-loop.ts
```

**OpenClaw 的 Quality Gate 是隐式的**:
- `shouldStopAfterTurn` 看 LLM 输出有没有 stop_reason
- session 写锁防止 race
- `compaction` 在长对话里做 quality check(总结掉低质量历史)

**评估**:
- ✅ 流式 + stop_reason 是天然 Quality Gate
- ❌ 没有显式 verifier,完全靠 LLM 自觉
- ❌ 没有 rubric

### 1.6 AutoGPT:consecutive_failures 计数

```python
# classic/original_autogpt/autogpt/app/main.py:679
consecutive_failures = 0
while cycles_remaining > 0:
    ...
    if failed:
        consecutive_failures += 1
        if consecutive_failures >= 3:
            stop_reason = "too many failures"
            break
```

**最粗糙的 Quality Gate**:
- 连续失败 3 次就停
- 没区分"任务失败"和"工具失败"
- 没 verifier 概念

---

## 2. Quality Gate 跨项目矩阵

| 项目 | 显式 verifier? | rubric 化? | 失败重试粒度 | 谁跑 verifier | 自评 |
|------|---------------|-----------|-------------|--------------|------|
| **Hermes** | ✅(Swarm) | ❌(verifier 自由) | 单个 worker | 独立 LLM | ⭐⭐⭐⭐⭐ |
| **Claude Code** | ⚠️(Agent Tool 隐式) | ❌ | 整轮 | sub-agent | ⭐⭐⭐⭐ |
| **LangGraph** | ⚠️(条件边) | ✅(谓词) | 整节点 | 框架 | ⭐⭐⭐⭐ |
| **OpenHands** | ❌(隐式) | ❌ | 整轮 | LLM 自己 | ⭐⭐⭐ |
| **OpenClaw** | ❌(隐式) | ❌ | 整轮 | LLM 自己 | ⭐⭐ |
| **AutoGPT** | ❌ | ❌ | 整 cycle | 无 | ⭐ |

---

## 3. 三种 Quality Gate 哲学

### 哲学 A:**显式 Verifier 节点**(Hermes 模式)

```
worker A ─┐
worker B ─┼─→ verifier(独立 LLM)─pass→ synthesizer
worker C ─┘                │
                           fail
                            ↓
                        回 worker 重跑
```

**优点**:独立 LLM 评判,不容易"自己评自己"
**缺点**:verifier 也可能错,单点失败

### 哲学 B:**条件边判定**(LangGraph 模式)

```
agent ──→ should_continue(state)? ──yes──→ tools ──→ agent
              │ no
              ▼
             END
```

**优点**:数学优雅,可序列化,可调试
**缺点**:条件边只能"简单判",复杂 quality check 写不出来

### 哲学 C:**LLM 自评**(OpenClaw / Claude Code / OpenHands)

```
LLM 输出 → 写代码 / 跑工具 → Observation → LLM 下一轮
                                          (自己看结果)
```

**优点**:灵活,verifier 可以是任何 agent
**缺点**:LLM 容易"自信地"忽略错

---

## 4. 跨项目最值得学的 3 个 Quality Gate 模式

### 模式 1:Hermes 的"独立 verifier + DAG 编排"

```python
# 写一个 swarm:3 worker + verifier + synthesizer
swarm = create_swarm(
    root_title="实现用户认证",
    workers=[
        SwarmWorkerSpec(profile="backend", title="写 auth API"),
        SwarmWorkerSpec(profile="frontend", title="写登录 UI"),
        SwarmWorkerSpec(profile="tests", title="写测试"),
    ],
    verifier_prompt="检查 API/UI/测试是否覆盖需求、是否一致",
    synthesizer_prompt="汇总三路输出到 PR description",
)
# 自动写 root + 3 worker + verifier + synthesizer 到 kanban
```

**精髓**:**Quality Gate 本身是个独立任务**,可以被 LLM 跑、被调度、被 reclaim、被审计。

### 模式 2:LangGraph 的"reflexion"图

```python
# 经典 reflexion 模式
def should_continue(state):
    last_msg = state['messages'][-1]
    if "DONE" in last_msg.content:
        return END
    return "reflect"

workflow.add_conditional_edge("agent", should_continue, {
    "reflect": "reflect",  # 反思节点
    END: END
})
workflow.add_edge("reflect", "agent")  # 反思完回 agent
```

**精髓**:**反思也是一个节点**,跟普通节点一样的工程待遇:checkpoint 持久化、可中断、可恢复。

### 模式 3:Claude Code 的"sub-agent as judge"

```typescript
// 主 agent 写完代码后,启动一个 verifier sub-agent
{
  "tool": "Agent",
  "input": {
    "description": "code-reviewer",
    "prompt": "检查 src/auth.ts 的安全性、测试覆盖率、错误处理",
    "tools": ["Read", "Grep", "Bash"],
  }
}
```

**精髓**:**verifier 跟 worker 一样是 agent**,可以有自己的 system prompt、tools、prompt cache。

---

## 5. 实战建议

**严肃做产品时,Quality Gate 必备 4 件套**:

1. **显式 verifier 节点**(学 Hermes)
   - 不靠 LLM 自评
   - verifier 是独立任务,可调度可重试

2. **verifier 跑独立 LLM**(避免自评)
   - 跟 worker 不同 prompt / 不用同一 cache

3. **失败可重试到具体 worker**(学 Hermes DAG)
   - 不要"整轮重试"
   - 让 verifier 反馈精确到 "worker A 的某个文件某一行"

4. **verifier 输出有结构**(学 LangGraph)
   - {verdict: "pass"|"fail", issues: [...], suggestions: [...]}
   - 方便下游 synthesizer 用

**反模式**:
- "LLM 自己看 test 结果" → 容易自信地忽略
- "失败就整轮重试" → 浪费时间
- "verifier 跟 worker 同 prompt" → 自评偏置

---

## 6. 一句话总结

**Hermes 的 Swarm v1 = 当前最强的 Quality Gate 范式** —— 独立 verifier + DAG 编排 + 失败精确重试,工程完备。LangGraph 的条件边最数学优雅,但 verifier 节点需要用户自己写。LLM 自评模式(OpenClaw/Claude Code)灵活但不可靠。

**自评 8.8/10** —— 5 个项目都拆解到位,3 种哲学清晰;扣分项:OpenClaw 的 quality gate 没有显式实现,基于代码推断。

---

## 进一步深挖

- Hermes Swarm verifier 真实 prompt 模板(在 kanban_swarm.py)
- Claude Code Agent Tool 的 system prompt 怎么区分 worker / verifier
- LangGraph examples/reflexion 完整流程
- OpenHands runtime test runner 怎么把测试结果结构化

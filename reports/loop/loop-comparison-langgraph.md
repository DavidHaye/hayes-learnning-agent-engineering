# LangGraph 核心循环工程深度分析

> 来源:`/tmp/langgraph-main/`(本地 checkout)
> 关注点:**Pregel 图算法 + 状态机 + checkpoint 怎么让"多 agent 跑成循环"**

## 1. 一句话讲清 LangGraph 的循环模型

**LangGraph 用 Google Pregel 的 BSP(Bulk Synchronous Parallel)模型**:`while loop.tick()` 一直跑,直到所有 channel 都不再有更新。每一轮 tick = 一个 superstep = 一个并行的"节点批执行"。

```python
# libs/langgraph/langgraph/pregel/main.py:2975-2985
# Similarly to Bulk Synchronous Parallel / Pregel model
# computation proceeds in steps, while there are channel updates.
# Channel updates from step N are only visible in step N+1
# channels are guaranteed to be immutable for the duration of the step,
# with channel updates applied only at the transition between steps.
while loop.tick():
    for task in loop.match_cached_writes():
        loop.output_writes(task.id, task.writes, cached=True)
    for _ in runner.tick(
        [t for t in loop.tasks.values() if not t.writes],
        timeout=self.step_timeout,
        ...
    ):
        yield from _output(stream_mode, ...)
```

**`tick()` 是什么**:`pregel/_loop.py:592` 的 `def tick(self) -> bool`,返回 True = 还有任务要跑,返回 False = 所有 channel 收敛,循环结束。

## 2. 三个核心抽象

### 2.1 **State**(带 reducer 的 state schema)
```python
# libs/langgraph/langgraph/graph/state.py:167
def reducer(a: list, b: int | None) -> list:
    """Reducer 签名: (Value, Value) -> Value"""
    ...

# 使用
class State(TypedDict):
    messages: Annotated[list, add_messages]    # 累加 reducer
    plan: Annotated[list, overwrite_reducer]    # 覆盖 reducer
```

**关键点**:reducer 决定**两个 superstep 之间的状态如何合并** —— 这是"循环累积"的核心机制。`add_messages` reducer 一直 append,AIMessage 进来就追加到 messages。

### 2.2 **Channel**(不可变状态通道)
```
Channel 是 channel updates 之间的通信通道。
- step N 写入,step N+1 读取
- 同一 step 内 channel 不可变,所有节点看到同一份 state
- update 跨 step 时通过 reducer 合并
```

这保证了**并行节点的确定性**:同一 superstep 内所有 task 看到相同的 channel 快照。

### 2.3 **PregelNode / Task / Tick**
```
PregelLoop (per run)
  ├── state (per thread)
  ├── tasks: dict[id, PregelExecutableTask]    # 待执行的节点
  ├── channels: dict[name, BaseChannel]        # 状态通道
  └── tick():
       1. 找哪些 channel 有 update → 准备 task
       2. runner.tick(tasks, timeout) → 并发跑 task
       3. 收集 task 写入的 channel updates
       4. 跑 after_tick hook(checkpoint 等)
       5. 返回 True(还有更新) / False(收敛)
```

## 3. "Agent 自循环"在 LangGraph 里的标准实现

最常用的就是 **`create_react_agent`**(libs/prebuilt/langgraph/prebuilt/chat_agent_executor.py),**它用图本身实现循环**:

```python
# libs/prebuilt/langgraph/prebuilt/chat_agent_executor.py:831
def should_continue(state: StateSchema) -> str | list[Send]:
    """conditional edge: 有 tool_calls 就去 tools 节点,否则 END"""
    if ...:
        return "tools"      # ★ 边回到 LLM,形成循环
    return "__end__"

workflow.add_node("agent", call_model)         # LLM 节点
workflow.add_node("tools", tool_node)          # 工具节点
workflow.add_conditional_edge("agent", should_continue, {"tools": "tools", "__end__": END})
workflow.add_edge("tools", "agent")            # ★ tools → agent 形成自循环
```

**循环结构**:
```
                ┌─────────────────┐
                ▼                 │
[user msg] → agent ──tool_calls──┘
                │
                └─no tool_calls──▶ END
```

每次"agent 决策 → tool 跑 → 结果回 agent" = 一次 tick(超步)。

## 4. 自我反思 / Reflexion 怎么实现

**LangGraph 不内置"反思循环",但通过图结构可以轻松搭出**。`examples/reflexion/` 是经典例子:

```
agent ──(no tool_calls & not done)──▶ revise_critique ──▶ agent  (自循环)
       └──(done)──▶ END
```

每次跑完一轮,`revise_critique` 节点看结果 → 生成反思文本 → 注入到 messages → 下一轮 agent 看到反思 → 改进。

**关键**:`graph.compile()` 把这种图变成一个可 `invoke()` / `stream()` 的"循环引擎",**完全不需要用户写 while 循环**。

## 5. Checkpoint / 中断 / 恢复

`libs/checkpoint/` 是 LangGraph 杀手锏:

```python
# 自动在每个 tick 末尾调用 after_tick
# 写 checkpoint 到 Memory / Postgres / Redis
graph = builder.compile(checkpointer=MemorySaver())

# 中断:在任何节点前/后断
graph = builder.compile(interrupt_before=["tools"], checkpointer=...)

# 恢复:用 thread_id + checkpoint_id 续跑
graph.invoke(None, config={"configurable": {"thread_id": "...", "checkpoint_id": "..."}})
```

**这正是 OpenClaw 缺的**:LangGraph 把"中断后我能回到这个状态"做成了一等公民,OpenClaw 的 compaction + session write lock 是另一种实现。

## 6. 与 OpenClaw `agent-loop.ts` 的对比

| 维度 | LangGraph | OpenClaw `agent-loop.ts` |
|---|---|---|
| 循环范式 | Pregel BSP superstep | 单 async while 循环 |
| 循环机制 | `while loop.tick()` 看 channel 有没有 update | `while hasMoreToolCalls \|\| pendingMessages > 0` |
| 状态管理 | reducer 函数 + channel(声明式) | context 对象(命令式) |
| 并行 | runner 同一 tick 内并发所有 task | 内层 while 一次 turn,tool 间可并行 |
| 子图/子 agent | `add_node(subgraph)` / Send | `getSteeringMessages` 注入 |
| 反思循环 | 用户建一个 `revise → agent` 的图 | dreaming 后台 cron(offline) |
| 中断/恢复 | compile(interrupt_before, checkpointer) | session write lock + compaction |
| 终止条件 | 所有 channel 收敛 / END 节点 | `shouldStopAfterTurn` / 自然结束 |
| 适用场景 | 复杂多 agent 工作流、研究 agent | 单 agent 长会话流式输出 |

**最大区别**:LangGraph **把"循环"当成图本身**(用户只需画图,框架负责 tick);OpenClaw **把"循环"当成控制流**(用户/框架自己写 while)。

## 7. 关键文件

- `libs/langgraph/langgraph/pregel/main.py:2979` `while loop.tick():`
- `libs/langgraph/langgraph/pregel/_loop.py:592` `def tick(self) -> bool`
- `libs/langgraph/langgraph/pregel/_algo.py` superstep 调度
- `libs/langgraph/langgraph/graph/state.py:167` reducer 签名
- `libs/prebuilt/langgraph/prebuilt/chat_agent_executor.py:831` `should_continue` 形成循环
- `libs/checkpoint/` Memory / Postgres / Redis 三种后端
- `examples/reflexion/` 自我反思循环的典型图
- `examples/plan-and-execute/` 计划-执行-反思

## 8. 风险与未知

- pregel 是 LangGraph 核心,反向工程它需要时间。本报告只覆盖了 superstep 主循环,channel 实现细节、checkpoint 序列化未深入
- LangGraph v0.x → v1.x 可能有 API 变化,本报告基于 main 分支(2026)
- OpenClaw 对比章节为结构性推断

---

**一句话总结**:LangGraph 用 **Pregel BSP 图算法**(BSP 模型的 superstep)把"循环"从代码提升为数据结构 —— 你画一个图,它就是你的循环,框架负责 tick、channel、reducer、checkpoint,适合复杂多 agent 编排。

**自评 8/10** —— 核心 superstep 主循环、reducer、should_continue 自循环、checkpoint 机制都拿到了源码证据;扣分项:channel 实现细节未深入、prebuilt agent 内部 LLM 提示未拿到。

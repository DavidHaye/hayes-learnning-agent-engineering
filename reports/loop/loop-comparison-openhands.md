# OpenHands 核心循环工程深度分析

> 来源:`/tmp/OpenHands-main/`(本地 checkout)+ `https://raw.githubusercontent.com/All-Hands-AI/OpenHands/0.9.0/...` 远程拉源码对照
> 关注点:**AI agent 写代码 → 在 sandbox 跑测试 → 看结果 → 改** 的循环怎么被工程化

---

> ⚠️ **V1 重构警告(2026-06-11)**
>
> **本报告基于 OpenHands 0.9.0 旧版**(`openhands/controller/agent_controller.py`)。
>
> **当前源码已 V1 完全重构**:
> - 旧的 `controller/agent_controller.py`、`runtime/`、`event_stream/` **已不存在**
> - 新的 V1 架构在 `openhands/app_server/` 下,包括:
>   - `app_server/sandbox/` (Docker / Process / Remote 3 sandbox + 5 态)
>   - `app_server/app_conversation/` (10 文件 + 9 trigger + 15 REST 路由)
>   - `app_server/event_callback/` (8 文件 + EventCallbackProcessor ABC)
>   - `app_lifespan/alembic/versions/` (5 个 SQL 迁移)
>
> **请改读最新 V1 报告**:
> - `loop-deep-dive-13-openhands-v1.md` — OpenHands V1 loop 架构(2026-06-11)
> - `harness-deep-dive-5-openhands.md` — OpenHands V1 harness(SandboxService ABC)
> - `context-deep-dive-5-openhands.md` — OpenHands V1 context(9 trigger + 4 态)
>
> **历史价值保留**:本报告对理解 0.9.0 旧版的 loop 仍有参考价值(对比 V1 演化)。


## 1. 主循环源码核心(必须)

OpenHands 的"自循环"由 **`AgentController`** 驱动,位于 `openhands/controller/agent_controller.py`。最核心的循环是 **`_start_step_step_loop()`** —— 一个 `while True` 异步循环,每轮调用一次 `_step()`,然后 sleep 100ms:

```python
# openhands/controller/agent_controller.py
async def _start_step_loop(self):
    """The main loop for the agent's step-by-step execution."""
    logger.info(f'[Agent Controller {self.id}] Starting step loop...')
    while True:
        try:
            await self._step()
        except asyncio.CancelledError:
            logger.info('AgentController task was cancelled')
            break
        except Exception as e:
            await report_error(...)
            await set_agent_state_to(AgentState.ERROR)
            break
        await asyncio.sleep(0.1)   # 让出事件循环
```

而单步 **`_step()`** 才是真正干活的 —— 调度 LLM、收 Action、再分发出去:

```python
async def _step(self) -> None:
    if self.get_agent_state() != AgentState.RUNNING:
        await asyncio.sleep(1); return       # 状态不是 RUNNING 就空转
    if self._pending_action:                  # 等上次 Observation 回来
        await asyncio.sleep(1); return
    if self.delegate is not None:             # ★ 优先驱动子 agent
        await self.delegate._step()
        return
    if self.state.iteration >= self.state.max_iterations:  # ★ 硬上限
        await self.set_agent_state_to(AgentState.ERROR)
        return
    self.update_state_before_step()
    action: Action = self.agent.step(self.state)   # ★ LLM 决策
    if action.runnable:
        self.event_stream.add_event(action, EventSource.AGENT)
    if self._is_stuck():                            # ★ 卡死检测
        await self.set_agent_state_to(AgentState.ERROR)
```

## 2. "写-跑-改" 闭环

闭环由 **三个角色 + EventStream pub/sub** 协作完成:

| 角色 | 订阅 | 产出 | 消费 |
|---|---|---|---|
| `AgentController` | `AGENT_CONTROLLER` | 投 `Action` | 收 `Observation` 塞回 `state.history` |
| `Runtime`(sandbox) | `RUNTIME` | 收 `Action` → 在 sandbox 跑 → 投 `CmdOutputObservation` | — |
| `LLM`(`agent.step`) | 同步调用 | `Action` 决策 | `state.history` |

**枢纽**:`EventStream.add_event()` —— 写入磁盘 + 递增 `_cur_id` + `asyncio.create_task(callback)` 通知所有订阅者。

```
LLM 决策 ─Action─▶ event_stream ─▶ Runtime 订阅者 ─▶ 在 sandbox 跑
                          ▲                              │
                          └──── Observation ←────────────┘
                                (stdout/退出码)
                          │
                          └──▶ Controller 下一轮 _step() 再喂给 LLM
```

**终止信号**:LLM 输出 `AgentFinishAction` → 状态切到 `FINISHED` → `_step()` 顶部 `if state != RUNNING: return` 让循环空转退出。

## 3. 防跑死 / 防卡死的三层防护

### 3.1 硬上限:迭代数 + 成本
- `State.max_iterations`(默认 100)
- `max_budget_per_task`(美元)
- 命中 → `traffic_control_state = THROTTLING` → ERROR(CLI)/ PAUSED(GUI)

### 3.2 StuckDetector 四模式卡死识别
`controller/stuck.py` 的 `_is_stuck()` 在每次 `_step` 末尾触发,识别 4 种死循环:

```python
# 场景1:连续 4 步 Action+Observation 完全相同
# 场景2:连续 4 个相同 Action 都拿到 ErrorObservation
# 场景3:连续 3 条 MessageAction 文本完全一致(agent 自言自语)
# 场景4:最近 6 步呈 A-B-A-B-A-B 严格交替
```

### 3.3 空转保护
- `_step()` 顶部的 `if state != RUNNING: await asyncio.sleep(1); return`
- `_pending_action` 未完成时 `await asyncio.sleep(1)`
- 避免空跑烧 token

## 4. 与 OpenClaw `agent-loop.ts` 的结构区别

| 维度 | OpenHands | OpenClaw `agent-loop.ts` |
|---|---|---|
| 并发模型 | `asyncio` + 多订阅者 EventStream | 单 async function + 顺序 await |
| 状态机 | 8 个 AgentState 显式枚举 + TrafficControlState | 三态 running/done/error(无持久化) |
| 多 agent | `AgentDelegateAction` 显式 spawn 嵌套 controller | `getSteeringMessages` + follow-up 队列 |
| 沙箱 | Runtime 做成 EventStream 订阅者,4 种 backend | config.beforeToolCall / afterToolCall hook |
| 卡死检测 | StuckDetector 4 模式 + 迭代上限 + 状态机 | `shouldStopAfterTurn` + 外部 `max_iterations` |
| 终止 | `AgentFinishAction` 显式 LLM 决策 | `config.shouldStopAfterTurn` / 自然结束 |
| 可中断 | `set_agent_state_to(PAUSED)` + checkpoint | `AbortSignal` + session write lock |

**最大区别**:OpenHands 是**事件驱动 + 多 agent 委托树**;OpenClaw 是**单 async 控制器 + 队列注入**。前者更适合 SWE 场景,后者更适合长会话流式输出。

## 5. 关键文件(行号基于 v0.9.0 tag)

- `agent_controller.py`:`_start_step_loop` / `_step` / `on_event`
- `agent.py`:`@abstractmethod def step(self, state) -> Action` + Agent 注册表
- `stuck.py`:`StuckDetector._is_stuck_repeating_action_observation/error` / `_is_stuck_monologue`
- `events/stream.py`:`EventStream.add_event` 的 `asyncio.create_task(callback)` 广播
- `runtime/base.py`:`on_event` → `run_action` → `getattr(self, action_type)(action)` 反射
- `state.py`:`iteration` / `max_iterations` / `metrics.accumulated_cost` / `delegate_level`
- `events/action/agent.py`:`AgentFinishAction` / `AgentDelegateAction`

## 6. 风险与未知

- `CodeActAgent.step()` 具体实现未拿到(只有 `Agent` 抽象基类)
- OpenClaw 侧代码在 OpenHands 子 agent 沙箱里被拒绝访问,对比章节为**结构性推断**,不是代码逐行 mapping
- v0.9.0 tag 之后可能 `agenthub/codeact_agent/` 目录有迁移

---

**一句话总结**:OpenHands 用 **"Controller 死循环 + EventStream pub/sub + 独立 Runtime 订阅者 + StuckDetector 四模式防护 + 限额/状态机双闸门"** 实现了一套工业级的 agent 写-跑-改闭环,可观测、可中断、可恢复、可委托,远超简单 while 循环脚手架。

**自评 7/10** —— 控制器、EventStream、Runtime、StuckDetector、State 持久化、AgentFinishAction 终止路径都拿到了直接源码证据(7/8 关键点);扣分项:CodeActAgent.step() 具体实现未拿到 / sandbox docker runtime 的 `run` 没看到 / OpenClaw 对比章节只能写"结构差异"。

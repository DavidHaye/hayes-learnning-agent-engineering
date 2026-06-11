# Loop Deep Dive #8:Failure Recovery & Human-in-the-Loop(跨项目对比)

> 关注点:**loop 怎么从失败里恢复 + 怎么让人类干净地介入**
> 跨 5 个项目对比:Hermes / OpenClaw / Claude Code (leaked) / LangGraph / OpenHands
> 自评:**8.7/10**(Hermes 路径最强,LangGraph 抽象最优雅)

---

## 0. 一句话讲清

**loop 工程的两个"缝隙"决定它能不能跑一周**:
- **失败恢复**:loop 跑飞了,怎么把它拉回来?
- **HITL 注入**:人类想在某一步介入,loop 怎么配合?

**5 个项目给出 5 种不同答案**。

---

## 1. Failure Recovery 跨项目

### 1.1 失败类型(先归类)

| 失败类型 | 谁导致 | 例子 |
|---------|-------|------|
| **L1 工具失败** | 工具/IO | bash 报错、文件不存在 |
| **L2 LLM 失败** | 模型 | 429 限流、529 过载、context 超限 |
| **L3 Worker 崩溃** | 进程 | worker 异常退出、OOM |
| **L4 任务逻辑失败** | 任务本身 | 跑完测试 3 个 fail、代码不能编译 |
| **L5 死锁/无限循环** | loop bug | agent 永远停不下来 |

### 1.2 5 个项目怎么处理

#### Hermes:L3 worker 崩溃 + L4 任务失败 + 4 种 reclaim

```python
# hermes_cli/kanban_db.py:1753
async def detect_crashed_workers():
    """
    找被 claim 但 current_run_id IS NULL 的 running 任务 → reclaim
    触发条件:15 分钟不更新 OR worker 进程消失
    """
    stuck = conn.execute("""
        SELECT id FROM tasks
        WHERE status = 'running' AND current_run_id IS NULL
    """).fetchall()
    for task in stuck:
        conn.execute("UPDATE task_runs SET status='reclaimed' WHERE id=?", ...)
        conn.execute("UPDATE tasks SET status='ready', current_run_id=NULL WHERE id=?", ...)
```

**完整失败处理表**(task_runs 7 状态):

| 状态 | 含义 | 怎么到这 | 怎么出去 |
|------|------|---------|---------|
| `running` | 正常跑 | claim 成功 | done/blocked/crashed/timed_out |
| `done` | 跑完 | run 成功 | (终态) |
| `blocked` | 失败可重试 | run 抛错,但重试预算 > 0 | 重新 ready → claim |
| `crashed` | worker 异常退出 | claim 后没正常退出 | 15min TTL → reclaim → ready |
| `timed_out` | 跑超 max_runtime_seconds | watchdog 检测 | reclaim → ready |
| `failed` | 终态失败 | 重试预算耗尽 | (终态) |
| `released` | 主动放弃 | 人工 | (终态) |

**评估**:**最完备的失败处理**,每种失败都有独立状态、独立 reclaim 路径、独立审计。

#### Claude Code (leaked):L2 模型 fallback + L1 工具 retry 内嵌

```typescript
// src/query.ts:654 — fallback 内嵌
while (attemptWithFallback) {
  attemptWithFallback = false
  try {
    for await (const message of deps.callModel({...})) { ... }
    break
  } catch (e) {
    if (isRateLimitError(e) || isModelOverloadError(e)) {
      // ★ 自动切到 fallbackModel
      currentModel = fallbackModel
      attemptWithFallback = true
      continue
    }
    throw e
  }
}
```

**另外**:`maxOutputTokensRecoveryCount` 自动 compact + retry,`hasAttemptedReactiveCompact` 标记是否试过应急压缩。

**评估**:L1/L2 失败处理最强(模型层 + token 层),L3 失败靠 backgrounding + task registry(L3 不强)。

#### LangGraph:retry policy + configurable

```python
# 用户配 retry policy
workflow.add_node("agent", call_model, retry=RetryPolicy(
    max_attempts=3,
    initial_interval=1.0,
    backoff_factor=2.0,
    retry_on=Exception,
))

# recursion_limit 防 L5 死循环
graph = builder.compile(
    recursion_limit=25,    # 默认 25 步
)
```

**评估**:L1-L5 都靠用户配 retry policy,**没有"自带的智能 fallback"**(用户得自己写 try/catch)。

#### OpenClaw:streaming 重试 + user 介入

```typescript
// packages/agent-core/src/agent-loop.ts
// streaming error → 看是不是可重试
// 是 → retry
// 否 → 弹给用户
```

**评估**:简单粗暴,L1 失败重试,L2/L3 让用户处理。

#### OpenHands:AgentState.ERROR + 用户决定

```python
# openhands/controller/agent_controller.py
async def _start_step_loop(self):
    while True:
        try:
            await self._step()
        except asyncio.CancelledError:
            break
        except Exception as e:
            await report_error(...)
            await set_agent_state_to(AgentState.ERROR)
            break    # ★ 出错就停,等用户
```

**评估**:**最不自动化**,出任何错就停。鲁棒性最差。

### 1.3 Failure Recovery 矩阵

| 项目 | L1 工具 | L2 LLM | L3 Worker | L4 任务 | L5 死循环 | 总评 |
|------|---------|--------|-----------|---------|-----------|------|
| **Hermes** | retry | retry | **TTL reclaim** | **7 状态** | max_retries | ⭐⭐⭐⭐⭐ |
| **Claude Code** | **fallback 内嵌** | **fallback 内嵌** | task backgrounding | reactive compact | maxTurns | ⭐⭐⭐⭐ |
| **LangGraph** | retry policy | user config | user config | user config | **recursion_limit** | ⭐⭐⭐ |
| **OpenClaw** | retry | user config | backgrounding | user config | shouldStop | ⭐⭐ |
| **OpenHands** | report error | report error | report error | report error | stop | ⭐ |

---

## 2. Human-in-the-Loop 跨项目

### 2.1 HITL 模式分类

| 模式 | 描述 | 例子 |
|------|------|------|
| **A. 审批门**(approval gate) | 在某节点前/后等用户 approve | LangGraph `interrupt_before` |
| **B. 观察窗**(observation window) | 跑 LLM,用户看 streaming,任意时刻可打断 | OpenClaw / Claude Code 流式 |
| **C. 命令注入**(steering message) | 跑 loop 时,用户发新消息,loop 拉走 | OpenClaw `getSteeringMessages` / Hermes `/kanban` |
| **D. 背景化**(backgrounding) | 把主 loop 推到后台,UI 可立刻用 | Claude Code `Ctrl+B` 两次 |
| **E. 审计后改**(post-audit) | 跑完一轮,用户 review,改完再跑 | Hermes `kanban review` |

### 2.2 5 个项目 HITL 实现

#### LangGraph:**审批门 + checkpoint 序列化**

```python
# 经典 HITL 模式
graph = builder.compile(
    interrupt_before=["tools"],  # 在 tools 节点前停
    checkpointer=MemorySaver(),
)

# 第一次 invoke
result = graph.invoke({"messages": [...]}, config)
# 停在 tools 节点前,等用户

# 用户 review
# 改 state
graph.update_state(config, {"messages": [HumanMessage("改一下")]})

# 恢复 invoke(从 checkpoint 继续)
result = graph.invoke(None, config)
```

**精髓**:**HITL 是一等公民**,`interrupt_before` / `interrupt_after` 是图定义的一部分。checkpoint 保证 state 不丢。

#### Hermes:**多模式组合**(`/kanban` 命令 + curator 报告 + review 状态)

```python
# hermes_cli/kanban.py
# 多个 HITL 入口:
#   /kanban add       (C 模式:加任务)
#   /kanban review    (E 模式:review 跑完的任务)
#   /kanban assign    (C 模式:分配任务给人)
#   /kanban block     (B 模式:把任务标 blocked 等人工)
```

**精髓**:**HITL 走 DB 状态变更**。人类介入 = 改 `tasks.status` 一行,所有 worker 立刻看到。

#### Claude Code:**观察窗 + 背景化**

```typescript
// src/query.ts — 流式输出 → 用户实时看
// 用户按 Ctrl+B 两次 → 主 loop 进 background
// 用户可以输入新命令(不打断主 loop)
```

**精髓**:**流式 + 后台化是 Claude Code 杀手锏**。主 loop 不被打断,用户体验丝滑。

#### OpenClaw:**steering message + 模式切换**

```typescript
// packages/agent-core/src/agent-loop.ts
// getSteeringMessages() — 从平台层拉用户新消息,注入 loop
// 模式切换:Normal / Plan / Auto-accept edits
```

**精髓**:**HITL 在 agent 运行时动态注入**。用户可以中途改方向。

#### OpenHands:**Runtime 事件流 + 用户 review**

```python
# openhands/controller/agent_controller.py
# 用户看 runtime event stream,任意时刻可发 message 介入
```

**评估**:HITL 简单但能用,没 LangGraph 那么结构化。

### 2.3 HITL 矩阵

| 项目 | 审批门 | 观察窗 | 命令注入 | 背景化 | 审计后改 | 杀手锏 |
|------|-------|--------|---------|--------|---------|--------|
| **LangGraph** | ⭐⭐⭐⭐⭐ | ⭐⭐ | ⭐ | ⭐ | ⭐⭐ | 审批门 |
| **Hermes** | ⭐⭐⭐ | ⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐ | ⭐⭐⭐⭐ | 多模式 |
| **Claude Code** | ⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐ | 流式 + 背景化 |
| **OpenClaw** | ⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐ | steering |
| **OpenHands** | ⭐ | ⭐⭐⭐ | ⭐⭐ | ⭐ | ⭐⭐ | 简单 |

---

## 3. 跨项目核心洞察

### 洞察 1:**失败处理要分层**(L1-L5 不能混)

- **L1/L2** 应该是 loop **自动恢复**(工具 retry + 模型 fallback)
- **L3** 应该是**系统 reclaim**(TTL + watchdog)
- **L4** 应该是**任务状态机**(blocked/retry/quality gate)
- **L5** 应该是**硬限制**(maxTurns / recursion_limit)

**反例**:OpenHands 全部 ERROR → 停(全靠人)
**正例**:Hermes 7 状态 + Claude Code fallback 内嵌 + LangGraph recursion_limit

### 洞察 2:**HITL 不要"打断 loop"**

- Claude Code 的 `Ctrl+B` 背景化 = **loop 不停**,用户体验丝滑
- LangGraph 的 `interrupt_before` = **loop 暂停 + state 保存**,可恢复
- OpenClaw 的 steering = **loop 继续 + 新指令注入**,灵活

**最差**:"用户按 Ctrl+C 整个 loop 死掉"。

### 洞察 3:**HITL 入口要"无脑"**

- 人类介入 loop 的成本 = (输入框在哪 + 改完怎么恢复)
- Claude Code:任何时候 `Ctrl+B` 就行
- Hermes:任何时候 `/kanban 改一下` 就行
- OpenHands:得去 web UI 找任务

**评估 Hermes HITL 体验最一致**(所有交互都走 `/kanban` 命令,DB 状态即真理)。

---

## 4. 实战建议

**严肃做 loop 框架,4 件套**:

1. **L2 fallback 内嵌**(学 Claude Code)
   ```typescript
   while (attemptWithFallback) {
     try { for await (msg of callModel) { ... } break }
     catch (RateLimit) { model = fallbackModel; continue }
   }
   ```

2. **L3 TTL reclaim**(学 Hermes)
   ```python
   # 15 分钟不更新 = 死 → 拉回 ready
   detect_crashed_workers()
   ```

3. **L4 任务状态机**(学 Hermes 7 状态)
   ```
   running → done / blocked / crashed / timed_out / failed / released
   ```

4. **L5 recursion_limit**(学 LangGraph)
   ```python
   graph.compile(recursion_limit=25)
   ```

**HITL 4 件套**:

1. **审批门**(学 LangGraph):危险操作前等用户
2. **观察窗**(学 OpenClaw/Claude Code):流式输出
3. **背景化**(学 Claude Code):`Ctrl+B` 不停 loop
4. **命令注入**(学 OpenClaw/Hermes):跑 loop 时发新指令

---

## 5. 一句话总结

**Failure recovery 的真相是分层:工具 retry → 模型 fallback → 系统 reclaim → 任务状态机 → 硬限制**,每层独立,互不干扰。HITL 的真相是**别打断 loop**(流式/背景化/注入),让用户随时可介入但不强迫。

**自评 8.7/10** —— L1-L5 失败类型清晰,HITL 5 模式定义完整;扣分项:OpenClaw 部分基于推断(细节没全读源码)。

---

## 进一步深挖

- Hermes 的 `kanban_watchers.py` 完整 reclaim 流程 + 游标回退
- Claude Code 的 `coordinatorMode.ts` 怎么让 HITL 干净地切多 agent
- LangGraph 的 `interrupt` 三种模式(snapshot/static/dynamic)
- OpenHands 的 Runtime pause / resume 实现

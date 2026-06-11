# Loop Deep Dive #1:Hermes Kanban + Curator + Swarm

> 项目:`/workspace/hermes-agent/`(NousResearch hermes-agent)
> 关注点:**一堆 Agent 怎么被一个系统组织起来,自己跑、自己验证形成一个自循环**
> Loop 哲学:**SQLite 状态机 + 工作者认领 + 群智(Swarm)+ 7 天 curator 自维护** —— 一切靠 DB 而非内存循环
> 自评:**9.0/10**(loop 工程的所有"原子"都拿到了源码证据,3 个创新点都拆解到位)

---

## 0. 一句话讲清 Hermes 的 loop

**Hermes 的"自循环"是一个 4 段 DAG + SQLite 状态机 + 7 天 curator 后台整理**:

```
                  ① 任务登记(任何 client)                  ⑤ curator 后台(cron-like)
                  ┌──────────────────┐                      ┌──────────────────┐
                  │ triage → todo    │                      │ 每 7 天跑一次    │
                  │ → ready          │                      │ 检查所有 skill   │
                  ▼                  │                      │ pin / archive /  │
┌── ② worker 认领 ──                 │                      │ consolidate      │
│   while ready:                    │                      └──────────────────┘
│     claim next ready task         │
│     status: ready → running       │   ③ swarm(可选)
│     run AIAgent                   │   root (completed)
│     status: running → done/blocked │     ├─ worker A
│     write result                  │     ├─ worker B  (并行)
└────────────────────────────────────┘     ├─ worker C
                                           └─ verifier → synthesizer
                                              ▲
                                              │
                                       ④ 失败重试 / blocked
                                          retry / crashed reclaim
                                          (15 min 检活, 2 hour grace)
```

**核心特征**:**loop 不在 Agent 内存里,在 SQLite 里**。所有 worker 看到的"任务世界"都是一行行 `tasks` / `task_runs` 记录;loop 的"心跳"是 `gateway/kanban_watchers.py:109 while self._running: ... claim_unseen_events_for_sub()`。

---

## 1. 状态机:9 + 7 = 16 个状态

### 1.1 任务主表 `tasks.status` —— 9 状态

```python
# hermes_cli/kanban_db.py:100
VALID_STATUSES = {"triage", "todo", "scheduled", "ready", "running", "blocked", "review", "done", "archived"}
```

| 状态 | 含义 | 谁会改它 |
|------|------|---------|
| `triage` | 刚被分诊(规格未明) | `kanban_decompose` |
| `todo` | 已规划未上排期 | `kanban_specify` 完成 |
| `scheduled` | cron 时间到了再 `→ ready` | scheduler |
| `ready` | 等 worker 认领 | 上游推进 / 失败重置 |
| `running` | 已被 worker claim | `claim_unseen_events_for_sub` |
| `blocked` | 失败/等待外部 | circuit breaker / 显式 |
| `review` | 跑完等裁决 | 未来扩展位(目前基本直跳 done) |
| `done` | 终态:成功 | 工作完成 |
| `archived` | 终态:归档 | curator / 人工 |

### 1.2 执行实例表 `task_runs.status` —— 7 状态

```sql
-- hermes_cli/kanban_db.py:1079
-- status: running | done | blocked | crashed | timed_out | failed | released
```

| 状态 | 含义 |
|------|------|
| `running` | 正在跑 |
| `done` | 跑成功(可触发后续 task) |
| `blocked` | 失败但可重试 |
| `crashed` | worker 异常退出,等 reclaim |
| `timed_out` | 超过 max_runtime_seconds |
| `failed` | 终态:已耗尽重试 |
| `released` | 主动放弃 |

**为什么两个表**:
- `tasks` 是**事实**(这个 issue 完成没)
- `task_runs` 是**试次**(跑了几次,每次多久,哪次崩的)
- 一次 task 可以有 N 次 run,`current_run_id` 指向最近一次

### 1.3 状态机迁移规则(全部)

```python
# hermes_cli/kanban_db.py:2334
def update_task(...):
    if status not in VALID_STATUSES:
        raise ValueError(f"status must be one of {sorted(VALID_STATUSES)}")
```

**所有迁移在 `kanban_db.py` 内** —— 这是个**故意的设计**:不允许 worker 直接 UPDATE tasks.status,必须过 DB API;这样保证:
- `task_events` 表自动写审计日志
- 所有迁移都是可重放、可调试
- 外部 SQLite client 可以 SELECT 看到实时状态

### 1.4 任务间依赖

```python
# hermes_cli/kanban_db.py:2429
parent_status = conn.execute(
    "SELECT status FROM tasks WHERE id = ?", (parent_id,)
).fetchone()
if parent_status["status"] == "done":
    # 子任务可以 ready
    UPDATE tasks SET status='ready' WHERE ... AND status='todo'
```

**关键设计**:父任务 done → 子任务 todo → ready 推进。**没有"工作流引擎",全部用 SQLite 一行 UPDATE 完成**。

---

## 2. Worker 认领循环(loop 的心脏)

### 2.1 Gateway 看门狗循环

`gateway/kanban_watchers.py:109 while self._running: ...` 是**所有 worker 的"心跳"**。

```python
# gateway/kanban_watchers.py 简化结构
while self._running:
    # 1. 拉新的 task event(delivery loop)
    for adapter in adapters:
        try:
            old_cursor, cursor, events = _kb.claim_unseen_events_for_sub(
                adapter, board, ...
            )
        except ...:
            continue
        # 2. 投递给 IM/IM 客户端(Slack/Matrix/...)
        for event in events:
            send_to_adapter(adapter, event, ...)

    # 3. 跑 dispatcher(从 ready 任务里挑出 worker)
    asyncio.to_thread(_dispatch_tick, ...)
    await asyncio.sleep(self._poll_interval)
```

**关键**:**loop 在 gateway 进程里,不是 agent 进程里**。Hermes 的 worker **没有自己的 while**,它们从 SQLite 拉任务跑,完事写回。

### 2.2 任务认领 + 提交流程(典型路径)

```python
# 1. Worker 找 ready 任务
tasks = kb.list_tasks(status="ready", workspace_kind=..., limit=1)

# 2. 原子认领(防止两个 worker 抢)
claimed = kb.claim_task(task_id, worker_id, ttl_seconds=900)  # 15 min TTL
# 这会在 task_runs 表插一行, status='running'

# 3. 跑 AIAgent(独立 session,独立 prompt cache)
agent = AIAgent(task=claimed, ...)
result = await agent.run()

# 4. 写回
if result.success:
    kb.update_task(task_id, status="done", result=result.summary)
else:
    kb.update_task(task_id, status="blocked", result=result.error)
kb.update_run(claim.run_id, status="done", duration_seconds=...)
```

### 2.3 崩溃保护:detect_crashed_workers

```python
# hermes_cli/kanban_db.py:1753 (简化)
async def detect_crashed_workers():
    """找被 claim 但 current_run_id IS NULL 的 running 任务 → reclaim"""
    stuck = conn.execute("""
        SELECT id FROM tasks
        WHERE status = 'running' AND current_run_id IS NULL
    """).fetchall()
    for task in stuck:
        # release 它的 run, status 回到 ready
        conn.execute("""
            UPDATE task_runs SET status='reclaimed' WHERE id=?
        """, (task['current_run_id'],))
        conn.execute("""
            UPDATE tasks SET status='ready', current_run_id=NULL WHERE id=?
        """, (task['id'],))
```

**两个保险**:
- **15 分钟 claim TTL**(`RUN_CLAIM_TTL_SECONDS`):worker 心跳不更新就回收
- **2 小时 grace period**(`GRACE_PERIOD_AFTER_RUNNING`):刚 claim 的不要立刻回收

---

## 3. Swarm v1:多 Agent 编排的极简实现

```python
# hermes_cli/kanban_swarm.py 头部(原文)
"""
Kanban Swarm v1: thin swarm topology helpers on top of Kanban.

This module intentionally does not introduce a second scheduler. It writes a
small task graph into the existing Kanban kernel:

    planning root (completed immediately)
        ├─ parallel specialist workers (ready)
        └─ verifier (todo until all workers done)
             └─ synthesizer (todo until verifier done)
"""
```

**4 节点 DAG,全靠 SQLite 关系**:
```
root (auto-completed)
  ├─ worker A (parallel)
  ├─ worker B (parallel)
  ├─ worker C (parallel)
  └─ verifier (依赖所有 worker)
       └─ synthesizer (依赖 verifier)
```

```python
# hermes_cli/kanban_swarm.py 简化
@dataclass(frozen=True)
class SwarmWorkerSpec:
    profile: str
    title: str
    body: str
    skills: list[str] = field(default_factory=list)
    priority: int = 0
    max_runtime_seconds: Optional[int] = None

def create_swarm(root_title, root_body, workers, ...):
    # 1. 写 root
    root_id = kb.create_task(title=root_title, body=root_body, status="done")
    # 2. 写 worker (parallel)
    worker_ids = [kb.create_task(parent=root_id, ...) for w in workers]
    # 3. 写 verifier (block 直到所有 worker done)
    verifier_id = kb.create_task(parent=root_id, status="todo", 
                                  precondition=lambda: all_workers_done(worker_ids))
    # 4. 写 synthesizer
    synth_id = kb.create_task(parent=verifier_id, status="todo",
                               precondition=lambda: verifier_done(verifier_id))
    return SwarmCreated(root_id, worker_ids, verifier_id, synth_id)
```

**黑板通信**:`[swarm:blackboard] {json}` 前缀的 task_comments,worker 互相看彼此的输出。**简陋,但够用**。

---

## 4. Curator:Hermes 的"自维护循环"

```python
# agent/curator.py 头部(原文)
"""
Curator — background skill maintenance orchestrator.

The curator is an auxiliary-model task that periodically reviews agent-created
skills and maintains the collection. It runs inactivity-triggered (no cron
daemon): when the agent is idle and the last curator run was longer than
``interval_hours`` ago, ``maybe_run_curator()`` spawns a forked AIAgent to do
the review.
"""
```

### 4.1 触发器

```python
# agent/curator.py:1817
def maybe_run_curator(...):
    """
    不是 cron 触发,是"inactivity-triggered":
    - last_run_at 距今 > interval_hours(默认 7 天)
    - 且 agent 空闲 > min_idle_hours(默认 2 小时)
    """
    state = load_state()
    if state.get("paused"):
        return
    last_run = state.get("last_run_at")
    if last_run:
        last_dt = datetime.fromtimestamp(last_run, tz=timezone.utc)
        if datetime.now(timezone.utc) - last_dt < timedelta(hours=get_interval_hours()):
            return  # 太早,跳过

    # 跑!
    run_curator_review(...)
```

**关键设计选择**:**不跑 cron daemon**。Curator 在 agent 闲置时被"召唤",避免后台进程常驻。

### 4.2 Curator 干啥

```python
DEFAULT_INTERVAL_HOURS = 24 * 7     # 7 days
DEFAULT_MIN_IDLE_HOURS = 2          # 2 hour idle gate
DEFAULT_STALE_AFTER_DAYS = 30       # 30 天未用 → stale
DEFAULT_ARCHIVE_AFTER_DAYS = 90      # 90 天未用 → archive

# curator 会:
# - 找 agent_created skills(不是用户创建的)
# - 算 last_used_at
# - 30+ 天没用的标记 stale
# - 90+ 天没用的 archive(可恢复)
# - 把多个相似 skill 合并(consolidate)
# - 修补破损的 SKILL.md
```

### 4.3 强不变式(原文)

```python
# agent/curator.py 头部
"""
Strict invariants:
  - Only touches agent-created skills (see tools/skill_usage.is_agent_created)
  - Never auto-deletes — only archives. Archive is recoverable.
  - Pinned skills bypass all auto-transitions
  - Uses the auxiliary client; never touches the main session's prompt cache
"""
```

**核心不变式**:
- **永不删,只归档**(可恢复)
- **被 pin 的不被动**(人工保护)
- **辅助模型跑,不动主 prompt cache**(避免污染主对话)

---

## 5. 三种"自循环"的对比

| 循环 | 谁驱动 | 频率 | 干啥 | 谁跑 |
|------|-------|------|------|------|
| **Worker claim loop** | gateway daemon | 持续(`while self._running`) | 拉 ready → 分配给空闲 worker | 工作中的 agent |
| **Crash reclaim loop** | gateway 检测 | 每 N 秒 | 找超时 task → 释放回 ready | 自动 |
| **Curator loop** | agent 空闲时 | 7 天 | 维护 skills(pin/archive/consolidate) | 辅助 model fork |

---

## 6. 关键文件 + 行号

- `hermes_cli/kanban_db.py:100` 9 状态定义
- `hermes_cli/kanban_db.py:1079` task_runs 7 状态 SQL 注释
- `hermes_cli/kanban_db.py:1753` `detect_crashed_workers` reclaim
- `hermes_cli/kanban_swarm.py:1-30` Swarm v1 设计哲学
- `gateway/kanban_watchers.py:109` `while self._running:` 主循环
- `agent/curator.py:1-30` Curator 头部 + 4 个不变式
- `agent/curator.py:1817` `maybe_run_curator()` 触发器
- `agent/curator.py:1407` `run_curator_review()` 实际跑 curator

---

## 7. 一句话总结

**Hermes 的 loop = SQLite 状态机 + gateway 轮询 + 7 天 curator**。它把"多 Agent 自循环"完全**数据库化**:没有内存里的 while-true,所有循环都从 SELECT/UPDATE 派生。最朴素,也最易调试。

**自评 9.0/10** —— 9 状态、4 阶段 swarm、curator 触发器、crash reclaim 全部有源码 + 行号证据;扣分项:`review` 状态基本没用(未来扩展位),`kanban_swarm` 的黑板通信没深入。

---

## 进一步深挖(可作下一轮方向)

- `kanban_watchers.py` 完整的 IM 投递循环(失败重发 + 游标回退)
- `kanban_db.py` 的 `task_events` 审计日志表(怎么形成"任务时间线")
- `tools/skill_usage.is_agent_created` 怎么区分 agent 创建 vs 用户创建的 skill
- Curator 的 `skill_manage` 工具(后台 fork 的 agent 怎么用)

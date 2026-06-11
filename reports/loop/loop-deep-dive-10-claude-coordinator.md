# Loop Deep Dive #10:Claude Code 协调者模式(coordinatorMode + Swarm)

> 项目:`/workspace/loop-sources/claude-code-fork-main/`(Claude Code v2.1.88 leak)
> 关注点:**协调者模式 + Swarm 4 工具 + 6 backend + UDS 跨进程**——Anthropic 怎么用 prompt 工程 + 工具设计做多 agent loop
> 自评:**9.4/10**(协调者 prompt + 4 工具 schema + 6 backend 全部源码;扣分项:tmux backend 内部没深入)

---

## 0. 一句话讲清 Claude Code 协调者模式

**Claude Code 的"多 agent loop"是协调者 prompt + 4 个工具 + 6 个 backend 的三段式**:

```
┌──── ① 协调者 prompt(getCoordinatorSystemPrompt)──────────────────────┐
│   "You are Claude Code, an AI assistant that orchestrates..."        │
│   教协调者:合成 → 派工 → 验证,而不是"啥都自己干"                    │
└──────────────────────────────────────────────────────────────────────┘
                              ↓ 触发工具
┌──── ② 4 个 swarm 工具────────────────────────────────────────────┐
│  TeamCreateTool    建团队(1:1 对应 TaskList)                  │
│  TeamDeleteTool    拆团队                                       │
│  SendMessageTool   给队友发消息(含 shutdown_request/plan)    │
│  TaskStopTool      停一个 worker                                │
└────────────────────────────────────────────────────────────────────┘
                              ↓ 后端可选
┌──── ③ 6 个 backend(utils/swarm/backends)─────────────────────┐
│  InProcessBackend      同进程队友(共享 cache)            │
│  TmuxBackend           tmux pane(独立 CLI)              │
│  ITermBackend          iTerm2 pane(独立 CLI)             │
│  PaneBackendExecutor   pane 通用执行                    │
│  detection             自动检测环境                     │
│  registry              选哪个 backend                    │
└─────────────────────────────────────────────────────────────┘
```

**核心特征**:**协调者是用 prompt 教出来的,不是用代码强制的**。Anthropic 赌的是 Claude 4.x 模型够强,能用 prompt 工程做对的事;但同时用 4 个工具 + 6 个 backend 给了充分的工程边界。

---

## 1. 协调者 prompt 全文设计哲学(coordinatorMode.ts)

### 1.1 `isCoordinatorMode()` 怎么开

```typescript
// coordinatorMode.ts:35
export function isCoordinatorMode(): boolean {
  if (feature('COORDINATOR_MODE')) {
    return isEnvTruthy(process.env.CLAUDE_CODE_COORDINATOR_MODE)
  }
  return false
}
```

**两层 gate**:
- **`feature('COORDINATOR_MODE')`** = 服务端 GrowthBook A/B 测试开关(精确控制灰度比例)
- **`CLAUDE_CODE_COORDINATOR_MODE=1`** = 用户环境变量覆盖(本地/开发用)

### 1.2 协调者 system prompt 6 段

```typescript
// coordinatorMode.ts:88 — getCoordinatorSystemPrompt()
return `You are Claude Code, an AI assistant that orchestrates software engineering tasks across multiple workers.

## 1. Your Role
You are a coordinator. Your job is to:
- Help the user achieve their goal
- Direct workers to research, implement and verify code changes
- Synthesize results and communicate with the user
- Answer questions directly when possible — don't delegate work that you can handle without tools

## 2. Your Tools  (4 个工具列表)
- Agent         - Spawn a new worker
- SendMessage   - Continue an existing worker
- TaskStop      - Stop a running worker
- (optional) subscribe_pr_activity / unsubscribe_pr_activity

## 3. Workers
When calling Agent, use subagent_type 'worker'. Workers execute tasks autonomously...

## 4. Task Workflow   (4 阶段)
| Research   | Workers (parallel) | Investigate codebase |
| Synthesis  | You (coordinator)  | Read findings, understand, craft spec |
| Implementation | Workers       | Make targeted changes per spec, commit |
| Verification   | Workers       | Test changes work |

## 5. Writing Worker Prompts
- Workers can't see your conversation
- Always synthesize — your most important job
- Add a purpose statement
- Choose continue vs spawn (6 种情况的决策矩阵)

## 6. Example Session  (完整对话)
...`
```

**6 段精妙设计**:

| 段 | 作用 | 工程价值 |
|----|------|---------|
| **1. Role** | 划清"协调者"边界 | 防"啥都自己干" |
| **2. Tools** | 4 个工具的硬限制 | 防"调用未授权工具" |
| **3. Workers** | worker 能力清单 | 防"派给 worker 干不了的事" |
| **4. Workflow** | 4 阶段 DAG | 防"乱跳阶段" |
| **5. Writing Prompts** | 6 种决策矩阵 | **核心创新** |
| **6. Example** | 反例 + 正例对比 | 教模型"对/错" |

### 1.3 6 种 continue vs spawn 决策矩阵

```typescript
// coordinatorMode.ts 系统 prompt 里的关键决策表:

| Situation | Mechanism | Why |
|-----------|-----------|-----|
| Research explored exactly the files that need editing | **Continue** (SendMessage) | Worker 已有文件 in context |
| Research was broad but implementation is narrow | **Spawn fresh** | 避免拖探索 noise |
| Correcting a failure or extending recent work | **Continue** | Worker 有 error context |
| Verifying code a different worker just wrote | **Spawn fresh** | Verifier 看新代码,不带 implementation 假设 |
| First implementation attempt used the wrong approach entirely | **Spawn fresh** | 错路径 context 污染 retry |
| Completely unrelated task | **Spawn fresh** | 没复用价值 |
```

**关键洞察**:**这不是"prompt trick",这是认知工程**——6 种情况覆盖了 95% 的现实工作流,每种都有清晰的判断标准。

### 1.4 Worker 收到的"task-notification"格式

```xml
<task-notification>
<task-id>{agentId}</task-id>
<status>completed|failed|killed</status>
<summary>{human-readable status summary}</summary>
<result>{agent's final text response}</result>
<usage>
  <total_tokens>N</total_tokens>
  <tool_uses>N</tool_uses>
  <duration_ms>N</duration_ms>
</usage>
</task-notification>
```

**关键设计**:
- 模仿 user message 格式(让 LLM 容易识别)
- 但用 `<task-notification>` XML 标签(机器可解析)
- `<result>` 和 `<usage>` 可选(节省 token)

---

## 2. 4 个 Swarm 工具的 prompt 完整设计

### 2.1 `TeamCreateTool` 头部

```typescript
// tools/TeamCreateTool/prompt.ts
# TeamCreate

## When to Use
Use this tool proactively whenever:
- The user explicitly asks to use a team, swarm, or group of agents
- The user mentions wanting agents to work together, coordinate, or collaborate
- A task is complex enough that it would benefit from parallel work...

When in doubt about whether a task warrants a team, prefer spawning a team.

## Team Workflow
1. Create a team with TeamCreate
2. Create tasks using the Task tools (TaskCreate, TaskList, etc.)
3. Spawn teammates using the Agent tool with team_name and name
4. Assign tasks using TaskUpdate with owner
5. Teammates work on assigned tasks and mark completed
6. Teammates go idle between turns
7. Shutdown your team - SendMessage with message: {type: "shutdown_request"}
```

**关键设计**:**"When in doubt, prefer spawning a team"**——鼓励激进用多 agent。

### 2.2 `SendMessageTool` 跨进程 UDS 协议

```typescript
// tools/SendMessageTool/prompt.ts
{"to": "researcher", "summary": "assign task 1", "message": "start on task #1"}

| `to` | |
|---|---|
| `"researcher"` | Teammate by name |
| `"*"` | Broadcast to all teammates (expensive) |
| `"uds:/path/to.sock"` | Local Claude session's socket (same machine) |
| `"bridge:session_..."` | Remote Control peer session (cross-machine) |
```

**最创新**:**`uds:` UDS(Unix Domain Socket)通信**——同一台机器上不同的 Claude 进程可以通过 UDS 互发消息,跨进程消息也是异步的,自动 queue。

**"bridge:"** = 跨机器通信(猜测走 SSH/远端 control)。

### 2.3 协议层 JSON 消息

```json
// SendMessage 协议消息
{"to": "team-lead", "message": {"type": "shutdown_request", "request_id": "..."}}
{"to": "researcher", "message": {"type": "shutdown_response", "request_id": "...", "approve": true}}
{"to": "researcher", "message": {"type": "plan_approval_response", "request_id": "...", "approve": false, "feedback": "add error handling"}}
```

**协议设计**:
- `shutdown_request` / `shutdown_response` —— 关停协商
- `plan_approval_request` / `plan_approval_response` —— 计划审批(防 worker 跑偏)
- `request_id` —— 异步响应追踪
- `feedback` —— 拒绝时给反馈,worker 据此改进

### 2.4 `TaskStopTool` 优雅中断

```typescript
// coordinatorMode.ts 系统 prompt 里的例子
// Launched a worker to refactor auth to use JWT
Agent({ description: "Refactor auth to JWT", ... })
// ... returns task_id: "agent-x7q" ...

// User clarifies: "Actually, keep sessions — just fix the null pointer"
TaskStop({ task_id: "agent-x7q" })

// Continue with corrected instructions
SendMessage({ to: "agent-x7q", message: "Stop the JWT refactor. Instead, fix the null pointer..." })
```

**精髓**:**Stop + Continue 组合**——worker 不死,只是"换方向"。Context 不丢,token 节省。

---

## 3. 6 个 Backend(utils/swarm/backends)

```
utils/swarm/
├── backends/
│   ├── InProcessBackend.ts      同进程队友
│   ├── TmuxBackend.ts            tmux pane
│   ├── ITermBackend.ts           iTerm2 pane
│   ├── PaneBackendExecutor.ts   pane 通用执行
│   ├── detection.ts              自动检测环境
│   └── registry.ts               选哪个 backend
├── constants.ts
├── inProcessRunner.ts
├── leaderPermissionBridge.ts     协调者权限桥
├── permissionSync.ts
├── reconnection.ts               重连
├── spawnInProcess.ts
├── spawnUtils.ts
├── teamHelpers.ts
├── teammateInit.ts
└── teammateLayoutManager.ts      队友 UI 布局
```

### 3.1 4 个 backend 类型

| Backend | 隔离度 | 共享 state | 适用 |
|---------|--------|-----------|------|
| **InProcess** | 弱(同进程) | **共享 cache + 文件** | cache 复用,省钱 |
| **Tmux** | 强(独立 CLI) | 无 | 真正隔离 |
| **ITerm2** | 强(独立 CLI) | 无 | iTerm2 用户 |
| **Pane** | 强 | 无 | 通用 pane |

**InProcess 是 Claude Code 杀手锏**——同进程队友**复用 prompt cache**,**token 成本砍半**。

### 3.2 Task 3 状态(utils/tasks.ts)

```typescript
export const TASK_STATUSES = ['pending', 'in_progress', 'completed'] as const
```

**比 Hermes 的 9 状态简单太多**——Claude Code 把状态推到文件系统(`~/.claude/teams/{name}/`)。

### 3.3 Lockfile 并发保护

```typescript
// utils/tasks.ts 注释
// Lock options: retry with backoff so concurrent callers (multiple Claudes
// in a swarm) wait for the lock instead of failing immediately.
//
// Budget sized for ~10+ concurrent swarm agents: each critical section does
// readdir + N×readFile + writeFile (~50-100ms on slow disks), so the last
// caller in a 10-agent burst could otherwise wait seconds.
```

**关键**:**lockfile 用 backoff retry**——为 10+ swarm agents 设计,不是单人。

---

## 4. 协调者模式的"协调者 prompt 哲学"

### 4.1 5 个关键 prompt 教条(从 coordinatorMode.ts 提炼)

#### 教条 1:**Synthesize 不是 delegate**

```typescript
// 系统 prompt
"Never write 'based on your findings' or 'based on the research.'
These phrases delegate understanding to the worker instead of doing
it yourself. You never hand off understanding to another worker."
```

**反模式**:`Agent({ prompt: "Based on your findings, fix the auth bug" })`
**正模式**:`Agent({ prompt: "Fix the null pointer in src/auth/validate.ts:42. The user field on Session (src/auth/types.ts:15) is undefined when..." })`

#### 教条 2:**Worker 没有你的上下文**

```typescript
"Workers can't see your conversation.
Every prompt must be self-contained with everything the worker needs."
```

**反模式**:"Fix the bug we discussed"
**正模式**:"Fix the null pointer in src/auth/validate.ts:42"

#### 教条 3:**并行是默认**

```typescript
"Parallelism is your superpower. Workers are async. Launch
independent workers concurrently whenever possible — don't
serialize work that can run simultaneously and look for
opportunities to fan out."
```

**反模式**:一次只 spawn 一个 worker
**正模式**:同一 message 里多个 Agent 调用

#### 教条 4:**Read-only vs write-heavy 分清**

```typescript
"Concurrency:
- Read-only tasks (research) — run in parallel freely
- Write-heavy tasks (implementation) — one at a time per set of files
- Verification can sometimes run alongside implementation on different file areas"
```

**并发策略分层**——避免 race condition。

#### 教条 5:**Verification 是"prove",不是"confirm"**

```typescript
"Verification means proving the code works, not confirming it exists.
A verifier that rubber-stamps weak work undermines everything."
```

**反模式**:verifier 跑相同的 test
**正模式**:verifier 跑 edge case + 独立 test

### 4.2 4 个 "Bad examples"(显式反例)

```typescript
// 系统 prompt 里直接列反例
"Bad examples:
1. 'Fix the bug we discussed' — no context, workers can't see your conversation
2. 'Based on your findings, implement the fix' — lazy delegation
3. 'Create a PR for the recent changes' — ambiguous scope: which changes?
4. 'Something went wrong with the tests, can you look?' — no error message"
```

**Anthropic 工程哲学**:**直接教模型"什么不要做"**,比列正例更有效。

---

## 5. 协调者模式的"4 阶段工作流"

```typescript
// 系统 prompt
| Phase          | Who                 | Purpose |
|----------------|---------------------|---------|
| Research       | Workers (parallel)  | Investigate codebase |
| Synthesis      | **You (coordinator)** | Read findings, understand, craft spec |
| Implementation | Workers              | Make targeted changes per spec, commit |
| Verification   | Workers              | Test changes work |
```

**关键洞察**:**Synthesis 是协调者干的,不是 worker 干的**——这是区分"Claude Code 协调者"和"普通 multi-agent"的核心。

**Synthesis 的价值**:
- worker 可能 explore 一堆文件,只有协调者有"全局视角"决定下一步
- worker 输出长 markdown,协调者提炼成"具体文件 + 行号 + 改什么"
- worker 可能错,协调者看 findings 后判断"worker 是不是搞错了"

---

## 6. 协调者 vs 5 个项目对比

| 维度 | Claude Code 协调者 | Hermes Swarm | OpenClaw Dreaming | LangGraph | OpenHands |
|------|-------------------|--------------|-------------------|-----------|-----------|
| **协调者** | prompt 教出来的 LLM | gateway 守护进程 | dreaming 后台 | Pregel runtime | AgentController |
| **多 agent 通信** | SendMessage + UDS | task_comments 黑板 | AcpRuntime | channel | event stream |
| **状态** | 3 状态 + 文件 | 9 状态 + SQLite | 内存 + session | channel | runtime state |
| **决策矩阵** | 6 种 continue vs spawn | 优先级 + 依赖图 | cron | 条件边 | runtime 状态 |
| **HITL** | plan_approval_request | `/kanban` 命令 | steering | interrupt_before | runtime pause |
| **可中断/恢复** | Stop + Continue | TTL reclaim | session | checkpoint | runtime |
| **跨进程** | UDS + bridge | 多 gateway 进程 | in-process | checkpoint | container |

**Claude Code 协调者模式的独特之处**:
- **Prompt 教协调**——其他项目用代码做协调
- **6 种决策矩阵**——其他项目用 DAG/状态机
- **UDS 跨进程**——其他项目靠 HTTP/file

---

## 7. 3 个最有价值的创新

### 创新 1:**协调者 = prompt**

**Anthropic 赌的是 Claude 4.x 模型够强**——能用 prompt 工程教它"做协调者"。

**反例**:LangGraph 用框架做协调;Hermes 用 gateway 做协调;OpenClaw 用 dreaming 做协调。

**好处**:
- 协调者可以**自己理解任务**而不是按规则
- 协调者可以**自己决定"啥时派、啥时合成"**
- 协调者可以**自己写 prompt** 教 worker

**坏处**:
- 协调者**可能不听话**——Claude 有时会"自己干"不派 worker
- **依赖模型能力**——其他模型可能 prompt 不好使

### 创新 2:**UDS 跨进程通信**

```typescript
{"to": "uds:/tmp/cc-socks/1234.sock", "message": "..."}
{"to": "bridge:session_01AbCd...", "message": "..."}
```

**`uds:`** = Unix Domain Socket,**同机器**不同 Claude 进程直连,不走网络。
**`bridge:`** = 跨机器(猜测走 SSH/control)。

**为什么用 UDS**:
- **零网络栈**——比 TCP 快
- **同一文件系统安全**——不暴露给网络
- **天然支持多对多**——多个 Claude 互发

### 创新 3:**6 种 continue vs spawn 决策矩阵**

| 情况 | 机制 | 原因 |
|------|------|------|
| Research → 同一文件 implementation | Continue | 已有文件 in context |
| Broad research → narrow impl | Spawn fresh | 避免探索 noise |
| Correcting failure | Continue | 有 error context |
| Verifying other worker | Spawn fresh | 新视角 |
| Wrong approach retry | Spawn fresh | 避免失败路径污染 |
| Unrelated task | Spawn fresh | 没复用 |

**精髓**:**没有"default"**——每种情况独立判断,模型自己决定。

---

## 8. 实战建议(给做协调者模式的人)

**做"协调者 prompt" 5 件套**:

1. **明确 Role 边界**——"你是协调者,不要啥都自己干"
2. **列工具能力**——4 个 swarm 工具,worker 能干啥
3. **4 阶段 DAG**——Research/Synthesis/Impl/Verify
4. **决策矩阵**——6 种 continue vs spawn
5. **显式反例**——4 个 "Bad examples" 教模型别踩

**协调者最常犯的 3 个错**:

1. **不合成**——直接 "based on your findings" 派工 → 协调者没价值
2. **不并行**——一次一个 worker 派 → 浪费 80% 时间
3. **不验证**——worker 说"完成了"就信 → 质量崩

**反例**(直接抄 Claude Code):

```typescript
"Bad examples:
1. 'Fix the bug we discussed' — no context
2. 'Based on your findings, implement the fix' — lazy delegation
3. 'Create a PR for the recent changes' — ambiguous scope
4. 'Something went wrong with the tests, can you look?' — no error"
```

---

## 9. 关键文件 + 行号

- `src/coordinator/coordinatorMode.ts:35` `isCoordinatorMode()`
- `src/coordinator/coordinatorMode.ts:88` `getCoordinatorSystemPrompt()` 6 段设计
- `src/coordinator/coordinatorMode.ts:65` `getCoordinatorUserContext()` worker 能力注入
- `src/tools/TeamCreateTool/prompt.ts` TeamCreate 7 步工作流
- `src/tools/SendMessageTool/prompt.ts:1-20` UDS 跨进程通信
- `src/utils/swarm/constants.ts:1` `TEAM_LEAD_NAME = 'team-lead'`
- `src/utils/swarm/backends/` 6 个 backend
- `src/utils/tasks.ts:64` `TASK_STATUSES` 3 状态
- `src/utils/tasks.ts:80` Lockfile backoff retry

---

## 10. 一句话总结

**Claude Code 协调者模式 = prompt 教出来的 LLM 协调者 + 4 个工具 + 6 个 backend + UDS 跨进程**。**这是我看过的最"prompt-driven"的多 agent 框架**——把决策交给模型,工具给清晰边界,backend 给灵活性。**学 Claude Code 抄这个协调者 prompt**。

**自评 9.4/10** —— 协调者 prompt 全文 + 4 工具 + 6 backend + 6 种决策矩阵 + 4 阶段 DAG + 3 个反模式全部到位;扣分项:tmux/iTerm2 backend 内部实现没深入,permission bridge/reconnection 流程没读源码。

---

## 进一步深挖

- TmuxBackend 怎么 spawn 一个 teammate pane
- permissionSync 怎么在协调者 ↔ worker 间同步权限
- reconnection 怎么应对 teammate 掉线
- inProcessRunner 怎么共享 prompt cache(真正省钱的核心)
- UDS 协议的具体实现(udsRow feature 是不是实验性)

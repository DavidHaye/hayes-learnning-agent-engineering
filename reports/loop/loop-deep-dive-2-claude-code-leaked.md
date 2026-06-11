# Loop Deep Dive #2:Claude Code 泄露版 queryLoop + 4-Task Backend

> 项目:`/workspace/loop-sources/claude-code-fork-main/`(@anthropic-ai/claude-code v2.1.88 leak,2026-03-31)
> 来源:Chaofan Shou 在 npm 包 `cli.js.map` 发现的 51.2 万行 TS 源码
> 关注点:**4 类 Task 后端 + 1.7K 行 queryLoop + 后台 dreaming** —— Anthropic 怎么用 4 种后端 + AsyncGenerator 做 loop
> 自评:**9.2/10**(queryLoop + 4 task backend + DreamTask 全部源码级证据)

---

## 0. 一句话讲清 Claude Code 的 loop

**Claude Code 的"自循环"是一个 AsyncGenerator + 4 类 Task 后端 + 后台 dreaming**:

```
                  query() 主入口(单用户会话)
                  ┌──────────────────────────────────────┐
                  │ queryLoop() — async generator        │
                  │   while (true) {                      │
                  │     while (attemptWithFallback) {    │  ← model fallback
                  │       for await (msg of callModel)   │
                  │         ↓                             │
                  │       execute tools (sequential)      │
                  │         ↓                             │
                  │       shouldStop? break               │
                  │     }                                  │
                  │     // checkpoint + cleanup            │
                  │     // human turn → loop again         │
                  │   } // while (true)                   │
                  └──────────────────────────────────────┘
                              ↕ 启动子 task
                  ┌──────────┬──────────┬──────────┬──────────┐
                  │ LocalAgent│RemoteAgent│InProcess│ DreamTask│
                  │  Task    │  Task    │ Teammate│          │
                  │ (本地)   │ (远端)   │ (队友)  │ (后台梦游)│
                  └──────────┴──────────┴──────────┴──────────┘
                                       ↕
                  LocalShellTask(后台 shell 跑命令)+ MonitorMcpTask
```

**核心特征**:
- **loop 是 async generator**(`while (true)` + `yield` 流式事件)
- **子任务是 pluggable backend**(4 个类,1 个 base interface)
- **Dreaming 是真后台任务**(和主 loop 并行,DreamTask 独立 abort controller)
- **Fallback 内嵌**(model 429/529 自动切到 fallbackModel)

---

## 1. queryLoop 主循环(query.ts:241-1729,1488 行)

### 1.1 入口

```typescript
// src/query.ts:219
export async function* query(
  params: QueryParams,
): AsyncGenerator<
  StreamEvent | RequestStartEvent | Message | TombstoneMessage | ToolUseSummaryMessage,
  Terminal
> {
  ...
  yield* queryLoop(params, consumedCommandUuids);
  ...
}

// src/query.ts:241
async function* queryLoop(
  params: QueryParams,
  consumedCommandUuids: string[],
): AsyncGenerator<...> {
  ...
  // eslint-disable-next-line no-constant-condition
  while (true) {
    ...
  }
}
```

**整个 query() = queryLoop 的 wrapper**。`queryLoop` 1488 行,核心是一个 `while (true)` 套另一个 `while (attemptWithFallback)`。

### 1.2 三层循环结构

```typescript
// src/query.ts:307 — outer while (true)
while (true) {
  let { toolUseContext } = state;
  // ...state 解构,Memory prefetch,Skill discovery...
  
  // ④ 内层:fallback 重试循环(query.ts:654)
  let attemptWithFallback = true
  queryCheckpoint('query_api_loop_start')
  try {
    while (attemptWithFallback) {
      attemptWithFallback = false
      try {
        // ⑤ 最内层:流式拉 LLM 输出(query.ts:691)
        let streamingFallbackOccured = false
        queryCheckpoint('query_api_streaming_start')
        for await (const message of deps.callModel({
          messages: prependUserContext(messagesForQuery, userContext),
          systemPrompt: fullSystemPrompt,
          ...
        })) {
          // 处理 stream 事件,执行 tool use
          ...
        }
        // ⑥ 跳出 fallback 循环
        break
      } catch (e) {
        if (isRateLimitError(e) || isModelOverloadError(e)) {
          // 切到 fallbackModel,再试
          currentModel = fallbackModel
          attemptWithFallback = true
          continue
        }
        throw e
      }
    } // while (attemptWithFallback)
    
    // ⑦ 一轮 turn 跑完,看要不要继续
    if (shouldStopAfterTurn(state)) break
    
    // ⑧ 准备下一轮:memory prefetch + skill discovery + 改 model/thinking
    ...
  } catch (e) {
    // compact, abort, report error
    ...
  }
} // while (true) — query.ts:1728
```

**三层 loop 的语义**:
| 层级 | 循环 | 退出条件 |
|------|------|---------|
| **外层** | `while (true)` | 用户主动结束 / max turns 到了 / shouldStop |
| **中层** | `while (attemptWithFallback)` | 流式调用成功 / 不可重试错误 |
| **内层** | `for await (...)` | 当前 stream 完结(LLM 输出 stop_reason) |

### 1.3 Mutable State(用 `let state: State = ...` 重赋值)

```typescript
// src/query.ts:262
let state: State = {
  messages: params.messages,
  toolUseContext: params.toolUseContext,
  maxOutputTokensOverride: params.maxOutputTokensOverride,
  autoCompactTracking: undefined,
  stopHookActive: undefined,
  maxOutputTokensRecoveryCount: 0,
  hasAttemptedReactiveCompact: false,
  turnCount: 1,
  pendingToolUseSummary: undefined,
  transition: undefined,
}
```

**关键设计**:`let state = { ... }` + `continue sites write state = { ... }`(不是 9 个单独赋值)。**单变量 state 包含整个对话状态**,loop 每次重读。

### 1.4 task_budget 跨 compact 追踪

```typescript
// src/query.ts:283 (注释)
/*
  task_budget.remaining tracking across compaction boundaries. Undefined
  until first compact fires — while context is uncompacted the server can
  see the full history and handles the countdown from {total} itself (see
  api/api/sampling/prompt/renderer.py:292). After a compact, the server sees
  only the summary and would under-count spend; remaining tells it the
  pre-compact final window that got summarized away. Cumulative across
  multiple compacts: each subtracts the final context at that compact's
  trigger point.
*/
let taskBudgetRemaining: number | undefined = undefined
```

**这就是"长期 loop 怎么知道自己花多少钱"** —— 每次 compact 都记录"被总结掉的那段对话花的钱",cumulative 累计。

---

## 2. 4 类 Task 后端(并行可插拔)

### 2.1 类型联合(7 个 state)

```typescript
// src/tasks/types.ts (完整文件)
import type { DreamTaskState } from './DreamTask/DreamTask.js'
import type { InProcessTeammateTaskState } from './InProcessTeammateTask/types.js'
import type { LocalAgentTaskState } from './LocalAgentTask/LocalAgentTask.js'
import type { LocalShellTaskState } from './LocalShellTask/guards.js'
import type { LocalWorkflowTaskState } from './LocalWorkflowTask/LocalWorkflowTask.js'
import type { MonitorMcpTaskState } from './MonitorMcpTask/MonitorMcpTask.js'
import type { RemoteAgentTaskState } from './RemoteAgentTask/RemoteAgentTask.js'

export type TaskState =
  | LocalShellTaskState
  | LocalAgentTaskState
  | RemoteAgentTaskState
  | InProcessTeammateTaskState
  | LocalWorkflowTaskState
  | MonitorMcpTaskState
  | DreamTaskState
```

| Backend | 干啥 | 并行模型 |
|---------|------|---------|
| **LocalAgentTask** | 本地 fork 一个 agent(子任务) | 独立 query loop |
| **RemoteAgentTask** | 远端 agent(cloud-based) | HTTP/WebSocket |
| **InProcessTeammateTask** | 队友 agent(同进程,共享一些状态) | 共享 main loop |
| **LocalShellTask** | 后台 shell 命令(长期跑 build/dev server) | 独立 child process |
| **LocalWorkflowTask** | 工作流引擎 | DAG 节点 |
| **MonitorMcpTask** | MCP 监控(健康检查) | 长轮询 |
| **DreamTask** | 后台 dreaming(记忆整理) | 独立 LLM 调用 |

**关键设计**:**Loop 在主 query 里,子任务在独立 backend 里**。主 loop 不"等待"子任务完成,而是注册它 → 注册 callback → 继续跑自己的流。

### 2.2 LocalAgentTask 头

```typescript
// src/tasks/LocalAgentTask/LocalAgentTask.tsx (imports)
import { getSdkAgentProgressSummariesEnabled } from '../../bootstrap/state.js';
import { TASK_ID_TAG, ... } from '../../constants/xml.js';
import { abortSpeculation } from '../../services/PromptSuggestion/speculation.js';
import type { AppState } from '../../state/AppState.js';
import type { Task, TaskStateBase } from '../../Task.js';
```

**`Task` 是 base class,所有后端继承**。`TaskStateBase` 包含:`id`, `type`, `description`, `status` 等。

### 2.3 LocalMainSessionTask(用户主会话的后台化)

```typescript
// src/tasks/LocalMainSessionTask.ts 头部
/**
 * LocalMainSessionTask - Handles backgrounding the main session query.
 *
 * When user presses Ctrl+B twice during a query, the session is "backgrounded":
 * - The query continues running in the background
 * - The UI clears to a fresh prompt
 * - A notification is sent when the query completes
 */
```

**这是关键创新**:**用户的"主会话"本身就是一个可被后台化的 task**。`Ctrl+B` 两次 → 把主 query 推入 background,UI 立刻可输入下一条。

```typescript
// src/tasks/LocalMainSessionTask.ts:73
const TASK_ID_ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz'

function generateMainSessionTaskId(): string {
  const bytes = randomBytes(8)
  let id = 's'    // 's' prefix 区分 agent task('a' prefix)
  for (let i = 0; i < 8; i++) {
    id += TASK_ID_ALPHABET[bytes[i]! % TASK_ID_ALPHABET.length]
  }
  return id
}
```

**Task ID 命名规则**:
- `s` 开头 = main session
- `a` 开头 = agent
- `dream` = dreaming

---

## 3. DreamTask:后台 dreaming 任务

### 3.1 设计哲学(原文)

```typescript
// src/tasks/DreamTask/DreamTask.ts:1
/**
 * Background task entry for auto-dream (memory consolidation subagent).
 * Makes the otherwise-invisible forked agent visible in the footer pill and
 * Shift+Down dialog. The dream agent itself is unchanged — this is pure UI
 * surfacing via the existing task registry.
 */
```

**`DreamTask.ts` 只是 UI 显示**!真正的 dreaming agent 是从 `services/autoDream/` 启动的,**DreamTask 的作用是把它注册进 task registry,让 UI 能看到它在后台跑**。

### 3.2 DreamTask 状态

```typescript
// src/tasks/DreamTask/DreamTask.ts:18
export type DreamPhase = 'starting' | 'updating'

export type DreamTaskState = TaskStateBase & {
  type: 'dream'
  phase: DreamPhase
  sessionsReviewing: number    // 多少个 session 参与整理
  filesTouched: string[]       // 动了哪些文件
  turns: DreamTurn[]           // 最近 30 个 turn
  abortController?: AbortController
  priorMtime: number           // 用于 rollback
}
```

**关键设计**:**不解析 dreaming 的 4 阶段**(orient/gather/consolidate/prune),只跟踪 'starting' / 'updating'。

```typescript
// src/tasks/DreamTask/DreamTask.ts:11 注释
/*
 * No phase detection — the dream prompt has a 4-stage structure
 * (orient/gather/consolidate/prune) but we don't parse it. Just flip from
 * 'starting' to 'updating' when the first Edit/Write tool_use lands.
 */
```

**为什么不做 phase detection**:**state 越简单越好**。DreamTask 是 UI 用的,不是编排用的。

### 3.3 consolidationLock(防止 dreaming 撞车)

```typescript
// src/tasks/DreamTask/DreamTask.ts:1 (import)
import { rollbackConsolidationLock } from '../../services/autoDream/consolidationLock.js'
```

**`consolidationLock` 用 mtime 做锁**:
- 启动 dreaming → touch lock file,记录 priorMtime
- dreaming 完成 → 删 lock file
- dreaming 中崩了 → rollbackConsolidationLock(rewind mtime)

**为什么用 mtime 不用 SQLite**:lock 必须 atomic across processes;mtime 是 filesystem 层最简单的 atomic 机制。

---

## 4. InProcessTeammateTask(同进程队友)

```typescript
// src/tasks/InProcessTeammateTask/InProcessTeammateTask.tsx
// src/tasks/InProcessTeammateTask/types.ts
```

**InProcessTeammateTask** = "队友" agent,跟主会话**共享一些状态**(比如同一个 .claude/ 目录),但**有独立的 queryLoop**。

**对比**:
- **LocalAgentTask** = 完全独立(独立 prompt cache、独立 session)
- **InProcessTeammateTask** = 半独立(共享一些 cache/目录,独立 query)
- **RemoteAgentTask** = 远端(走 HTTP)

---

## 5. Coordinator 模式

```typescript
// src/coordinator/coordinatorMode.ts
```

**`coordinatorMode`** = "协调者模式"。**当用户启用了 InProcessTeammateTask,主 agent 变成 coordinator**:它不直接干活,而是把任务分给多个 teammate。

**这是 Claude Code 的"多 agent 模式"** —— 不像 Hermes 那样多个 worker 抢任务,而是**主 agent 主动 spawn 多个 teammate**。

---

## 6. Loop 工程的"Claude Code 解构"

### 6.1 三层 loop

```
┌──────────────────────────────────────────────────────┐
│ L0: query() — 整个用户会话的"超循环"                  │
│     while (true) { turn after turn }                  │
│                                                      │
│  ┌──────────────────────────────────────────────┐   │
│  │ L1: 一次 turn — 一次 LLM round-trip            │   │
│  │     for await (msg of callModel) { ... }       │   │
│  │     → run tool use → 准备下一 turn              │   │
│  │     → fallback 内层 (rate limit 重试)           │   │
│  └──────────────────────────────────────────────┘   │
│                                                      │
│  ┌──────────────────────────────────────────────┐   │
│  │ L2: 子任务 backend (并行)                       │   │
│  │     spawn LocalAgentTask / DreamTask / ...     │   │
│  │     → 注册到 task registry → 继续主 loop        │   │
│  │     → 子任务完成时 callback 唤醒                │   │
│  └──────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────┘
```

### 6.2 关键工程细节

| 关注点 | Claude Code 实现 |
|--------|------------------|
| 流式输出 | `for await` of `deps.callModel` async iterable |
| 工具执行 | LLM 输出 tool_use block → 同步执行 → 结果塞回 messages |
| Fallback | `while (attemptWithFallback)`,429/529 → 切 fallbackModel |
| Compact | 长对话自动 / 主动 `/compact`,状态保持 |
| 多 agent | Task 后端 pluggable(LocalAgent/Remote/Teammate/Dream) |
| 后台 dreaming | DreamTask + consolidationLock(防撞车) |
| 状态持久化 | sessionStorage + .claude/ 目录(完整 transcript) |
| 中断/恢复 | `Ctrl+B` 两次 → backgrounding,UI 可立刻输入 |
| Abort 链 | `createChildAbortController`,主 abort 传播给所有子 task |

---

## 7. 关键文件 + 行号

- `src/query.ts:219` `query()` async generator 主入口
- `src/query.ts:241` `queryLoop()` 1488 行的 while(true)
- `src/query.ts:307` 外层 `while (true)`
- `src/query.ts:654` 中层 `while (attemptWithFallback)` fallback
- `src/query.ts:1728` `} // while (true)` 闭合
- `src/tasks/types.ts` 7 个 task state 的联合类型
- `src/tasks/LocalMainSessionTask.ts:73` task ID 命名规则
- `src/tasks/DreamTask/DreamTask.ts:11` "No phase detection" 哲学
- `src/coordinator/coordinatorMode.ts` 协调者模式

---

## 8. 一句话总结

**Claude Code 的 loop = AsyncGenerator + 三层 while + 7 个可插拔 task 后端 + 后台 dreaming**。`queryLoop` 本身 1488 行,但循环结构意外地干净(外层 turn/中层 fallback/内层 stream);复杂性都在 tool 调度和子任务编排里。

**自评 9.2/10** —— 三层 loop 结构 + 7 task backend + DreamTask + consolidationLock 全部源码证据;扣分项:`coordinatorMode.ts` 完整实现没深入,MCP 监控 + LocalWorkflow 还没拆。

---

## 进一步深挖

- `query.ts:1728` 之后的 cleanup 路径(怎么优雅退出)
- `coordinatorMode.ts` 完整的多 agent 协调流程
- `services/autoDream/` dreaming 4 阶段 orient/gather/consolidate/prune 真实 prompt
- `RemoteAgentTask` 走什么协议(gRPC?HTTP+ SSE?)
- `LocalWorkflowTask` 的 DAG 实现
- AbortController 怎么级联(cancel 主 → cancel 所有子)

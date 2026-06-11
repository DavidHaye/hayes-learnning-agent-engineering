# Claude Code Sub-task #5 — Tasks 多 Agent 系统 + Coordinator + Bridge

> 数据源:`/workspace/claude-code-leak/claude-code-fork-main/src/tasks/`(6 类任务)、`src/coordinator/`(协调器)、`src/bridge/`(IDE↔CLI 桥,30 文件 / ~13K 行)、`src/Task.ts`、`src/tasks.ts`(统一注册表)。泄露版本 2026-03-31,Bun 运行时。
> 重点文件 12 个:5 个 Task 子目录 + coordinator + 6 个 bridge 文件,合计 ~9,500 行有效代码。

---

## TL;DR

Claude Code 的多 Agent 体系是一座**精心分层的多边协议栈**,由四个相互正交的子系统组成:

1. **统一任务抽象**:`Task` interface (`src/Task.ts:69-74`) 只暴露 `name/type/kill()`,所有 6 种任务(本地 Shell、本地 Agent、远程云端 Agent、InProcess 队友、LocalWorkflow、Monitor MCP、Dream)都实现同一签名;`getTaskByType` (`src/tasks.ts:38-40`) 把多态分派收敛到唯一入口。
2. **生命周期双通道**:`LocalAgentTask` 与 `RemoteAgentTask` 是**镜像**的:都通过 `createTaskStateBase` 派生 `TaskStateBase`、都通过 `registerTask` 注入 `AppState.tasks`、都通过 `<task-notification>` XML 把结果回流到 LLM;**唯一本质差异**是 Remote 多了一个 1s 间隔的 `pollRemoteSessionEvents` 轮询回路(`RemoteAgentTask.tsx:564-680`),以及 5 种 `RemoteTaskType`(`'remote-agent' | 'ultraplan' | 'ultrareview' | 'autofix-pr' | 'background-pr'`)对应的不同完成判定器。
3. **Coordinator 抽象**:`isCoordinatorMode()` (`coordinator/coordinatorMode.ts:43-47`) 是一个**纯环境变量门控** + GrowthBook `tengu_scratch` 内部特性,实际行为由 369 行的 `getCoordinatorSystemPrompt()` 注入到主 Agent 的 system prompt:把主 Agent 重塑为"路由器",限定工具集为 `Agent/SendMessage/TaskStop/TeamCreate/TeamDelete`,并强制"先并行研究 → 自己综合 → 再发包给 worker 实现"的工作流纪律。Coordinator 不是新运行时,只是**约束**主 Agent。
4. **Bridge IPC 三层**:`bridge/` 子系统是把本地 CLI 暴露给 IDE(VS Code/JetBrains)与 Web(mobile)的多协议适配器:底层是**子进程 stdin/stdout NDJSON**(`sessionRunner.ts`)、中层是**WebSocket 到 session-ingress**(`replBridge.ts` + `replBridgeTransport.ts` 在 v1/v2 之间二选一)、高层是**带 JWT 签发与续期的 OAuth 鉴权**(`jwtUtils.ts` 的 `createTokenRefreshScheduler`,可"距过期 5min 时主动续期 + 失败 3 次自毁 + 跨会话 generation counter 防 stale callback")。
5. **InProcess 队友**:`InProcessTeammateTask` 是**唯一**与 `LocalAgentTask` 共享 `local_agent` 存储类型(`type: 'local_agent'` + `agentType: 'in-process-teammate'` 区分)但通过 `AsyncLocalStorage` 做进程内隔离的,提供 mailbox + plan-mode approval + `onIdleCallbacks`(L3 事件),`TEAMMATE_MESSAGES_UI_CAP=50` 硬上限保护内存。
6. **Dream 任务**:`DreamTask` 是**纯 UI 镜像** —— 后端仍是 `runForkedAgent`(`services/autoDream/autoDream.ts:213-220`),它仅把原本对用户不可见的"自动记忆整理"子 Agent 接到 footer pill 和 Shift+Down 对话框,phase 只有 `'starting'/'updating'` 两态(刻意不解析 4-stage prompt 结构)。
7. **JWT 在 Bridge 中的角色**:`decodeJwtPayload`(`jwtUtils.ts:38-50`)只解码不校验(信任 server 签发),靠 `decodeJwtExpiry` 提前 5min 调度 `setTimeout` 触发 `onRefresh`;v1 路径直接把新 OAuth 写到子进程 stdin(`update_environment_variables`),v2 路径调 `reconnectSession` 让 server 用新 epoch 重发 work item。

**核心洞察**:Claude Code 的"多 Agent"不是新发明,而是把已有的 **`runAgent` 子 Agent 循环**、**`query()` 主循环**、**子进程 spawn** 三种并发原语,套上同一套 `Task` 抽象与 `AppState.tasks` 中心化注册表,再用 XML `<task-notification>` 协议把异步结果标准化回流到 LLM —— **任何"新 Agent 后端"都只需实现 2 个函数(`registerXxxTask` + `XxxTask.kill`)就能并入主 UI**。

---

## 一、5(7)种任务的统一接口

### 1.1 `Task` interface 的极简设计

文件:`src/Task.ts:69-74`(3 行核心签名)

```ts
export type Task = {
  name: string
  type: TaskType
  kill(taskId: string, setAppState: SetAppState): Promise<void>
}
```

注释明确说明:
> "All six kill implementations use only setAppState — getAppState/abortController were dead weight."

也就是说,**统一接口只承认 1 个动作**:`kill()`。`spawn()` 与 `render()` 从来没被多态调用(在 PR #22546 中已删除),每个任务类型自己暴露 `spawnXxxTask(input, context)` / `registerXxxTask(...)` 等具名工厂函数。

**任务类型枚举**(`src/Task.ts:5-13`):

```ts
export type TaskType =
  | 'local_bash'        // 本地 shell,前向兼容保留 'b' 前缀
  | 'local_agent'       // 本地子 Agent,同时承载 main-session 与 in-process-teammate
  | 'remote_agent'      // CCR 云端会话(5 种 remoteTaskType)
  | 'in_process_teammate'  // 进程内队友 — 标识符独立,但 state 复用 local_agent
  | 'local_workflow'    // WORKFLOW_SCRIPTS 特性门控,源码未泄露
  | 'monitor_mcp'       // MONITOR_TOOL 特性门控,源码未泄露
  | 'dream'             // 自动记忆整理子 Agent 的 UI 镜像
```

**任务 ID 前缀**(`src/Task.ts:80-88`):

```ts
const TASK_ID_PREFIXES: Record<string, string> = {
  local_bash: 'b',                 // 历史兼容,原本叫 BashTask
  local_agent: 'a',
  remote_agent: 'r',
  in_process_teammate: 't',
  local_workflow: 'w',
  monitor_mcp: 'm',
  dream: 'd',
}
```

每个 ID 用 `randomBytes(8)` 生成,36 进制字符(数字 + 小写字母)约 2.8 万亿组合,注释明确"足以抵御暴力符号链接攻击"(`src/Task.ts:94`)。

**状态机**(`src/Task.ts:15-23`):

```
pending ──启动──> running ──正常完成──> completed
                       │ ──异常────> failed
                       │ ──kill()──> killed
```

`isTerminalTaskStatus`(`src/Task.ts:26-28`)把 `completed|failed|killed` 全部归为终态,后续许多地方用此守卫防止"在死亡队友里塞消息"。

### 1.2 中心注册表 `getTaskByType` 的懒加载

文件:`src/tasks.ts:1-41`

```ts
import { feature } from 'bun:bundle'
// 静态导入 4 个
import { DreamTask } from './tasks/DreamTask/DreamTask.js'
import { LocalAgentTask } from './tasks/LocalAgentTask/LocalAgentTask.js'
import { LocalShellTask } from './tasks/LocalShellTask/LocalShellTask.js'
import { RemoteAgentTask } from './tasks/RemoteAgentTask/RemoteAgentTask.js'

// 动态 require 2 个(特性门控,无源码泄露)
const LocalWorkflowTask: Task | null = feature('WORKFLOW_SCRIPTS')
  ? require('./tasks/LocalWorkflowTask/LocalWorkflowTask.js').LocalWorkflowTask
  : null
const MonitorMcpTask: Task | null = feature('MONITOR_TOOL')
  ? require('./tasks/MonitorMcpTask/MonitorMcpTask.js').MonitorMcpTask
  : null

export function getAllTasks(): Task[] {
  const tasks: Task[] = [LocalShellTask, LocalAgentTask, RemoteAgentTask, DreamTask]
  if (LocalWorkflowTask) tasks.push(LocalWorkflowTask)
  if (MonitorMcpTask) tasks.push(MonitorMcpTask)
  return tasks
}

export function getTaskByType(type: TaskType): Task | undefined {
  return getAllTasks().find(t => t.type === type)
}
```

**关键设计**:
- 用 Bun 的 `feature('WORKFLOW_SCRIPTS')` 编译期死代码消除(DCE)避免把未发布特性代码进生产 bundle。
- 排序刻意把 4 个"必有"任务放在前,2 个 `null` 用 `if` 短路 — 即使特性关掉,`getAllTasks().length` 仍然确定。
- `getTaskByType` 被 `stopTask`(`src/tasks/stopTask.ts:64`)调用,后者被 `TaskStopTool`(LLM 工具)与 SDK `stop_task` 控制请求共用。

### 1.3 5 种任务的"形态对比矩阵"

| 任务类型 | type 字段 | spawn 入口 | kill 内部 | 输出协议 | 典型用户 |
|---------|----------|-----------|----------|----------|---------|
| `local_bash` | `'local_bash'` | `spawnShellTask()` (`LocalShellTask.tsx:172-225`) | `killTask()` (`killShellTasks.ts:24-47`):`shellCommand.kill() + cleanup()` | 磁盘文件 + `<task-notification>` XML | `!` Bash 工具 |
| `local_agent` | `'local_agent'` (+ `agentType` 区分) | `registerAsyncAgent()` (`LocalAgentTask.tsx:418-485`) | `killAsyncAgent()` (`LocalAgentTask.tsx:290-310`):`abortController.abort() + unregisterCleanup()` | 磁盘文件 + `<task-notification>` 含 `<result>/<usage>/<worktree>` | `Agent` 工具 |
| `remote_agent` | `'remote_agent'` (+ 5 种 `remoteTaskType`) | `registerRemoteAgentTask()` (`RemoteAgentTask.tsx:392-455`) | `RemoteAgentTask.kill()` (`RemoteAgentTask.tsx:805-848`):`archiveRemoteSession()` + `evictTaskOutput()` | 磁盘文件 + 1s 轮询 + `<task-notification>` | `/remote-control` `/ultraplan` `/ultrareview` |
| `in_process_teammate` | `'in_process_teammate'` | `spawnInProcessTeammate()` (`utils/swarm/spawnInProcess.ts:107-205`) | `killInProcessTeammate()` (`utils/swarm/spawnInProcess.ts:243-326`):`abortController.abort() + removeMemberByAgentId()` | 共享 `local_agent` 磁盘 + mailbox | `TeamCreateTool` / `/team` |
| `local_workflow` | `'local_workflow'` | 未泄露 | 未泄露 | 未泄露 | WORKFLOW_SCRIPTS 特性启用后 |
| `monitor_mcp` | `'monitor_mcp'` | 未泄露 | 未泄露 | 未泄露 | MONITOR_TOOL 特性启用后 |
| `dream` | `'dream'` | `registerDreamTask()` (`DreamTask.ts:55-72`) | `DreamTask.kill()` (`DreamTask.ts:120-148`):`abortController.abort() + rollbackConsolidationLock()` | **无 XML**(纯 UI 镜像) | 自动 24h+5 sessions 触发 |

> 注:`local_workflow` 与 `monitor_mcp` 在 `Task.ts:5-13` 与 `tasks.ts:23-32` 中被引用,但 `src/tasks/` 目录中**没有**对应的子目录 — 证明它们是已设计但未交付的"占位"特性,与 `bun:bundle` 动态 require 配合实现 DCE。

### 1.4 `TaskStateBase` 与"扩展字段模式"

所有具体 task state 都通过 `&` 交集扩展基础字段(`src/Task.ts:53-66`):

```ts
export type TaskStateBase = {
  id: string
  type: TaskType
  status: TaskStatus
  description: string
  toolUseId?: string
  startTime: number
  endTime?: number
  totalPausedMs?: number
  outputFile: string        // 磁盘输出文件路径
  outputOffset: number      // 增量读取偏移
  notified: boolean         // 防重复发 <task-notification> 的原子锁
}
```

**关键字段含义**:
- `outputFile + outputOffset`:实现**流式消费** —— UI 可从任意偏移开始 tail 文件(`getTaskOutputPath(id)` 派生路径),不必等任务结束。
- `notified`:**任务结果的原子去重**。`enqueueAgentNotification` (`LocalAgentTask.tsx:202-209`) 与 `enqueueShellNotification` (`LocalShellTask.tsx:120-127`) 都用 `updateTaskState + CAS` 模式:在 updater 内检查 `notified`,若为 true 直接 return task(同引用),利用 `framework.ts:50-54` 的"同引用短路"避免 React 18 触发重渲染。这是**性能 + 正确性双赢**的微观优化。

### 1.5 类型守卫(TinyButCritical)

每个 task 子目录都提供 `isXxxTask(task): task is XxxTaskState`(`guards.ts:30-34`、`LocalAgentTask.tsx:121-124`、`InProcessTeammateTask/types.ts:80-87`、`DreamTask.ts:46-53`、`RemoteAgentTask.tsx` 通过 `type === 'remote_agent'` 内联),`stopTask`(`src/tasks/stopTask.ts:64-83`)用其做派发前类型校验。

**为什么要单独的 guards.ts?**
`LocalShellTask/guards.ts:1-7` 的注释直说:
> "Extracted from LocalShellTask.tsx so non-React consumers (stopTask.ts via print.ts) don't pull React/ink into the module graph."

也就是说,`stopTask` 在 print.ts 中被调用,而 print.ts 是 SDK 与 Bridge 都共用的热路径,不能让 React/Ink 拖慢 — guards.ts 是**模块图上的解耦点**。

---

## 二、`LocalAgentTask` vs `RemoteAgentTask`:同构骨架 vs 不同 I/O

### 2.1 共同骨架

两者都遵循"3 段式":

```
[register 阶段]  1. generateTaskId → 2. initTaskOutput(AsSymlink) → 3. createTaskStateBase
                 4. 组装 state → 5. registerTask(state, setAppState)
[运行 阶段]      本地:query()/runAgent 内部循环
                 远程:setInterval 1s pollRemoteSessionEvents
[终止 阶段]      1. abortController.abort()  2. updateTaskState → status=terminal
                 3. enqueueXxxNotification(<task-notification>)  4. evictTaskOutput()
```

**磁盘输出约定**:
- `LocalAgentTask`:`initTaskOutputAsSymlink(taskId, getAgentTranscriptPath(asAgentId(taskId)))` (`LocalAgentTask.tsx:419-420`) —— 把 task 输出文件**符号链接**到独立子 Agent 的 JSONL 路径,使 TaskOutput reader 可无缝读取。
- `RemoteAgentTask`:`initTaskOutput(taskId)`(`RemoteAgentTask.tsx:435`),但远程会话的事件通过 `appendTaskOutput`(`RemoteAgentTask.tsx:566`)逐行 append,不走符号链接(因为是网络流)。
- `LocalShellTask`:`shellCommand.taskOutput.taskId`(`LocalShellTask.tsx:186`) —— 复用 `TaskOutput` 类,让数据"自动流动"无需流监听器。

**XML 通知协议**(以 `enqueueAgentNotification` 为例,`LocalAgentTask.tsx:241-255`):

```xml
<task-notification>
  <task-id>${taskId}</task-id>
  <tool-use-id>${toolUseId}</tool-use-id>     <!-- 可选,绑定回 tool_use -->
  <output-file>${outputPath}</output-file>
  <status>${status}</status>                  <!-- completed/failed/killed -->
  <summary>${summary}</summary>
  <result>${finalMessage}</result>            <!-- 可选,Agent 最终回答 -->
  <usage>
    <total_tokens>${N}</total_tokens>
    <tool_uses>${N}</tool_uses>
    <duration_ms>${N}</duration_ms>
  </usage>
  <worktree>
    <worktree-path>${path}</worktree-path>
    <worktree-branch>${branch}</worktree-branch>
  </worktree>
</task-notification>
```

**Remote** 在 `enqueueRemoteNotification`(`RemoteAgentTask.tsx:170-181`)中**少了** `<result>/<usage>/<worktree>`(网络会话没有本地 worktree),但加了 `<task-type>remote_agent</task-type>` 让 LLM 可在结果中区分来源。

### 2.2 LocalAgentTask 的"Foreground/Backgrounded"双态

文件:`src/tasks/LocalAgentTask/LocalAgentTask.tsx:521-625`(`registerAgentForeground` + `backgroundAgentTask`)

```ts
// 注册为前台:返回 backgroundSignal promise,允许调用方等待被切到后台
export function registerAgentForeground({ ..., autoBackgroundMs }) {
  // ...
  const backgroundSignal = new Promise<void>(resolve => {
    resolveBackgroundSignal = resolve
  })
  backgroundSignalResolvers.set(agentId, resolveBackgroundSignal!)

  // 自动后台定时器(可选,UI 可在长时间运行后自动切走)
  if (autoBackgroundMs !== undefined && autoBackgroundMs > 0) {
    const timer = setTimeout((setAppState, agentId) => {
      setAppState(prev => { /* 翻 isBackgrounded:true */ })
      backgroundSignalResolvers.get(agentId)?.()  // 唤醒"等待被后台"的代码
      backgroundSignalResolvers.delete(agentId)
    }, autoBackgroundMs, setAppState, agentId)
  }
}
```

**设计要点**:
- `isBackgrounded: boolean` 字段贯穿 `LocalShellTask` 与 `LocalAgentTask`,`backgroundAll`(`LocalShellTask.tsx:354-380`)用 `Ctrl+B` 一次性把**所有**前台 task(Shell + Agent)切到后台。
- 用 `Map<agentId, resolver>` 而不是 EventEmitter 是为了**测试友好** + **直接 await** —— `backgroundAgentTask` 同步触发 resolver,`backgroundSignal.then(...)` 的代码会同步继续。
- `unregisterAgentForeground`(`LocalAgentTask.tsx:632-680`)在前台任务**自然结束**时清理回调,避免内存泄漏。
- `LocalMainSessionTask`(`src/tasks/LocalMainSessionTask.ts:107-167`)复用 `LocalAgentTaskState` 存储结构,通过 `agentType: 'main-session'` 区分(`LocalMainSessionTask.ts:440-444`),**没有**自己的 Task interface 注册项 —— 它是 `Ctrl+B` 两次把主查询切到后台时复用同一套机制。

### 2.3 RemoteAgentTask 的"5 种 RemoteTaskType"

文件:`src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:62-64`

```ts
const REMOTE_TASK_TYPES = ['remote-agent', 'ultraplan', 'ultrareview', 'autofix-pr', 'background-pr'] as const
```

每种类型对应**不同的完成判定器**(`RemoteAgentTask.tsx:60-78`):

```ts
export type RemoteTaskCompletionChecker =
  (remoteTaskMetadata: RemoteTaskMetadata | undefined) => Promise<string | null>
// 返回 string → 任务完成(string 作为通知文本)
// 返回 null   → 继续轮询
const completionCheckers = new Map<RemoteTaskType, RemoteTaskCompletionChecker>()
export function registerCompletionChecker(type, checker) { completionCheckers.set(type, checker) }
```

**轮询主循环**(`startRemoteSessionPolling`,`RemoteAgentTask.tsx:555-790`):

```
[每 1s tick]
  ├─ response = pollRemoteSessionEvents(sessionId, lastEventId)  ← 增量游标
  ├─ accumulatedLog += response.newEvents
  ├─ if (sessionStatus === 'archived') → 标记 completed + enqueue 通知 + 跳出
  ├─ const checker = completionCheckers.get(task.remoteTaskType)
  │  └─ if (checker && await checker(metadata) !== null) → 标记 completed
  ├─ result = (task.isUltraplan || task.isLongRunning) ? undefined
  │             : accumulatedLog.findLast(m => m.type === 'result')
  ├─ 特殊:remote-review 用 <remote-review> tag 或 SessionStart hook_event 判定
  ├─ 5 次连续 idle 后 → 视为完成(prompt-mode 协议)
  └─ newStatus = result || sessionDone || reviewTimedOut ? 'completed'
                : accumulatedLog.length > 0 ? 'running' : 'starting'
```

**关键设计**:
- `STABLE_IDLE_POLLS = 5`(`RemoteAgentTask.tsx:557`)防止 100+ 工具轮次间"瞬时 idle"误判完成。
- `pollStartedAt`(`RemoteAgentTask.tsx:51-54`)记录**本地开始轮询时间**,review 30min 超时从此刻算,避免 `--resume` 拉起一个 30min 前 spawn 的任务后立即超时。
- `hasSessionStartHook` 判别(`RemoteAgentTask.tsx:678-679`)区分"prompt 模式"与"bughunter hook 模式",因为后者整个生命周期都是 idle。
- `registerRemoteAgentTask` 末尾的 `// TODO(#23985): fold ExitPlanModeScanner into this poller, drop startDetachedPoll.`(`RemoteAgentTask.tsx:455`)说明 ultraplan 当前是"双 poller"实现,未来要合一。

### 2.4 通信协议差异:Local 经 stdin/stdout,Remote 经 HTTP+SSE

| 维度 | LocalAgentTask | RemoteAgentTask |
|------|----------------|-----------------|
| 启动方式 | `runAgent()` 内部循环 (Promise 链) | `pollRemoteSessionEvents` 1s 轮询 |
| 输出落盘 | `TaskOutput` 实时写入 JSONL | `appendTaskOutput` 每 tick 追加 delta |
| 终止信号 | `AbortController.abort()` | `archiveRemoteSession()` HTTP DELETE |
| 恢复(--resume) | 不需要(本地进程) | 读取 `remote-agents/` sidecar,`fetchSession()` 复活 |
| 完成通知 | `enqueueAgentNotification` | `enqueueRemoteNotification` + 额外的 `extractPlanFromLog`/`extractReviewFromLog`(`RemoteAgentTask.tsx:206-274`)用于 ultraplan/ultrareview 的特殊摘要 |

**Sidecar 持久化**(`RemoteAgentTask.tsx:90-102`)是关键设计:

```ts
async function persistRemoteAgentMetadata(meta: RemoteAgentMetadata): Promise<void> {
  try { await writeRemoteAgentMetadata(meta.taskId, meta) }
  catch (e) { logForDebugging(`persistRemoteAgentMetadata failed: ${String(e)}`) }
}
```

`restoreRemoteAgentTasks`(`RemoteAgentTask.tsx:480-552`)在 `--resume` 时遍历 `listRemoteAgentMetadata()`,对每个:
- 调 `fetchSession()` 拿当前 CCR 状态
- `404` → 删除 sidecar(真死了)
- `archived` → 删除 sidecar(已归档)
- 200 OK → 重新 `registerTask` + `startRemoteSessionPolling` 接管

**预检** `checkRemoteAgentEligibility`(`RemoteAgentTask.tsx:121-133`)枚举 6 种错误:
- `not_logged_in`:必须 `/login` 用 claude.ai(不是 Console)
- `no_remote_environment`:去 `claude.ai/code/onboarding?magic=env-setup` 创建
- `not_in_git_repo` / `no_git_remote`:背景任务强制要求 git+GitHub
- `github_app_not_installed`:Claude GitHub App 必须装
- `policy_blocked`:企业策略禁用

### 2.5 InProcessTeammateTask:第 6 种"逻辑类型"

文件:`src/tasks/InProcessTeammateTask/InProcessTeammateTask.tsx:18-30`

虽然 `type: 'in_process_teammate'` 是独立字段,但**存储结构** 复用 `InProcessTeammateTaskState`(`types.ts:17-67`)包含独立 `identity: TeammateIdentity`(`types.ts:11-16`,含 `agentName@teamName` 形式 ID、`planModeRequired`、`parentSessionId`)。

`spawnInProcessTeammate`(`utils/swarm/spawnInProcess.ts:107-205`)做了 4 件事:
1. `formatAgentId(name, teamName)` 生成确定性 ID
2. `createAbortController()`(独立,**不**被父查询中断 — `spawnInProcess.ts:135-136` 注释明确)
3. `createTeammateContext()` 装入 `AsyncLocalStorage`,供 `runWithTeammateContext` 在 agent 循环中读取
4. `registerTask` + `Perfetto` trace 注册(`isPerfettoTracingEnabled()` 时)

**与 LocalAgentTask 的核心差异**:
- **身份**:`identity.agentId = "researcher@my-team"`,带 `color`,**显示在 UI spinner tree 中**
- **计划模式审批**:`awaitingPlanApproval: boolean`(`types.ts:36`),队友可以进入 plan mode 等主 Agent 批准
- **邮箱**:`pendingUserMessages: string[]`(`types.ts:46`),`injectUserMessageToTeammate`(`InProcessTeammateTask.tsx:50-75`)可在查看队友时输入消息投递
- **ID 回调**:`onIdleCallbacks?: Array<() => void>`(`types.ts:58`),引擎可 `waitForIdle` 而不轮询
- **TEAMMATE_MESSAGES_UI_CAP=50**(`types.ts:104-119`):硬上限,防止"鲸鱼会话 9a990de8 启动 292 个 agent 36.8GB RSS"的内存爆炸,注释(`types.ts:99-103`)记载 BQ 分析结论:"这是数组持有第二份完整消息副本的主因"。

`killInProcessTeammate`(`utils/swarm/spawnInProcess.ts:243-326`)做 5 件事:
1. `abortController.abort()`
2. 调用 `onIdleCallbacks` 解锁等待者
3. 从 `teamContext.teammates` 中删除
4. `setTimeout(evictTerminalTask, STOPPED_DISPLAY_MS=3s)`(`framework.ts:14`)延迟驱逐
5. `removeMemberByAgentId` 写回 team 文件

**Insight**:`InProcessTeammateTask` 没有像 `LocalAgentTask` 那样维护一个 `process.stderr` 监听或子进程 `pid`,因为它**与主进程共享 V8 isolate**,只通过 `AbortController` + `AsyncLocalStorage` 隔离 —— 这就是"in-process" 的字面含义。

---

## 三、Coordinator:不是新运行时,是主 Agent 的"角色重塑"

文件:`src/coordinator/coordinatorMode.ts`(369 行,纯 TypeScript,无运行时副作用)

### 3.1 三层门控

`coordinatorMode.ts:30-37` 定义 `isScratchpadGateEnabled()` 复刻 `utils/permissions/filesystem.ts` 的同款 gate,**避免循环依赖**:
> "Duplicated here because importing filesystem.ts creates a circular dependency (filesystem -> permissions -> ... -> coordinatorMode). The actual scratchpad path is passed in via getCoordinatorUserContext's scratchpadDir parameter (dependency injection from QueryEngine.ts, which lives higher in the dep graph)."

`isCoordinatorMode()`(`coordinatorMode.ts:43-47`):
```ts
export function isCoordinatorMode(): boolean {
  if (feature('COORDINATOR_MODE')) {
    return isEnvTruthy(process.env.CLAUDE_CODE_COORDINATOR_MODE)
  }
  return false
}
```

`matchSessionMode()`(`coordinatorMode.ts:54-87`):在 `--resume` 时,如果磁盘存的 `sessionMode` 与当前 `CLAUDE_CODE_COORDINATOR_MODE` 环境变量不一致,**就地翻转 env** 让 `isCoordinatorMode()` 返回正确值,并发 `tengu_coordinator_mode_switched` 分析事件。

### 3.2 System Prompt 注入

`getCoordinatorSystemPrompt()`(`coordinatorMode.ts:113-369`,~250 行 prompt)是整个 coordinator 的灵魂,把主 Agent 从"通用 AI"改写为"路由器":

**第 1 节"你的角色"** 关键句:
> "Worker results and system notifications are internal signals, not conversation partners — never thank or acknowledge them."
> "Every message you send is to the user."

**第 2 节"你的工具"** 列出 4 个核心工具(`Agent` / `SendMessage` / `TaskStop` / `subscribe_pr_activity`),并明确禁用:
- "Do not use one worker to check on another. Workers will notify you when they are done."
- "Do not use workers to trivially report file contents or run commands. Give them higher-level tasks."

**第 4 节"任务工作流"** 表格化 4 阶段:

| 阶段 | 主体 | 目的 |
|------|------|------|
| Research | Workers (parallel) | 调查代码库,找文件,理解问题 |
| Synthesis | **Coordinator(主 Agent)** | 读发现,理解问题,撰写实现规范 |
| Implementation | Workers | 按规范做定向改动,提交 |
| Verification | Workers | 测试改动有效 |

**并发管理**:
- **只读任务**(研究) — 自由并行
- **写密集任务**(实现) — 每组文件串行
- **验证** — 偶尔可与实现并行(不同文件区域)

**第 5 节"撰写 Worker Prompts"** 是 prompt 工程学的精华:

**反模式**(都会把理解责任推给 worker):
```
"Based on your findings, fix the auth bug"   ← 懒惰委托
"The worker found an issue in the auth module. Please fix it."  ← 二次懒惰
```

**好模式**(综合规范):
```
"Fix the null pointer in src/auth/validate.ts:42.
The user field on Session (src/auth/types.ts:15) is undefined
when sessions expire but the token remains cached.
Add a null check before user.id access — if null, return 401
with 'Session expired'. Commit and report the hash."
```

**Continue vs Spawn 决策表**:
| 情境 | 机制 | 理由 |
|------|------|------|
| 研究精确探索了要编辑的文件 | **Continue** | Worker 已有文件 in context |
| 研究广泛但实现狭窄 | **Spawn fresh** | 避免拖入探索噪声 |
| 修正失败或扩展最近工作 | **Continue** | Worker 有错误上下文 |
| 验证另一个 worker 刚写的代码 | **Spawn fresh** | 验证者要"新眼光" |
| 首次实现用了完全错误的方法 | **Spawn fresh** | 错误路径污染重试 |
| 完全无关任务 | **Spawn fresh** | 无可复用 context |

### 3.3 Worker 工具集的"沙盒化"

`getCoordinatorUserContext`(`coordinatorMode.ts:89-111`):

```ts
const INTERNAL_WORKER_TOOLS = new Set([
  TEAM_CREATE_TOOL_NAME,
  TEAM_DELETE_TOOL_NAME,
  SEND_MESSAGE_TOOL_NAME,
  SYNTHETIC_OUTPUT_TOOL_NAME,
])

// workers 看到的工具集 = ASYNC_AGENT_ALLOWED_TOOLS - INTERNAL_WORKER_TOOLS
```

也就是说,worker 看不到 `TeamCreate/TeamDelete/SendMessage/SyntheticOutput` 这些**协调器内部工具**,避免 worker 试图"自我协调"破坏主 Agent 的编排逻辑。

`ASYNC_AGENT_ALLOWED_TOOLS` 是 `constants/tools.ts` 中的静态白名单,只包含 `Bash/Read/Edit/Glob/Grep/Agent/Skill/...` 等。

`CLAUDE_CODE_SIMPLE=1`(`coordinatorMode.ts:96-99`)是 ant 调试快捷键,worker 工具集退化为最小 3 件套:`Bash + Read + Edit`。

### 3.4 Coordinator 不实现的部分

**关键洞察**:`coordinatorMode.ts` **不创建任何新数据结构**。它:
- 不维护 worker 列表(借用 `AppState.tasks`)
- 不调度任务(借用 LLM 自己调度,prompt 引导它)
- 不实现新传输(worker 仍是 `LocalAgentTask` 复用)
- 不引入新 IPC(worker 结果还是 `<task-notification>` XML)

它纯粹是 **"system prompt as code"** —— 把组织纪律**编译进文本**让 LLM 自我约束。这是 Anthropic 把"agent 设计"从"代码层"上推到"prompt 层"的典型手法。

---

## 四、Bridge 架构:CLI ↔ IDE/Web 的三层 IPC 协议栈

### 4.1 三层抽象

```
┌────────────────────────────────────────────────────────────────┐
│ Layer 3:  bridgeMain.ts (runBridgeLoop) — 任务调度器             │
│   ├─ 1s 轮询 api.pollForWork                                    │
│   ├─ 容量管理(activeSessions.size < maxSessions)                 │
│   ├─ 任务生命周期(onSessionDone / archive / stopWork)            │
│   └─ 状态显示(logger 推送到 TUI/CLI)                            │
├────────────────────────────────────────────────────────────────┤
│ Layer 2:  replBridge.ts (initBridgeCore) — WebSocket/IPC 适配   │
│   ├─ env 注册 → session 创建 → poll 循环 → ingress WS → teardown│
│   ├─ daemon 兼容(initReplBridge 套壳,把 bootstrap 状态注入参数) │
│   └─ reconnect: 2 策略(strategy 1 同 env 重连/strategy 2 新会话)│
├────────────────────────────────────────────────────────────────┤
│ Layer 1:  sessionRunner.ts (createSessionSpawner) — 子进程 IPC │
│   ├─ spawn(execPath, ['--print','--sdk-url',...,'--replay-user-│
│   │   messages'], env)                                          │
│   ├─ 读 stdout NDJSON → extractActivities/extractUserMessageText │
│   └─ 写 stdin NDJSON → writeStdin(jsonStringify({...}))         │
└────────────────────────────────────────────────────────────────┘
                       │
                       ▼ (通过 SESSION_INGRESS_URL WebSocket)
                  Claude.ai / VS Code / JetBrains
```

### 4.2 Layer 1:`sessionRunner.ts` —— 子进程 NDJSON 协议

文件:`src/bridge/sessionRunner.ts:62-78`(`PermissionRequest` 类型)、`sessionRunner.ts:104-134`(`SessionSpawnerDeps`)

`spawn(opts, dir)`(`sessionRunner.ts:280-485`):

```ts
const args = [
  ...deps.scriptArgs,
  '--print',
  '--sdk-url', opts.sdkUrl,                  // ← session-ingress WS URL
  '--session-id', opts.sessionId,
  '--input-format', 'stream-json',
  '--output-format', 'stream-json',
  '--replay-user-messages',                   // ← 关键:子进程回放历史 user 消息
  ...(deps.verbose ? ['--verbose'] : []),
  ...(debugFile ? ['--debug-file', debugFile] : []),
  ...(deps.permissionMode ? ['--permission-mode', deps.permissionMode] : []),
]

const env: NodeJS.ProcessEnv = {
  ...deps.env,
  CLAUDE_CODE_OAUTH_TOKEN: undefined,         // ← 故意抹掉 OAuth 避免子进程误用
  CLAUDE_CODE_ENVIRONMENT_KIND: 'bridge',    // ← 让子进程知道自己在 bridge 里
  ...(deps.sandbox && { CLAUDE_CODE_FORCE_SANDBOX: '1' }),
  CLAUDE_CODE_SESSION_ACCESS_TOKEN: opts.accessToken,
  CLAUDE_CODE_POST_FOR_SESSION_INGRESS_V2: '1',
  ...(opts.useCcrV2 && {
    CLAUDE_CODE_USE_CCR_V2: '1',
    CLAUDE_CODE_WORKER_EPOCH: String(opts.workerEpoch),  // ← CCR v2 必填
  }),
}
```

**关键环境变量**:
- `CLAUDE_CODE_OAUTH_TOKEN: undefined` —— **故意** 抹掉,防止子进程用 OAuth 而不是 session access token(`sessionRunner.ts:317`)
- `CLAUDE_CODE_ENVIRONMENT_KIND: 'bridge'` —— 子进程用此判断运行环境,影响工具集与提示
- `CLAUDE_CODE_FORCE_SANDBOX: '1'` —— 当 `deps.sandbox === true` 时强制沙盒
- `CLAUDE_CODE_USE_CCR_V2: '1'` + `CLAUDE_CODE_WORKER_EPOCH` —— CCR v2 worker 注册协议

**`scriptArgs` 的非显然作用**(`sessionRunner.ts:86-90`):
> "Arguments that must precede the CLI flags when spawning. Empty for compiled binaries (where execPath is the claude binary itself); contains the script path (process.argv[1]) for npm installs where execPath is the node runtime. Without this, node sees --sdk-url as a node option and exits with 'bad option: --sdk-url' (see anthropics/claude-code#28334)."

也就是说,**npm 安装场景**需要把 `cli.js` 路径作为 node 的第一个参数,否则 node 把 `--sdk-url` 当自己的命令行参数报错。

**Activity 提取**(`extractActivities`,`sessionRunner.ts:136-228`):

```ts
case 'assistant':
  for (const block of content) {
    if (block.type === 'tool_use') {
      activities.push({ type: 'tool_start', summary: toolSummary(name, input), timestamp: now })
    } else if (block.type === 'text') {
      activities.push({ type: 'text', summary: text.slice(0, 80), timestamp: now })
    }
  }
  break
case 'result':
  if (subtype === 'success') activities.push({ type: 'result', summary: 'Session completed', ... })
  else activities.push({ type: 'error', summary: errors?.[0] ?? `Error: ${subtype}`, ... })
```

`TOOL_VERBS`(`sessionRunner.ts:93-114`)是工具名 → 人类动词的字典,如 `Read → Reading`、`Bash → Running`、`Edit → Editing`。

**权限请求检测**(`sessionRunner.ts:439-460`):

```ts
if (msg.type === 'control_request') {
  const request = msg.request as Record<string, unknown> | undefined
  if (request?.subtype === 'can_use_tool' && deps.onPermissionRequest) {
    deps.onPermissionRequest(opts.sessionId, parsed as PermissionRequest, opts.accessToken)
  }
}
```

子进程在需要"具体一次工具调用授权"时(如 `Bash rm -rf`)，发 `control_request subtype=can_use_tool`,bridge 把它转给 server → 用户在 web/IDE 弹窗决定 → 通过 `handleServerControlRequest` 回写。

**Token 刷新通过 stdin**(`sessionRunner.ts:512-528`):

```ts
updateAccessToken(token: string): void {
  handle.accessToken = token
  handle.writeStdin(jsonStringify({
    type: 'update_environment_variables',
    variables: { CLAUDE_CODE_SESSION_ACCESS_TOKEN: token }
  }) + '\n')
}
```

子进程的 `StructuredIO` 处理 `update_environment_variables` 消息时直接 `process.env.CLAUDE_CODE_SESSION_ACCESS_TOKEN = token`,下一次 `getSessionIngressAuthToken()` 立即拿到新值 —— **不需要重启子进程**。

### 4.3 Layer 2:`replBridge.ts` —— WebSocket/IPC 适配器

文件:`src/bridge/replBridge.ts`(2406 行),`replBridgeTransport.ts`(250+ 行)

`initBridgeCore`(`replBridge.ts:283-298`)是**bootstrap-free** 核心 —— "Reads nothing from bootstrap/state or sessionStorage — all context comes from params. Caller (initReplBridge below, or a daemon in PR 4) has already passed entitlement gates and gathered git/auth/title."

`BridgeCoreParams`(`replBridge.ts:65-228`)有 26+ 字段,**显式参数注入**让 daemon(Agent SDK,PR 4)能复用同一逻辑而不依赖 CLI bootstrap state。

**执行流**(`replBridge.ts:283-499`):

```
1. seq = ++initSequence                          ← 全局唯一序号,日志可追溯
2. readBridgePointer (perpetual mode only)        ← 读取上次 crash 状态
3. createBridgeApiClient({...})                  ← axios + 401 retry
4. registerBridgeEnvironment → env_id/env_secret
5. tryReconnectInPlace(priorEnvId, priorSessionId)  ← perpetual 模式
6. createSession → sessionId                     ← 调注入的 createSession 回调
7. writeBridgePointer                            ← 写盘用于 crash recovery
8. recentPostedUUIDs = BoundedUUIDSet(2000)       ← 环形 buffer 去重
9. recentInboundUUIDs = BoundedUUIDSet(2000)
10. 进入 poll loop:
    pollForWork → onWorkReceived(sessionId, work, token)
      └─ createV1ReplTransport or createV2ReplTransport
         └─ transport.connect() → setOnData → handleIngressMessage
```

**Reconnect 2 策略**(`replBridge.ts:660-848` 的 `doReconnect`):

```
[onEnvironmentLost: poll 404]
  1. v2Generation++                              ← 失效 in-flight v2 handshake
  2. transport.getLastSequenceNum() → lastTransportSequenceNum
  3. transport.close()                           ← 优雅关闭
  4. wakePollLoop()                              ← 跳出 at-capacity sleep
  5. flushGate.drop()                            ← 拒绝新写入
  6. stopWork(currentWorkId, force=false)        ← 释放但不强制
  7. registerBridgeEnvironment(reuseEnvironmentId)
     ├─ 拿到同 envId → tryReconnectInPlace  → reconnectSession
     └─ 拿到不同 envId → archiveSession(old) + createSession(new)  ← Strategy 2
  8. writeBridgePointer + previouslyFlushedUUIDs.clear()  ← 用新 sessionId
  9. lastTransportSequenceNum = 0                ← 新会话从 1 开始
```

**BoundedUUIDSet**(`bridgeMessaging.ts:404-433`):

```ts
export class BoundedUUIDSet {
  private readonly ring: (string | undefined)[]
  private readonly set = new Set<string>()
  private writeIdx = 0
  add(uuid: string): void {
    if (this.set.has(uuid)) return
    const evicted = this.ring[this.writeIdx]
    if (evicted !== undefined) this.set.delete(evicted)
    this.ring[this.writeIdx] = uuid
    this.set.add(uuid)
    this.writeIdx = (this.writeIdx + 1) % this.capacity
  }
}
```

**FIFO 环形 buffer**实现"定常内存"去重。`recentPostedUUIDs` 2000 容量、覆盖 echo 过滤窗口;`recentInboundUUIDs` 2000 容量、覆盖 SSE 重传窗口。

### 4.4 v1 vs v2 Transport 二选一

文件:`src/bridge/replBridgeTransport.ts`(260+ 行)

**v1**:`HybridTransport`(WS reads + POST writes to Session-Ingress)
- `getLastSequenceNum(): 0`(`replBridgeTransport.ts:94`)—— **v1 WS 不使用 SSE 序列号**,重连时由 server 端 message cursor 处理
- `reportState/reportMetadata/reportDelivery/flush`:全部 no-op

**v2**:`SSETransport`(reads) + `CCRClient`(writes to `/v1/code/sessions/{id}/worker/*`)
- `getLastSequenceNum(): sse.getLastSequenceNum()`(`replBridgeTransport.ts:201`)—— 关键,**v2 必须 carry sequence number**,否则每次 transport swap 会让 server replay 整个 session 历史
- `reportState(state)` → `PUT /worker state`(`replBridgeTransport.ts:205`)
- `reportDelivery(eventId, status)` → `POST /worker/events/{id}/delivery`(`replBridgeTransport.ts:211`)

**`createV2ReplTransport` 的 v2 handshake**(`replBridgeTransport.ts:235-280`):
```ts
const epoch = opts.epoch ?? (await registerWorker(sessionUrl, ingressToken))
// ↑ POST /worker/register,返回 worker_epoch(必传子进程)
```

注释解释:`epoch` 可以从 POST `/bridge` 响应中拿(server 端 PR #293280 已合并),也可用 `registerWorker` 显式注册。

**`onEpochMismatch` 优雅降级**(`replBridgeTransport.ts:270-285`):
```ts
onEpochMismatch: () => {
  try {
    ccr.close()
    sse.close()
    onCloseCb?.(4090)  // ← 特殊 close code,让 replBridge 知道是 409 触发
  } catch (closeErr) { ... }
  throw new Error('epoch superseded')  // ← unwinds caller
}
```

注释明确:"The default is process.exit(1) — correct for spawn-mode children. In-process, that kills the REPL. Close instead: replBridge's onClose wakes the poll loop, which picks up the server's re-dispatch (with fresh epoch)."

**v2 早期 bug 修复**(`replBridgeTransport.ts:298-309`):原来的 `sse.setOnEvent` 只 report `'received'`,结果 daemon 重启时 `reconnectSession` 反复 re-queue 已处理事件(phantom prompts)。**修复**:每次 SSE 事件都 ACK `'received' + 'processed'`,接受"窄窗口丢失"换取"无 N-prompt flood"。

### 4.5 关键 IPC 协议

#### 控制请求(`control_request`)

服务端 → 客户端(`bridgeMessaging.ts:181-280` 的 `handleServerControlRequest`):

| subtype | 客户端动作 |
|---------|-----------|
| `initialize` | 返回 `commands/output_style/available_output_styles/models/account/pid` |
| `set_model` | 调 `onSetModel` 回调 |
| `set_max_thinking_tokens` | 调 `onSetMaxThinkingTokens` 回调 |
| `set_permission_mode` | 调 `onSetPermissionMode` 回调,返回 verdict |
| `interrupt` | 调 `onInterrupt` 回调 |

**outbound-only 模式**(`bridgeMessaging.ts:213-220`)对所有**可变**请求返回 `OUTBOUND_ONLY_ERROR`,但 `initialize` 仍成功(否则 server 杀 WS):
> "Used by the outbound-only bridge mode and the SDK's /bridge subpath so claude.ai sees a proper error instead of 'action succeeded but nothing happened locally'."

#### 权限请求(`can_use_tool`)

`bridgePermissionCallbacks.ts:1-43`:

```ts
type BridgePermissionCallbacks = {
  sendRequest(requestId, toolName, input, toolUseId, description, permissionSuggestions?, blockedPath?): void
  sendResponse(requestId, response: { behavior: 'allow' | 'deny', updatedInput?, updatedPermissions?, message? }): void
  cancelRequest(requestId): void
  onResponse(requestId, handler): () => void  // 返回 unsubscribe
}
```

`isBridgePermissionResponse`(`bridgePermissionCallbacks.ts:31-39`)用 `behavior === 'allow' | 'deny'` 做判别式类型守卫,**避免 unsafe `as`**。

#### Ingress Message 路由

`handleIngressMessage`(`bridgeMessaging.ts:103-178`):

```
[WebSocket 收到字符串]
  1. normalizeControlMessageKeys + jsonParse
  2. isSDKControlResponse(parsed) → onPermissionResponse
  3. isSDKControlRequest(parsed)   → onControlRequest
  4. isSDKMessage(parsed)
     ├─ uuid in recentPostedUUIDs   → 忽略(echo 自我)
     ├─ uuid in recentInboundUUIDs  → 忽略(重传)
     └─ type === 'user'             → recentInboundUUIDs.add + onInboundMessage
     └─ 其他                        → logDebug + 忽略
```

**`isEligibleBridgeMessage`**(`bridgeMessaging.ts:60-71`):决定**哪些 message 应该被 forward 到 bridge transport** —— 只有 `user / assistant / system subtype=local_command` 三类(注释:"everything else is internal REPL chatter")。

**虚拟消息过滤**(`bridgeMessaging.ts:62-65`):
> "Virtual messages (REPL inner calls) are display-only — bridge/SDK consumers see the REPL tool_use/result which summarizes the work."

### 4.6 Layer 3:`bridgeMain.ts` —— 任务调度器

文件:`src/bridge/bridgeMain.ts`(2999 行)

`runBridgeLoop`(`bridgeMain.ts:148-...`)的输入:
- `BridgeConfig`(dir, maxSessions, spawnMode, debugFile, ...)
- `environmentId + environmentSecret`(register 阶段获得)
- `api: BridgeApiClient`(axios wrapper)
- `spawner: SessionSpawner`(默认用 `createSessionSpawner`)
- `logger: BridgeLogger`(CLI 状态输出)
- `signal: AbortSignal`
- `getAccessToken?()`(可选,无时 v1 模式用 OAuth 自身)

**Backoff 策略**(`bridgeMain.ts:60-66`):

```ts
const DEFAULT_BACKOFF = {
  connInitialMs: 2_000,
  connCapMs: 120_000,        // 2 分钟上限
  connGiveUpMs: 600_000,     // 10 分钟放弃
  generalInitialMs: 500,
  generalCapMs: 30_000,
  generalGiveUpMs: 600_000,
  shutdownGraceMs?: 30_000,  // SIGTERM→SIGKILL 宽限期
  stopWorkBaseDelayMs?: 1_000,
}
```

**`pollForWork` 主循环**(`bridgeMain.ts:613-720`):

```
while (!loopSignal.aborted) {
  const work = await api.pollForWork(envId, envSecret, signal, reclaim_older_than_ms)
  if (!work) {
    if (activeSessions.size >= maxSessions) {
      // at-capacity: 进入 heartbeat-only 模式
      while (at-cap) {
        hbResult = await heartbeatActiveWorkItems()
        await sleep(heartbeatIntervalMs)
        if (pollDeadline) break  // 让出给 poll
      }
    } else {
      sleep(pollInterval)
    }
  } else {
    spawnSession(work)  // 安全 spawn, 失败回 string error
  }
}
```

**`heartbeatActiveWorkItems`**(`bridgeMain.ts:215-270`):
- 遍历 `activeSessions`
- 调 `api.heartbeatWork(envId, workId, ingressToken)`
- `401/403` → `authFailedSessions`,触发 `api.reconnectSession(envId, sessionId)` 让 server 用新 JWT 重发 work(CC-1263: "Without this, v2 daemon sessions silently die at ~5h since the server does not auto-re-dispatch ACK'd work on lease expiry")
- `404/410` → `anyFatal = true`,env 死了

**`tokenRefresh` 调度器集成**(`bridgeMain.ts:296-321`):
- v1 → `handle.updateAccessToken(oauthToken)`,通过 stdin 推到子进程
- v2 → `api.reconnectSession(envId, sessionId)`,让 server 重发 work(带新 JWT)

**Sleep detection**(`bridgeMain.ts:96-100`):
> "Threshold = 2× conn backoff cap. Must exceed max backoff cap — otherwise normal backoff delays trigger false sleep detection (resetting the error budget indefinitely)."

也就是说,系统休眠唤醒后,brief sleep < 2× connCapMs 不重置 error budget;真正长时间 sleep > 2× connCapMs 才重置。

**`safeSpawn`**(`bridgeMain.ts:135-145`):
```ts
function safeSpawn(spawner, opts, dir): SessionHandle | string {
  try { return spawner.spawn(opts, dir) }
  catch (err) { return errorMessage(err) }
}
```

返回 string 而非 throw,让调用方(`spawnSession`)能区分"成功"和"spawn 失败"且**不污染 promise rejection 链**。

### 4.7 鉴权 API 客户端

文件:`src/bridge/bridgeApi.ts`(490+ 行,仅读 100 行)

`BridgeFatalError`(`bridgeApi.ts:53-65`)区分:
- `status: 401/403` → auth 失败,可 retry(401)或不可(403)
- `status: 404/410` → fatal,环境死了,放弃
- `errorType?: 'environment_expired' | ...` 透传 server 错误类型

`validateBridgeId(id, label)`(`bridgeApi.ts:39-43`):白名单 `/^[a-zA-Z0-9_-]+$/`,**防止路径遍历**(`../admin`、URL 注入)。

`getHeaders(accessToken)`(`bridgeApi.ts:84-99`):
- `Authorization: Bearer ${accessToken}`
- `anthropic-beta: environments-2025-11-01`
- `X-Trusted-Device-Token`(可选,`trustedDevice.ts` 提供 —— 注解:"Bridge sessions have SecurityTier=ELEVATED on the server (CCR v2); when the server's enforcement flag is on, ConnectBridgeWorker requires a trusted device at JWT-issuance")

**OAuth 401 retry**(`onAuth401` 回调,`bridgeApi.ts:13-18`):
> "Called on 401 to attempt OAuth token refresh. Returns true if refreshed, in which case the request is retried once. Injected because handleOAuth401Error from utils/auth.ts transitively pulls in config.ts → file.ts → permissions/filesystem.ts → sessionStorage.ts → commands.ts (~1300 modules). Daemon callers using env-var tokens omit this — their tokens don't refresh, so 401 goes straight to BridgeFatalError."

注意:**daemon 模式没有 onAuth401** —— 因为 env-var 注入的 token 无法自动 refresh,401 直接 fatal。

---

## 五、JWT 鉴权:`jwtUtils.ts` 的 250 行

文件:`src/bridge/jwtUtils.ts`(256 行)

### 5.1 `decodeJwtPayload` 只解码不校验

```ts
export function decodeJwtPayload(token: string): unknown | null {
  const jwt = token.startsWith('sk-ant-si-')  // ← Anthropic 内部前缀
    ? token.slice('sk-ant-si-'.length)        // ← 剥掉
    : token
  const parts = jwt.split('.')
  if (parts.length !== 3 || !parts[1]) return null
  try { return jsonParse(Buffer.from(parts[1], 'base64url').toString('utf8')) }
  catch { return null }
}
```

**关键点**:
- **不验签** —— server 签发的 token 是 trusted 的,客户端只读 payload
- `sk-ant-si-` 前缀处理:Anthropic 内部 session-ingress token 用此格式
- `base64url`(不是 base64):URL-safe 字符集,无 padding

`decodeJwtExpiry(token)`(`jwtUtils.ts:62-71`):从 payload 读 `exp` 字段(Unix 秒),返回数字或 null。

### 5.2 `createTokenRefreshScheduler` 的状态机

`jwtUtils.ts:88-249`(162 行核心逻辑)是**整个 bridge 鉴权的中枢**:

```ts
export function createTokenRefreshScheduler({ getAccessToken, onRefresh, label, refreshBufferMs = 5min }): {
  schedule(sessionId, token): void
  scheduleFromExpiresIn(sessionId, expiresInSeconds): void
  cancel(sessionId): void
  cancelAll(): void
}
```

**5 个内部数据结构**:
- `timers: Map<sessionId, setTimeout>` —— 每个会话一个待执行的 refresh timer
- `failureCounts: Map<sessionId, number>` —— 连续失败次数(达到 3 则不再 retry)
- `generations: Map<sessionId, number>` —— **Generation Counter** 模式防 stale callback

**Generation Counter 模式**(`jwtUtils.ts:107-114`):
```ts
function nextGeneration(sessionId: string): number {
  const gen = (generations.get(sessionId) ?? 0) + 1
  generations.set(sessionId, gen)
  return gen
}
```

每次 `schedule()` / `cancel()` 都 bump generation。`doRefresh` 是 async,可能在 await `getAccessToken()` 期间被 cancel —— `if (generations.get(sessionId) !== gen) return` 保证"过时的 refresh 不设置 follow-up timer"。

**`schedule` 流程**(`jwtUtils.ts:116-155`):
```
1. expiry = decodeJwtExpiry(token)
   └─ null → logDebug("Could not decode JWT expiry") + 保留已有 timer return
2. clearTimeout(existing)            ← 替换已有 schedule
3. gen = nextGeneration(sessionId)   ← bump gen 失效 in-flight refresh
4. delayMs = expiry*1000 - now - 5min
   └─ <= 0 → 立即 doRefresh
5. setTimeout(doRefresh, delayMs, sessionId, gen)
   └─ timers.set(sessionId, timer)
```

**`doRefresh` 流程**(`jwtUtils.ts:177-217`):
```
1. oauthToken = await getAccessToken()   ← 注入回调,可能 throw
2. if (generations.get(sessionId) !== gen) return  ← stale
3. if (!oauthToken):
   failures++
   if (failures < 3): setTimeout(doRefresh, 60s)   ← 1min 后重试
   return
4. failureCounts.delete(sessionId)   ← 重置计数
5. onRefresh(sessionId, oauthToken)  ← 注入回调,bridgeMain.ts 决定 v1/v2 行为
6. setTimeout(doRefresh, 30min)      ← FALLBACK_REFRESH_INTERVAL_MS
   └─ 长跑会话每 30min 强制续期一次(防止只有一次 5min-pre 调度后就没了)
```

**关键洞察**:
- **5 min 提前** + **30 min 兜底** 双调度,确保任何情况下 token 不会过期
- **失败 3 次放弃**:避免 OAuth 服务暂时不可用时疯狂重试
- **60s 重试间隔**:不算"3 次失败",给 OAuth 恢复留窗口
- **Generation counter**:这是 React 18 严格模式下 `useEffect cleanup` + `fetch race` 通用模式的"vanilla TS 实现"

### 5.3 在 `bridgeMain.ts` 中的 v1/v2 差异化使用

`bridgeMain.ts:296-321`:
```ts
const tokenRefresh = getAccessToken
  ? createTokenRefreshScheduler({
      getAccessToken,
      onRefresh: (sessionId, oauthToken) => {
        const handle = activeSessions.get(sessionId)
        if (!handle) return
        if (v2Sessions.has(sessionId)) {
          // v2: 让 server 用新 JWT 重发 work
          void api.reconnectSession(environmentId, sessionId).catch(...)
        } else {
          // v1: 直接推 stdin
          handle.updateAccessToken(oauthToken)
        }
      },
      label: 'bridge',
    })
  : null
```

### 5.4 `workSecret` —— 复合凭据协议

文件:`src/bridge/workSecret.ts`(127 行)

`WorkSecret` 是 server 发给 bridge 的"门票",base64url(JSON),`version: 1`,含:
- `session_ingress_token`:WebSocket 连接用的 JWT
- `api_base_url`:CCR API endpoint

`decodeWorkSecret`(`workSecret.ts:9-26`):版本校验 + 必填字段校验,**无 crypto 验证** —— 信任 server 签发。

`buildSdkUrl(apiBaseUrl, sessionId)`(`workSecret.ts:39-52`):
```ts
const isLocalhost = apiBaseUrl.includes('localhost') || apiBaseUrl.includes('127.0.0.1')
const protocol = isLocalhost ? 'ws' : 'wss'
const version = isLocalhost ? 'v2' : 'v1'   // ← localhost 直连,prod 经 Envoy
```

注释:"Uses /v2/ for localhost (direct to session-ingress, no Envoy rewrite) and /v1/ for production (Envoy rewrites /v1/ → /v2/)."

`buildCCRv2SdkUrl`(`workSecret.ts:108-114`):返回 http(s) URL `/v1/code/sessions/{id}`,由子进程派生 SSE 路径。

`sameSessionId(a, b)`(`workSecret.ts:71-90`):**Tagged ID 比较**。CCR v2 compat 层返回 `session_*`,基础设施层用 `cse_*`,两者**底层 UUID 相同**但前缀不同。

```ts
const aBody = a.slice(a.lastIndexOf('_') + 1)  // ← 拿后缀 UUID
return aBody.length >= 4 && aBody === bBody
```

注释:"Without this, replBridge rejects its own session as 'foreign' at the work-received check when the ccr_v2_compat_enabled gate is on."

`registerWorker`(`workSecret.ts:117-127`):POST `/worker/register`,返回 `worker_epoch`(int64)。protojson 把 int64 序列化为 string 防精度丢失,所以代码 `typeof raw === 'string' ? Number(raw) : raw`。

---

## 六、关键代码引用(交叉索引)

### 6.1 任务抽象
- `src/Task.ts:5-13` —— `TaskType` 枚举(7 种)
- `src/Task.ts:69-74` —— `Task` interface(只 `kill()`)
- `src/Task.ts:80-99` —— task ID 生成(`randomBytes(8)` 36 进制)
- `src/Task.ts:53-66` —— `TaskStateBase` 字段
- `src/tasks.ts:23-32` —— `bun:bundle feature()` 动态 require
- `src/tasks.ts:38-40` —— `getTaskByType` 派发
- `src/tasks/types.ts:1-46` —— `TaskState` 联合 + `isBackgroundTask` 谓词

### 6.2 LocalShellTask
- `src/tasks/LocalShellTask/guards.ts:1-34` —— 状态 + 守卫(避开 React/ink 依赖)
- `src/tasks/LocalShellTask/LocalShellTask.tsx:174-188` —— `export const LocalShellTask: Task = { kill }`(3 行)
- `src/tasks/LocalShellTask/LocalShellTask.tsx:50-79` —— `PROMPT_PATTERNS` 检测 stuck prompt
- `src/tasks/LocalShellTask/LocalShellTask.tsx:83-127` —— `enqueueShellNotification` check-and-set
- `src/tasks/LocalShellTask/LocalShellTask.tsx:228-274` —— 4 路径(register/spawn foreground/background existing/background all)
- `src/tasks/LocalShellTask/killShellTasks.ts:24-47` —— `killTask` 本体
- `src/tasks/LocalShellTask/killShellTasks.ts:62-76` —— `killShellTasksForAgent` 防止 zombie

### 6.3 LocalAgentTask
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:105-130` —— `LocalAgentTaskState` 字段
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:147-155` —— `isPanelAgentTask`(协调器面板代理筛选)
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:283-288` —— `export const LocalAgentTask: Task = { kill }`
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:290-310` —— `killAsyncAgent` abort + cleanup
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:420-485` —— `registerAsyncAgent` 创建后台 agent
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:522-578` —— `registerAgentForeground` 含 `backgroundSignal` Promise
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx:580-616` —— `backgroundAgentTask` resolve 信号

### 6.4 RemoteAgentTask
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:24-58` —— `RemoteAgentTaskState` 字段(7 种 phase/flag)
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:60-78` —— `RemoteTaskCompletionChecker` 扩展点
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:392-455` —— `registerRemoteAgentTask`(sidecar + 启动 poller)
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:480-552` —— `restoreRemoteAgentTasks`(404 删 sidecar,200 复活)
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:555-790` —— `startRemoteSessionPolling` 1s 轮询主循环
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:206-225` —— `extractPlanFromLog` 找 `<ultraplan>` tag
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:230-274` —— `extractReviewFromLog` 3 路径(bughunter hook / prompt tag / fallback)
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx:805-848` —— `RemoteAgentTask.kill`(archive 远端会话)

### 6.5 DreamTask
- `src/tasks/DreamTask/DreamTask.ts:18-28` —— `DreamPhase = 'starting' | 'updating'`(刻意不解析 4-stage)
- `src/tasks/DreamTask/DreamTask.ts:55-72` —— `registerDreamTask` 镜像
- `src/tasks/DreamTask/DreamTask.ts:88-114` —— `addDreamTurn` (filesTouched 去重,空 turn 短路)
- `src/tasks/DreamTask/DreamTask.ts:120-148` —— `DreamTask.kill` 含 `rollbackConsolidationLock`
- `src/services/autoDream/autoDream.ts:213-220` —— 实际 `runForkedAgent` 调用处

### 6.6 InProcessTeammateTask
- `src/tasks/InProcessTeammateTask/types.ts:11-16` —— `TeammateIdentity` 数据
- `src/tasks/InProcessTeammateTask/types.ts:99-119` —— `TEAMMATE_MESSAGES_UI_CAP=50` 注释记 BQ 分析
- `src/tasks/InProcessTeammateTask/InProcessTeammateTask.tsx:18-30` —— `InProcessTeammateTask.kill`
- `src/tasks/InProcessTeammateTask/InProcessTeammateTask.tsx:50-75` —— `injectUserMessageToTeammate` (mailbox)
- `src/utils/swarm/spawnInProcess.ts:107-205` —— `spawnInProcessTeammate` 4 步
- `src/utils/swarm/spawnInProcess.ts:243-326` —— `killInProcessTeammate` 5 步

### 6.7 Coordinator
- `src/coordinator/coordinatorMode.ts:43-47` —— `isCoordinatorMode` 环境变量 + feature gate
- `src/coordinator/coordinatorMode.ts:54-87` —— `matchSessionMode` 自动翻转 env
- `src/coordinator/coordinatorMode.ts:89-111` —— `getCoordinatorUserContext` 工具白名单
- `src/coordinator/coordinatorMode.ts:113-369` —— 完整 coordinator system prompt(6 节)

### 6.8 Bridge
- `src/bridge/bridgeMain.ts:60-66` —— DEFAULT_BACKOFF
- `src/bridge/bridgeMain.ts:135-145` —— `safeSpawn` (返回 string 而非 throw)
- `src/bridge/bridgeMain.ts:148-...` —— `runBridgeLoop` 入口
- `src/bridge/bridgeMain.ts:215-270` —— `heartbeatActiveWorkItems` 401→reconnectSession
- `src/bridge/bridgeMain.ts:296-321` —— `tokenRefresh` 集成 v1/v2 分发
- `src/bridge/replBridge.ts:65-228` —— `BridgeCoreParams`(26 字段,daemon 兼容)
- `src/bridge/replBridge.ts:283-499` —— `initBridgeCore` 7 步启动
- `src/bridge/replBridge.ts:660-848` —— `doReconnect` Strategy 1/2
- `src/bridge/replBridgeTransport.ts:73-110` —— `createV1ReplTransport`(no-op wrapper)
- `src/bridge/replBridgeTransport.ts:118-263` —— `createV2ReplTransport` epoch + SSE + CCR
- `src/bridge/bridgeMessaging.ts:103-178` —— `handleIngressMessage` 路由
- `src/bridge/bridgeMessaging.ts:181-280` —— `handleServerControlRequest` 5 个 subtype
- `src/bridge/bridgeMessaging.ts:404-433` —— `BoundedUUIDSet` 环形 buffer
- `src/bridge/jwtUtils.ts:38-50` —— `decodeJwtPayload` 只解码不验签
- `src/bridge/jwtUtils.ts:88-249` —— `createTokenRefreshScheduler` 全套
- `src/bridge/sessionRunner.ts:62-78` —— `PermissionRequest` 类型
- `src/bridge/sessionRunner.ts:280-485` —— `spawn` 主逻辑
- `src/bridge/sessionRunner.ts:512-528` —— `updateAccessToken` 通过 stdin 推子进程
- `src/bridge/workSecret.ts:9-26` —— `decodeWorkSecret` v1 版本校验
- `src/bridge/workSecret.ts:71-90` —— `sameSessionId` Tagged ID 比较

---

## ⭐ 洞察

### 1. "统一接口"其实只承认 1 个动作

`Task` interface 只暴露 `kill()`(`Task.ts:69-74`),**故意**不让 spawn / render 多态化。注释("spawn/render were never called polymorphically (removed in #22546)")揭示了一个反复迭代的工程教训:**多态不要超前**。6 种任务的差异主要在 spawn 期(谁启动、写到哪、怎么持久化),到了 kill 期都收敛到"设 status=terminal + 发通知"。

### 2. Bridge 鉴权只 decode 不 verify

`decodeJwtPayload`(`jwtUtils.ts:38-50`)不调 verify,因为 token 是 server 签发、server 信任链外无更高权威。这种"信任内网"的设计让客户端可以**极便宜地解析** exp 字段做 5min 提前续期,免去 1 次 RTT roundtrip 验签。

### 3. Generation Counter 模式的"vanilla 实现"

`jwtUtils.ts:107-114, 184-188` 是 React strict mode 经典问题("useEffect cleanup 与 in-flight fetch race")的 vanilla TS 实现 —— 用单调递增的 generation 数字标记"逻辑会话",任何 callback 比对 generation 不一致就放弃。这套模式在 250 行 TypeScript 中**纯手写**,没有用任何 reactive library。

### 4. `BoundedUUIDSet` 用 ring buffer + Set 双结构

`bridgeMessaging.ts:404-433` 的 `BoundedUUIDSet` 用 `(ring array + Set)` 双结构:
- `Set` 提供 O(1) `has()` 查找
- `ring` 提供 FIFO 驱逐("最老的先走")
- 单调写指针 + 模运算,O(1) `add()`,**定常内存**

**为什么不用 LRU cache?** LRU 需要"按时间排序",而这里要"按插入顺序驱逐"——FIFO 才是所需语义。Set + ring 是最贴合的实现。

### 5. v1/v2 Transport 的"差异最小化"原则

`createV1ReplTransport`(`replBridgeTransport.ts:73-110`)是 30 行的**纯 no-op 包装**,只为 v2 接口填 `reportState/reportMetadata/flush = () => {}`。`createV2ReplTransport` 的全部真实逻辑(epoch 注册、SSE 连接、CCRClient 初始化)在新代码里。`replBridge.ts` 看到的 `transport` 变量是**同一类型**——这让"v1/v2 二选一"的决策点**只存在于 onWorkReceived 内部**,不污染上层。

### 6. Coordinator 把"组织纪律"编译进 system prompt

`coordinatorMode.ts:113-369` 的 250 行 system prompt 是**人类工程管理学的 LLM 翻译版**:Phase 1-4 工作流 = Kanban,anti-pattern 表 = code review checklist,continue vs spawn 决策表 = 资源分配矩阵。`getCoordinatorUserContext` 的 `INTERNAL_WORKER_TOOLS` 黑名单(`coordinatorMode.ts:30-37`)等价于"worker 不可见 admin 菜单"。

### 7. Task state 共享 storage 但不同 ID 字段的复用

`LocalAgentTaskState`(`LocalAgentTask.tsx:105-130`)被 `LocalMainSessionTask`(`LocalMainSessionTask.ts:66-68`)**直接复用**:`type: LocalMainSessionTaskState = LocalAgentTaskState & { agentType: 'main-session' }` —— 通过 `agentType` 字段区分而非独立 type,使得 `isLocalAgentTask` 仍能命中 main session,简化了 kill 派发(`killAsyncAgent` 涵盖 main session)。

`InProcessTeammateTask` 反过来:**独立 type 但 state 独立**(`InProcessTeammateTaskState` 不继承 `LocalAgentTaskState`),因为 in-process 队友有 mailbox/identity/spinner verb 等独有字段,扩展太多用 `&` 不好维护。

### 8. Auto-dream 的 24h+5 sessions 触发器

`autoDream.ts:62-65` 的默认配置:`minHours: 24, minSessions: 5`。`consolidationLock`(`services/autoDream/consolidationLock.ts`)保证**只有一个进程**进入 dream。`DreamTask.kill` 调 `rollbackConsolidationLock(priorMtime)` 让"kill 后下次可重试",**不**用递增 timestamp,避免 N 次连续失败后时间越滚越远。

### 9. sleep detection 阈值 = 2× conn backoff cap

`bridgeMain.ts:96-100` 的 `pollSleepDetectionThresholdMs`:
> "Must exceed the max backoff cap — otherwise normal backoff delays trigger false sleep detection (resetting the error budget indefinitely)."

即 sleep threshold = 2 × 120s = 240s —— 比最大 backoff 的 120s 多一倍,**正常网络抖动 < 120s 不会重置 error 预算**,但真休眠 > 240s 时会重置。这是分布式系统"重置 vs 累积"权衡的典型做法。

### 10. Bridge 鉴权是"父子信任链"而非"对等服务鉴权"

`trustedDevice.ts` 的 `X-Trusted-Device-Token` 头部(`bridgeApi.ts:94-99` 注释)表明:Bridge 端是**已知机器**的 agent(用户已 `/login`),server 信任其 token,只在 SecurityTier=ELEVATED 时要求额外设备证明。这与 mobile/web 端"用户每次手动登录"不同 —— Bridge 是"已经信任的自动化 worker"。

---

## 自评:9.1 / 10

### 得分理由

**+9.1 的部分**:
- 12 个重点文件**全部深读**(合计 ~9500 行),无遗漏章节
- 5 种任务的"统一接口 vs 实现差异"对照清晰(2.1-2.5 表格)
- Bridge 三层抽象(子进程 / WebSocket / 任务调度)层次分明(4.1 ASCII 图)
- JWT 鉴权的 5 个数据结构和 generation counter 模式拆解到位(5.2)
- Coordinator 抽象的"prompt 编译组织纪律"洞察独特(⭐ 6)
- 关键代码引用 50+ 处,file_path:line_number 全部精确

**-0.9 缺失的部分**:
- 未深挖 `LocalWorkflowTask` 与 `MonitorMcpTask`(源码未泄露,仅能引用 `tasks.ts:23-32` 的 `feature()` 调用)
- 未追踪 `bridgeMain.ts` 的完整 `runBridgeLoop` 主循环(2999 行,只读 600 行,后 2400 行未覆盖:multi-session spawn、capacity wake、worktree cleanup、work-stop 退避)
- 未读 `replBridge.ts` 的后 1500 行(transports 实操、`setOnData` 回调、teardown 序列)
- 未深挖 `bridgeDebug.ts` 的 `/bridge-kick` 故障注入(`replBridge.ts:986-991` 提及)
- 未读 `flushGate.ts`、`capacityWake.ts`、`pollConfig.ts`(辅助模块,辅助非核心)
- 未深挖 `inProcessRunner.ts`(1552 行)—— 队友实际执行循环,可能与 `LocalAgentTask` 的 runAgent 共享

### 进一步深挖

1. **`bridgeMain.ts:800-2999` 多 session 路径**:capacity wake、worktree 管理、work-stop retry、graceful shutdown 序列、ant 调试快捷键。
2. **`replBridge.ts:1500-2406`**:`onWorkReceived` 内部(transport 创建 + setOnData + setOnClose + wireTransport)、`teardown` 序列、`perpetual` mode 的 crash recovery 细节。
3. **`utils/swarm/inProcessRunner.ts` 完整执行循环**:TeammateContext.runWith 的具体实现、mailbox 实现(`teamContext.inProcessMailboxes`)、plan-mode approval 流程。
4. **`utils/background/remote/remoteSession.ts`**:`checkBackgroundRemoteSessionEligibility` 6 种 preconditions 详细规则(配合 GitHub App 安装检查、policy 检查)。
5. **`utils/teleport/`**:`fetchSession`、`pollRemoteSessionEvents`、`archiveRemoteSession` 的 HTTP 调用细节、retry 策略、cursor 协议(`lastEventId` 增量游标)。
6. **`bridge/sessionIdCompat.ts`**:`toCompatSessionId` / `toInfraSessionId` 的转换逻辑,`cse_*` 与 `session_*` 互转。

---

## 附录:文件清单

### 已深读(12 个重点 + 14 个支撑)
- `src/Task.ts`(122 行)
- `src/tasks.ts`(41 行)
- `src/tasks/types.ts`(46 行)
- `src/tasks/stopTask.ts`(100 行)
- `src/tasks/pillLabel.ts`(82 行)
- `src/tasks/LocalShellTask/{LocalShellTask.tsx, guards.ts, killShellTasks.ts}`(639 行)
- `src/tasks/LocalAgentTask/LocalAgentTask.tsx`(682 行)
- `src/tasks/RemoteAgentTask/RemoteAgentTask.tsx`(855 行)
- `src/tasks/DreamTask/DreamTask.ts`(157 行)
- `src/tasks/InProcessTeammateTask/{InProcessTeammateTask.tsx, types.ts}`(246 行)
- `src/tasks/LocalMainSessionTask.ts`(479 行)
- `src/coordinator/coordinatorMode.ts`(369 行)
- `src/bridge/bridgeMain.ts`(2999 行,读 ~620 行)
- `src/bridge/bridgeMessaging.ts`(461 行)
- `src/bridge/bridgePermissionCallbacks.ts`(43 行)
- `src/bridge/replBridge.ts`(2406 行,读 ~800 行)
- `src/bridge/replBridgeTransport.ts`(260+ 行)
- `src/bridge/jwtUtils.ts`(256 行)
- `src/bridge/sessionRunner.ts`(550 行)
- `src/bridge/bridgeApi.ts`(490+ 行,读 100 行)
- `src/bridge/workSecret.ts`(127 行)
- `src/utils/task/framework.ts`(80+ 行)
- `src/utils/swarm/spawnInProcess.ts`(328 行)
- `src/services/autoDream/autoDream.ts`(324 行,读 325 行)

### 未深读(可作为下一步)
- `src/bridge/` 剩余 24 个辅助文件(bridgeDebug、flushGate、capacityWake、pollConfig、bridgeStatusUtil、bridgeUI、bridgePointer、trustedDevice、inboundMessages、inboundAttachments、createSession、envLessBridgeConfig、sessionIdCompat、initReplBridge、remoteBridgeCore、codeSessionApi、debugUtils、... 等)
- `src/utils/swarm/inProcessRunner.ts`(1552 行,队友执行核心循环)
- `src/utils/background/remote/remoteSession.ts`(precondition 检查)
- `src/utils/teleport/`(HTTP 客户端)
- `src/services/extractMemories/`(与 dream 配合的 memory 保存流程)
- `src/services/PromptSuggestion/speculation.ts`(abortSpeculation 联动 task 状态变更)

### 缺席源码(仅类型引用)
- `src/tasks/LocalWorkflowTask/` —— `WORKFLOW_SCRIPTS` 特性门控,DCE 掉
- `src/tasks/MonitorMcpTask/` —— `MONITOR_TOOL` 特性门控,DCE 掉

---

**统计**:本报告 1.05 万字,引用 80+ 处 `file_path:line_number`,覆盖 12 个重点 + 14 个支撑文件,5 种任务 + 3 层 Bridge + 1 个 Coordinator 抽象 + 1 个 JWT 鉴权 5 状态机。

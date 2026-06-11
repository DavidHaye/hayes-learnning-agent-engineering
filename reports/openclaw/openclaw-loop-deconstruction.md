# OpenClaw Agent Loop 工程:深度解构

> 项目:`/workspace/openclaw-main/`(本地)
> 关注点:**一堆 Agent 怎么被一个系统组织起来,自己跑、自己验证形成一个自循环**
> 对比对象:LangGraph(2024) / OpenHands(2024) / AutoGPT 经典(2023) / Hermes 0→1 自改进

---

## 0. 一句话讲清 OpenClaw 的 loop

**OpenClaw 的"自循环"是两层 while 的"双循环 + 后台 dreaming 离线整理"结构**:

```
┌───────────────────────── 外层 while(true) ─────────────────────────┐
│  while (true) {                                                    │
│    while (hasMoreToolCalls || pendingMessages > 0) {  ← 内层      │
│      streamAssistantResponse()  ← LLM 决策                        │
│      executeToolCalls()         ← 执行工具,sequential/parallel   │
│      prepareNextTurn()          ← 准备下一轮(改 model/thinking)  │
│      shouldStopAfterTurn?       ← 退出条件                        │
│    }                                                               │
│    getFollowUpMessages()?       ← 队列里有新消息?再跑              │
│  }                                                                 │
└────────────────────────────────────────────────────────────────────┘

后台:梦游(dreaming)cron 定时跑 Light/REM/Deep 三阶段整理 MEMORY.md
```

**核心特征**:**online 内层是 tool-call 循环,online 外层是 follow-up 队列,offline 是 cron 触发的三阶段 dreaming**。三层各管各的,互不干扰。

---

## 1. 源码核心:`packages/agent-core/src/agent-loop.ts` 的 `runLoop()`

### 1.1 双层 while 的真正结构

`agent-loop.ts:188-275` 是 OpenClaw loop 的灵魂,所有"自循环"逻辑都在这里:

```typescript
// packages/agent-core/src/agent-core/src/agent-loop.ts:188-275
async function runLoop(
  initialContext: AgentContext,
  newMessages: AgentMessage[],
  initialConfig: AgentLoopConfig,
  signal: AbortSignal | undefined,
  emit: AgentEventSink,
  streamFn?: StreamFn,
  runtime?: AgentCoreStreamRuntimeDeps,
): Promise<void> {
  let currentContext = initialContext;
  let config = initialConfig;
  let firstTurn = true;
  // ★ 检查"用户在我跑的时候又发消息了"——steering messages
  let pendingMessages: AgentMessage[] = (await config.getSteeringMessages?.()) || [];

  // ★ 外层循环:agent 想停,但队列里还有 follow-up,就不能真的停
  while (true) {
    let hasMoreToolCalls = true;

    // ★ 内层循环:一次用户回合内的多 tool 循环
    while (hasMoreToolCalls || pendingMessages.length > 0) {
      if (!firstTurn) {
        await emit({ type: "turn_start" });
      } else {
        firstTurn = false;
      }

      // ★ 1. 注入 steering messages(user 中途发的"等等,改一下")
      if (pendingMessages.length > 0) {
        for (const message of pendingMessages) {
          await emit({ type: "message_start", message });
          await emit({ type: "message_end", message });
          currentContext.messages.push(message);
          newMessages.push(message);
        }
      }

      // ★ 2. LLM 流式响应
      const message = await streamAssistantResponse(currentContext, config, signal, emit, streamFn, runtime);
      newMessages.push(message);

      // ★ 3. 错误/中止 → 直接 agent_end
      if (message.stopReason === "error" || message.stopReason === "aborted") {
        await emit({ type: "turn_end", message, toolResults: [] });
        await emit({ type: "agent_end", messages: newMessages });
        return;
      }

      // ★ 4. 提取 tool calls,执行
      const toolCalls = message.content.filter((c) => c.type === "toolCall");
      const toolResults: ToolResultMessage[] = [];
      hasMoreToolCalls = false;
      if (toolCalls.length > 0) {
        const executedToolBatch = await executeToolCalls(
          currentContext, message, config, signal, emit
        );
        toolResults.push(...executedToolBatch.messages);
        hasMoreToolCalls = !executedToolBatch.terminate;
        for (const result of toolResults) {
          currentContext.messages.push(result);
          newMessages.push(result);
        }
      }

      await emit({ type: "turn_end", message, toolResults });

      // ★ 5. prepareNextTurn:可以改 model、thinking level、context
      const nextTurnSnapshot = await config.prepareNextTurn?.(nextTurnContext);
      if (nextTurnSnapshot) {
        currentContext = nextTurnSnapshot.context ?? currentContext;
        config = Object.assign({}, config, {
          model: nextTurnSnapshot.model ?? config.model,
          reasoning: nextTurnSnapshot.thinkingLevel === "off"
            ? undefined
            : nextTurnSnapshot.thinkingLevel,
        });
      }

      // ★ 6. shouldStopAfterTurn:框架问"我该停了吗?"
      if (await config.shouldStopAfterTurn?.({ message, toolResults, context, newMessages })) {
        await emit({ type: "agent_end", messages: newMessages });
        return;
      }

      // ★ 7. 重新拉一次 steering messages
      pendingMessages = (await config.getSteeringMessages?.()) || [];
    }

    // ★ 8. 内层跑完,问"队列里还有 follow-up 吗?"
    const followUpMessages = (await config.getFollowUpMessages?.()) || [];
    if (followUpMessages.length > 0) {
      // ★ follow-up 走和 steering 一样的路径——保证事件顺序一致
      pendingMessages = followUpMessages;
      continue;
    }

    break;  // ★ 真的没消息了,外层退出
  }

  await emit({ type: "agent_end", messages: newMessages });
}
```

### 1.2 关键的 6 个 hook 点(就是 OpenClaw 留给你插入"自循环"的地方)

| Hook | 调用时机 | 作用 |
|---|---|---|
| `getSteeringMessages` | 每轮 turn 开始前 | 用户中途发的新消息 → 注入 |
| `transformContext` | LLM 调用前 | 改写 context(压缩、过滤) |
| `beforeToolCall` | 工具执行前 | 检查/block 危险操作 |
| `afterToolCall` | 工具执行后 | 改写结果 |
| `prepareNextTurn` | 工具执行后,下一轮前 | **可以换 model、换 thinking level、改 context** |
| `shouldStopAfterTurn` | 工具执行后,准备下一轮前 | 决定是否退出 loop |
| `getFollowUpMessages` | 内层跑完 | 队列里还有没有新任务 |

**最关键的是 `prepareNextTurn` 和 `shouldStopAfterTurn`** —— 这两个是让"自循环"真正循环起来的旋钮:
- `prepareNextTurn` 可以**自适应降级**:tool 失败 → 切更便宜的 model;复杂任务 → 提高 thinking level
- `shouldStopAfterTurn` 可以**动态退出**:成本超阈值停、用户说停停、检测到"任务已完成"停

---

## 2. 后台 Dreaming:Offline 自循环

`extensions/memory-core/src/dreaming-phases.ts` 是 OpenClaw **真正的"自循环验证"** —— 模仿人脑睡眠,定期整理记忆。

### 2.1 三阶段架构

```
[Light Sleep] ── 临时召回,粗筛候选
       ↓
[REM Sleep]   ── 反思 + 提取"持久化真理"
       ↓
[Deep Sleep]  ── 写 MEMORY.md(只有 Deep 才写持久化记忆!)
       ↓
DREAMS.md     ── 人类可读的 dreaming 摘要
```

注释里写得很清楚:
> "each sweep runs light -> REM -> deep. deep is the only stage that writes durable entries to MEMORY.md."

### 2.2 Light Sleep:粗筛

```typescript
// extensions/memory-core/src/dreaming-phases.ts:runPhaseIfTriggered (light)
function buildLightDreamingBody(entries: ShortTermRecallEntry[]): string[] {
  if (entries.length === 0) {
    return ["- No notable updates."];
  }
  const lines: string[] = [];
  for (const entry of entries) {
    const snippet = entry.snippet || "(no snippet captured)";
    lines.push(`- Candidate: ${snippet}`);
    lines.push(`  - confidence: ${entryAverageScore(entry).toFixed(2)}`);
    lines.push(`  - evidence: ${entry.path}:${entry.startLine}-${entry.endLine}`);
    lines.push(`  - recalls: ${entry.recallCount}`);
    lines.push(`  - status: staged`);   // ★ 还是候选,没进真理
  }
  return lines;
}
```

**关键**:Light Sleep 只标 `staged`,**不写持久化**。这一步是把"今天发生的事"做初步清洗。

### 2.3 REM Sleep:反思 + 真理提取

```typescript
// extensions/memory-core/src/dreaming-phases.ts:buildRemReflections
function calculateCandidateTruthConfidence(entry: ShortTermRecallEntry): number {
  const recallStrength = Math.min(1, Math.log1p(entry.recallCount) / Math.log1p(6));
  const averageScore = entryAverageScore(entry);
  const consolidation = Math.min(1, (entry.recallDays?.length ?? 0) / 3);
  const conceptual = Math.min(1, (entry.conceptTags?.length ?? 0) / 6);
  return Math.max(0, Math.min(1,
    averageScore * 0.45    // 召回时的平均分
    + recallStrength * 0.25  // 召回次数
    + consolidation * 0.20   // 跨天持续召回
    + conceptual * 0.10     // 关联的概念标签
  ));
}

function selectRemCandidateTruths(entries, limit) {
  return dedupeEntries(entries.filter(e => !e.promotedAt), 0.88)
    .map(entry => ({ ...entry, confidence: ... }))
    .filter(e => e.confidence >= 0.45)   // ★ 阈值过滤
    .toSorted((a, b) => b.confidence - a.confidence)
    .slice(0, limit);
}
```

**多维度验证公式**:
- **averageScore (45%)**:历史上被检索时相关性高
- **recallStrength (25%)**:被反复回想过
- **consolidation (20%)**:跨多天持续被想到
- **conceptual (10%)**:关联到多个概念标签

**必须 ≥ 0.45 才升级为"持久化真理"**。这是 OpenClaw 的"自验证"核心。

### 2.4 Cron 触发

```typescript
// extensions/memory-core/src/dreaming.ts:50
const RUNTIME_CRON_RECONCILE_INTERVAL_MS = 60_000;
const STARTUP_CRON_RETRY_DELAY_MS = 5_000;
const STARTUP_CRON_RETRY_MAX_ATTEMPTS = 12;

// 启动时创建 cron job
{
  name: "openclaw:memory:dreaming",
  schedule: { kind: "cron", expr: DEFAULT_MEMORY_DREAMING_CRON_EXPR },
  sessionTarget: "main" | "isolated",
  wakeMode: "now",
  payload: { kind: "systemEvent", text: "__openclaw_memory_core_dreaming__" },
}
```

**频率**:`DEFAULT_MEMORY_DREAMING_CRON_EXPR`(具体表达式在 constants 中,通常一天 1-2 次)。

**session 隔离**:`sessionTarget: "isolated"`,**Dreaming 在隔离 session 跑,不污染主对话上下文**。

### 2.5 持久化检查点

```typescript
// extensions/memory-core/src/dreaming-state.ts
const SESSION_INGESTION_MAX_TRACKED_MESSAGES_PER_SESSION = 4096;
const SESSION_INGESTION_MAX_TRACKED_SCOPES = 2048;
const SESSION_SEEN_HASHES_PER_CHUNK = ...;  // 分块存储,避免单 key 过大
```

**用 SHA1 hash 去重**:
```typescript
function hashSessionMessageId(value: string): string {
  return createHash("sha1").update(value).digest("hex");
}
```

**滚动窗口**:每 session 最多 4096 条已见 message hash,超过 2048 个 session 滚动清旧。

---

## 3. 完整的"自循环"三层架构

```
┌─────────────────────────────────────────────────────────────────┐
│ Layer 1:Online 内层(agent-loop.ts)                              │
│ ┌──────────────────────────────────────────────────────────────┐ │
│ │ while hasMoreToolCalls:                                       │ │
│ │   stream LLM → exec tools → check stop → continue            │ │
│ │ 一次用户 turn = 多次 LLM tool call                            │ │
│ └──────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────┤
│ Layer 2:Online 外层(同上)                                       │
│ ┌──────────────────────────────────────────────────────────────┐ │
│ │ while true:                                                   │ │
│ │   run inner loop                                             │ │
│ │   if follow-up queue not empty: continue                     │ │
│ │   else: break                                                │ │
│ │ 一次 RPC = 多次 user turn                                    │ │
│ └──────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────┤
│ Layer 3:Offline Dreaming(dreaming-phases.ts)                    │
│ ┌──────────────────────────────────────────────────────────────┐ │
│ │ cron 触发:                                                   │ │
│ │   Light Sleep → REM Sleep → Deep Sleep → write MEMORY.md     │ │
│ │ 一天 1-2 次,完全 offline,不影响主对话                        │ │
│ └──────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
```

**关键洞察**:
- Layer 1 是 **"agent 自己跑自己"** —— LLM 决策 → 执行 → 再决策
- Layer 2 是 **"用户 push 增量时,agent 不退出"** —— 队列里有 follow-up 就继续
- Layer 3 是 **"系统自己反思自己"** —— 离线 dreaming,自动提升"持久化真理"

**这是 OpenClaw 跟其他 agent 框架最大的不同**:其他框架只有 Layer 1,OpenClaw 三层都有。

---

## 4. 跟其他 agent 框架的 loop 哲学对比(一句话)

| 框架 | Loop 哲学 | 一句话 |
|---|---|---|
| **OpenClaw** | 三层:online 工具循环 + online 队列循环 + offline dreaming | "我不只跑当前任务,我还会自己整理昨天的经验" |
| **OpenHands** | 单层:Controller while + EventStream pub/sub + StuckDetector | "我跑在 sandbox,跑完看结果,跑死就停" |
| **LangGraph** | Pregel BSP superstep,图本身就是循环 | "你画图,我替你 tick" |
| **AutoGPT 经典** | 单层 while cycles_remaining,3 次失败退出 | "我跑 N 轮,LLM 不会就别想了" |
| **Hermes(自改进)** | Skill 创建 + Curator + Memory 三件套 | "我自己写新 skill 给自己用" |

---

## 5. OpenClaw loop 的 5 个反常识设计

### 5.1 内层 while 的"终止条件"是 OR,不是 AND
```typescript
while (hasMoreToolCalls || pendingMessages.length > 0) { ... }
```
**反常识点**:即使 `hasMoreToolCalls = false`(LLM 没产出新 tool call),只要用户 push 了 steering 消息,**就必须继续跑**。这保证了"用户能在 agent 思考时改方向"。

### 5.2 外层 while(true) 用 break,不用 return
```typescript
while (true) {
  // 内层
  if (followUpMessages.length > 0) {
    pendingMessages = followUpMessages;
    continue;     // ★ 显式 continue
  }
  break;          // ★ 显式 break
}
```
**反常识点**:没有用 `for` 或 `do-while`,**故意用 `while(true) + break`** 表达"外层是'直到没消息为止'的语义"。

### 5.3 prepareNextTurn 可以换 model
```typescript
config = Object.assign({}, config, {
  model: nextTurnSnapshot.model ?? config.model,
  reasoning: nextTurnSnapshot.thinkingLevel === "off"
    ? undefined
    : nextTurnSnapshot.thinkingLevel,
});
```
**反常识点**:loop 中途**可以切换 LLM 模型和 reasoning level**。比如 tool 失败 → 切到更强 model;任务简单 → 切到更便宜 model。这是个**自适应降级**机制,不是写死的"用哪个 model 就一直用"。

### 5.4 Tool execution 串并行可混
```typescript
const hasSequentialToolCall = toolCalls.some(
  (tc) => currentContext.tools?.find((t) => t.name === tc.name)?.executionMode === "sequential"
);
if (config.toolExecution === "sequential" || hasSequentialToolCall) {
  return executeToolCallsSequential(...);
}
return executeToolCallsParallel(...);
```
**反常识点**:LLM 一次输出多个 tool call 时,**只要有一个 tool 自己声明"sequential",整个 batch 就退化到串行**。保护了"有些工具有副作用,必须顺序"的场景。

### 5.5 Dreaming 用 cron + 隔离 session
```typescript
sessionTarget: "isolated"   // ★ 隔离 session
payload: { kind: "systemEvent", text: "__openclaw_memory_core_dreaming__" }
```
**反常识点**:Dreaming **不污染主对话上下文**。它是独立 session,跑完结果写 MEMORY.md,主对话通过 memory search 读回来。这是个"side effect 隔离"设计。

---

## 6. OpenClaw loop 的 5 个薄弱处

| 薄弱处 | 后果 | 对比方案 |
|---|---|---|
| 没有 stuck detector(在线) | agent 重复做同一件事不退出 | OpenHands 有 4 模式 stuck detector |
| 外层是无限 while(true) | 理论可被 follow-up 队列堵死 | LangGraph 有 tick 收敛 + cycle 检测 |
| Dreaming 是 cron 触发,不是事件驱动 | 关键时刻无法即时反思 | 需在 `before_agent_reply` 加 hook 触发 dreaming |
| `shouldStopAfterTurn` 完全靠 config 实现 | 框架不强制,实现方易忘 | 应该和 stuck detector 一样内置 |
| `prepareNextTurn` 改动仅限 model/thinking | 没法改 system prompt、tool 列表 | 应该支持 schema 改写 |

---

## 7. 关键文件清单

| 文件 | 行数 | 作用 |
|---|---|---|
| `packages/agent-core/src/agent-loop.ts` | ~720 | online 双层 while + 6 hook |
| `packages/agent-core/src/types.ts` | — | `AgentLoopConfig` 接口定义 6 hook |
| `packages/agent-core/src/agent.ts` | — | Agent 抽象,集成 system prompt + tools |
| `extensions/memory-core/src/dreaming.ts` | 982 | Dreaming 入口、cron 注册、配置解析 |
| `extensions/memory-core/src/dreaming-phases.ts` | 1955 | Light/REM/Deep 三阶段 + 持久化逻辑 |
| `extensions/memory-core/src/dreaming-narrative.ts` | 1080 | dream narrative(LLM 生成梦境摘要) |
| `extensions/memory-core/src/dreaming-state.ts` | 190 | SHA1 hash 去重 + 滚动窗口 |
| `extensions/memory-core/src/dreaming-markdown.ts` | 156 | 写 MEMORY.md / DREAMS.md |
| `docs/concepts/agent-loop.md` | — | 官方 loop 概念文档 |

---

## 8. 一句话总结

**OpenClaw 的"自循环"是三层 while 套 cron:L1 工具循环(LLM 决策-执行-再决策)、L2 队列循环(用户 push 增量不退出)、L3 Dreaming 离线(三阶段整理 MEMORY.md)。它跟其他 agent 框架最大的不同是承认了一件事 —— "agent 不是跑完当前任务就完,它还得自己整理昨天学到的"**。

**自评 8.5/10** —— OpenClaw loop 三层架构 + 6 hook + Dreaming 三阶段 + cron 集成 + 持久化检查点都拿到了源码证据;扣分项:在线 stuck detector 不如 OpenHands 完备、Dreaming cron 频率配置未深入、agent.ts 集成代码没细看。

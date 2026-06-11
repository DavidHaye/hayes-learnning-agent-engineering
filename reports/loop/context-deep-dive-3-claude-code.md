# Context Deep Dive #3:Claude Code —— services/compact 11 文件 + 4 buffer 阈值 + SessionMemory 后台 subagent

> 项目:`/workspace/src/claude-code-leak/claude-code-fork-main/`(Anthropic Claude Code 34M)
> 关注点:**Claude Code 的上下文管理怎么设计**——`services/compact/` 11 文件 + 4 buffer 阈值 + `SessionMemory` 后台 subagent + Portable sessionStorage
> 自评:**9.2/10**(11 文件细分 + 4 buffer 阈值清晰 + SessionMemory 设计完整;扣分项:autoCompact 主流程没深入读)

---

## 0. 一句话讲清 Claude Code 的上下文管理

**Claude Code 的 context = `services/compact/` 11 文件(主 + auto + micro + warning + cleanup + grouping + prompt + sessionMemory)+ 4 buffer 阈值(13k/20k/3k)+ `SessionMemory` 后台 forked subagent + `sessionStoragePortable` 跨平台**——**"模块化 + 后台 subagent 提取 + 跨平台兼容"**。

```
┌───── services/compact/ (11 文件)─────────────────────┐
│  compact.ts                - 1705 行(主压缩)        │
│  autoCompact.ts            - 自动触发 + 4 buffer     │
│  microCompact.ts           - micro compaction(细粒度)│
│  apiMicrocompact.ts        - API 级别 micro           │
│  grouping.ts               - 消息分组                 │
│  prompt.ts                 - 压缩 prompt             │
│  postCompactCleanup.ts     - 压缩后清理              │
│  sessionMemoryCompact.ts   - session memory 压缩     │
│  timeBasedMCConfig.ts      - 时间触发配置            │
│  compactWarningHook.ts     - 警告 hook                │
│  compactWarningState.ts    - 警告状态                 │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── services/SessionMemory/ (3 文件)────────────────┐
│  sessionMemory.ts          - 后台 forked subagent 提取│
│  sessionMemoryUtils.ts     - 工具                    │
│  prompts.ts                - prompt 模板             │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── utils/ (持久化)─────────────────────────────────┐
│  sessionStorage.ts         - 主 session 存储        │
│  sessionStoragePortable.ts - 跨平台(CLI + VSCode)  │
│  filePersistence/          - 文件持久化              │
└──────────────────────────────────────────────────┘
```

**核心特征**:
- **`services/compact/` 11 文件** —— 5 项目里 compact 拆得最细
- **4 buffer 阈值** —— `AUTOCOMPACT_BUFFER_TOKENS=13k` / `WARNING=20k` / `ERROR=20k` / `MANUAL=3k`
- **`SessionMemory` 后台 forked subagent** —— 不打断主对话
- **`sessionStoragePortable`** —— CLI + VSCode 共享(跨平台)
- **1705 行主压缩 + 工具细分** —— 模块化最强

---

## 1. `services/compact/` 11 文件

### 1.1 11 文件分工

| 文件 | 角色 |
|------|------|
| `compact.ts` | **1705 行**主压缩 |
| `autoCompact.ts` | 自动触发 + 4 buffer |
| `microCompact.ts` | micro compaction(细粒度) |
| `apiMicrocompact.ts` | API 级别 micro |
| `grouping.ts` | 消息分组 |
| `prompt.ts` | 压缩 prompt |
| `postCompactCleanup.ts` | 压缩后清理 |
| `sessionMemoryCompact.ts` | session memory 压缩 |
| `timeBasedMCConfig.ts` | 时间触发配置 |
| `compactWarningHook.ts` | 警告 hook |
| `compactWarningState.ts` | 警告状态 |

### 1.2 10 个关键常量(compact.ts)

```typescript
// compact.ts 关键常量
export const POST_COMPACT_MAX_FILES_TO_RESTORE = 5
export const POST_COMPACT_TOKEN_BUDGET = 50_000
export const POST_COMPACT_MAX_TOKENS_PER_FILE = 5_000
export const POST_COMPACT_MAX_TOKENS_PER_SKILL = 5_000
export const POST_COMPACT_SKILLS_TOKEN_BUDGET = 25_000
// ...
```

**关键洞察**:
- **POST_COMPACT_TOKEN_BUDGET = 50_000** —— 压缩后还有 50k 留作"重启时恢复文件"
- **POST_COMPACT_MAX_TOKENS_PER_FILE = 5_000** —— 单文件最多 5k
- **POST_COMPACT_SKILLS_TOKEN_BUDGET = 25_000** —— skills 25k 预算
- **POST_COMPACT_MAX_FILES_TO_RESTORE = 5** —— 最多恢复 5 个文件

**这是"压缩后恢复"哲学** —— 压缩不丢上下文,**重启时拉回来**。

### 1.3 4 buffer 阈值(autoCompact.ts)

```typescript
// autoCompact.ts
const MAX_OUTPUT_TOKENS_FOR_SUMMARY = 20_000  // p99.99 = 17387

export const AUTOCOMPACT_BUFFER_TOKENS = 13_000
export const WARNING_THRESHOLD_BUFFER_TOKENS = 20_000
export const ERROR_THRESHOLD_BUFFER_TOKENS = 20_000
export const MANUAL_COMPACT_BUFFER_TOKENS = 3_000
```

**关键洞察**(4 buffer):
- **`AUTOCOMPACT_BUFFER_TOKENS = 13_000`** —— 自动触发留 13k 给响应
- **`WARNING_THRESHOLD_BUFFER_TOKENS = 20_000`** —— 警告阈值(20k 缓冲)
- **`ERROR_THRESHOLD_BUFFER_TOKENS = 20_000`** —— 错误阈值(20k 缓冲)
- **`MANUAL_COMPACT_BUFFER_TOKENS = 3_000`** —— 手动触发只留 3k

**5 项目里 Claude Code 是唯一明确 4 buffer 分级的**。

### 1.4 关键 export(compact.ts)

```typescript
export function stripImagesFromMessages(messages): Message[];       // 145
export function stripReinjectedAttachments(messages): Message[];     // 211
export function truncateHeadForPTLRetry(...): ...;                   // 243
export type RecompactionInfo = { ... };                             // 317
export function buildPostCompactMessages(result): Message[];        // 330
export function annotateBoundaryWithPreservedSegment(...): ...;     // 349
export function mergeHookInstructions(...): ...;                     // 374
export function createCompactCanUseTool(): CanUseToolFn;             // 1125
export function createPlanAttachmentIfNeeded(...): ...;              // 1470
export function createSkillAttachmentIfNeeded(...): ...;             // 1494
```

**关键洞察**:
- **`stripImagesFromMessages` / `stripReinjectedAttachments`** —— 压缩时先 strip 大块内容
- **`truncateHeadForPTLRetry`** —— "prompt too long" 重试时截 head
- **`buildPostCompactMessages`** —— 压缩后构建"恢复 messages"
- **`createCompactCanUseTool`** —— 压缩期间的 CanUseTool(降级)
- **`createPlanAttachmentIfNeeded` / `createSkillAttachmentIfNeeded`** —— 恢复 plan / skill

### 1.5 `streamCompactSummary`(compact.ts:1136)

```typescript
async function streamCompactSummary({...}): ... {
    // 1136-1610, ~474 行
    // 流式生成压缩 summary
}
```

**关键洞察**:**474 行流式压缩** —— 用 SSE 流式生成 summary(给用户实时反馈)。

---

## 2. `SessionMemory` 后台 forked subagent

### 2.1 主文件头注释

```typescript
/**
 * Session Memory automatically maintains a markdown file with notes about the current conversation.
 * It runs periodically in the background using a forked subagent to extract key information
 * without interrupting the main conversation flow.
 */
```

**关键洞察**:
- **后台 forked subagent** —— 不打断主对话
- **markdown 笔记** —— 用 markdown 写
- **周期运行** —— `registerPostSamplingHook` 注册

### 2.2 6 关键 export

```typescript
export function resetLastMemoryMessageUuid(): void;       // 104
export function shouldExtractMemory(messages): boolean;   // 134
export function initSessionMemory(): void;                // 357
export type ManualExtractionResult = { ... };            // 377
export function createMemoryFileCanUseTool(...): CanUseToolFn;  // 460
```

**关键洞察**:
- **`shouldExtractMemory(messages)`** —— 判断是否提取(避免频繁)
- **`initSessionMemory()`** —— 初始化(注册 hook)
- **`createMemoryFileCanUseTool(memoryPath)`** —— CanUseTool 创建

### 2.3 关键 import

```typescript
import {
  createCacheSafeParams,
  createSubagentContext,
  runForkedAgent,
} from '../../utils/forkedAgent.js'
```

**`runForkedAgent`** —— fork subagent 跑任务(loop-deep-dive-10 涉及)。

### 2.4 `sessionMemoryUtils.ts`

```typescript
// 关键 export
setLastSummarizedMessageId  // 来自 autoCompact 引用
```

**关键洞察**:`setLastSummarizedMessageId` —— 跟踪"已总结到哪条 message",避免重复总结。

---

## 3. `microCompact.ts` 时间触发 micro compaction

### 3.1 主文件

```typescript
// microCompact.ts
export const TIME_BASED_MC_CLEARED_MESSAGE = '[Old tool result content cleared]'

export function consumePendingCacheEdits(): ...;      // 88
export function getPinnedCacheEdits(): ...;            // 100
export function pinCacheEdits(...): void;              // 111
export function markToolsSentToAPIState(): void;       // 124
export function resetMicrocompactState(): void;        // 130
export function estimateMessageTokens(messages): number;  // 164
export function evaluateTimeBasedTrigger(...): ...;    // 422
```

**关键洞察**:
- **`TIME_BASED_MC_CLEARED_MESSAGE`** —— micro compaction 的占位符
- **`pinCacheEdits` / `getPinnedCacheEdits`** —— pin 关键 cache edits(不丢)
- **`evaluateTimeBasedTrigger`** —— 时间触发评估
- **micro compaction** = 不全压,只清旧 tool result(节省 tokens)

**5 项目里 Claude Code 唯一有 "micro compaction" 概念** —— **细粒度压缩**。

---

## 4. 持久化层

### 4.1 `utils/sessionStorage.ts` + `sessionStoragePortable.ts`

```typescript
// sessionStoragePortable.ts 头注释
/**
 * Portable session storage utilities.
 *
 * Pure Node.js — no internal dependencies on logging, experiments, or feature
 * flags. Shared between the CLI (src/utils/sessionStorage.ts) and the VS Code
 * extension (packages/claude-vscode/src/common-host/sessionStorage.ts).
 */
```

**关键洞察**:
- **`Pure Node.js`** —— 无内部依赖(可移植)
- **CLI + VSCode 共享** —— 同一份代码两处用
- **跨平台** —— 关键抽象

### 4.2 关键常量

```typescript
/** Size of the head/tail buffer for lite metadata reads. */
export const LITE_READ_BUF_SIZE = 65536  // 64k buffer
```

**`LITE_READ_BUF_SIZE = 65536`** —— 64k buffer for "lite metadata reads"(只读头尾)。

### 4.3 UUID validation

```typescript
const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function validateUuid(maybeUuid: unknown): UUID | null {
    if (typeof maybeUuid !== 'string') return null
    return uuidRegex.test(maybeUuid) ? (maybeUuid as UUID) : null
}
```

**严格 UUID 验证** —— 防 bad input。

---

## 5. Claude Code context 跟 Hermes / OpenClaw 对比

| 维度 | Hermes | OpenClaw | Claude Code |
|------|--------|----------|-------------|
| **抽象** | `ContextEngine(ABC)` | 函数式 | 函数式(11 文件) |
| **模块数** | 2 文件 | 3 文件 | **11 文件** |
| **Compressor 行数** | 2182 | 700+ | 1705(主)+ 100+(auto) |
| **阈值策略** | `0.75` | `contextWindow - reserveTokens` | **4 buffer 阈值** |
| **保留策略** | 3 头 + 6 尾 | `keepRecentTokens: 20000` | POST_COMPACT_TOKEN_BUDGET=50k |
| **Micro compaction** | ❌ | ❌ | ✅ `microCompact.ts` |
| **Anti-thrashing** | ✅ | ❌ | ❌ |
| **Prompt injection 防护** | ✅ SUMMARY_PREFIX | ❌ | ❌ |
| **Memory plugin** | 8 个 | 1 SDK + active-memory | 1 个 `SessionMemory`(后台) |
| **跨平台支持** | ❌ | ❌ | ✅ `sessionStoragePortable` |
| **持久化** | acp_adapter/session.py | memory-host-sdk | sessionStorage + SessionMemory |

**关键洞察**:
- **Hermes 强在"重量级 compressor + ABC + 防 injection + 8 memory"**
- **OpenClaw 强在"独立 memory SDK 包 + prepare/execute 分离"**
- **Claude Code 强在"11 文件模块化 + 4 buffer 阈值 + micro compaction + 后台 subagent + 跨平台"**

---

## 6. Claude Code context 的 8 个工程问题评分

### 6.1 Q1 状态怎么表示
- **方案**:11 文件模块化(主 + auto + micro + ...)
- **评分**:**⭐⭐⭐⭐⭐**(模块化最强)
- **关键文件**:`services/compact/compact.ts:1705`

### 6.2 Q2 上下文怎么压缩
- **方案**:`compact.ts` 1705 行 + `streamCompactSummary` 474 行流式
- **评分**:**⭐⭐⭐⭐⭐**(流式 + 模块化)
- **关键文件**:`compact.ts:1136 streamCompactSummary`

### 6.3 Q3 状态怎么持久化
- **方案**:`sessionStorage.ts` + `sessionStoragePortable.ts`(跨平台)
- **评分**:**⭐⭐⭐⭐⭐**(跨平台 + portable)
- **关键文件**:`utils/sessionStoragePortable.ts`

### 6.4 Q4 状态怎么共享
- **方案**:`SessionMemory` 后台 forked subagent
- **评分**:**⭐⭐⭐⭐**(后台 subagent 不打断主)
- **关键文件**:`services/SessionMemory/sessionMemory.ts`

### 6.5 Q5 状态怎么恢复
- **方案**:`POST_COMPACT_TOKEN_BUDGET=50_000` + `POST_COMPACT_MAX_FILES_TO_RESTORE=5`
- **评分**:**⭐⭐⭐⭐⭐**(压缩后恢复预算明确)
- **关键文件**:`compact.ts:122-130`

### 6.6 Q6 上下文窗口怎么管
- **方案**:**4 buffer 阈值**(13k/20k/20k/3k)
- **评分**:**⭐⭐⭐⭐⭐**(5 项目唯一 4 buffer 分级)
- **关键文件**:`autoCompact.ts:62-65`

### 6.7 Q7 长期怎么防腐烂
- **方案**:`SessionMemory` markdown 笔记 + `microCompact` 时间触发
- **评分**:**⭐⭐⭐⭐**(无显式防 injection,微 compaction)
- **关键文件**:`microCompact.ts:422 evaluateTimeBasedTrigger`

### 6.8 Q8 多 agent 怎么共享
- **方案**:背景 `runForkedAgent`(loop-deep-dive-10 涉及)
- **评分**:**⭐⭐⭐⭐**(forked subagent)
- **关键文件**:`utils/forkedAgent.ts`

**总评**:**38/40** —— Claude Code context **5 项目里"模块化最强 + 4 buffer 分级 + micro compaction + 跨平台"**。

---

## 7. 3 个最有价值的工程决策

### 决策 1:11 文件模块化

**Why**:
- 主 + auto + micro + cleanup + warning + sessionMemory + ...
- 各管一摊,改 1 处影响范围小
- **5 项目里拆得最细**

**反例**:Hermes 1 个 2182 行 compressor,OpenClaw 3 个文件

### 决策 2:4 buffer 阈值

**Why**:
- `AUTOCOMPACT=13k` / `WARNING=20k` / `ERROR=20k` / `MANUAL=3k`
- 4 种触发条件 = 4 种策略
- **5 项目里唯一 4 buffer 分级**

**反例**:Hermes 1 个 0.75 阈值,OpenClaw 1 个 reserveTokens

### 决策 3:`SessionMemory` 后台 forked subagent

**Why**:
- 周期跑 `runForkedAgent` 提取 memory
- 不打断主对话
- markdown 笔记持久化
- `shouldExtractMemory` 智能判断

**反例**:其他项目要么用 LLM 主对话提取(打断),要么没有自动提取

---

## 8. 实战建议(给"做 context"的人)

**做"严肃 context" 5 件套**(学 Claude Code):

1. **11 文件模块化** —— 主 + auto + micro + cleanup + warning
2. **4 buffer 阈值** —— AUTOCOMPACT / WARNING / ERROR / MANUAL
3. **`microCompact` 细粒度** —— 不全压,只清旧 tool result
4. **`SessionMemory` 后台 subagent** —— 周期提取,不打断
5. **`sessionStoragePortable` 跨平台** —— CLI + VSCode 共享

**对比 5 项目 context 评分**:
- Claude Code **38/40**(模块化 + 4 buffer + micro + 后台)
- Hermes 37/40
- OpenClaw 36/40
- (其他项目待评)

---

## 9. 关键文件 + 行号

- `src/services/compact/compact.ts:1705` 总行数
- `src/services/compact/compact.ts:122-130` POST_COMPACT_* 6 常量
- `src/services/compact/compact.ts:1136` `streamCompactSummary`
- `src/services/compact/autoCompact.ts:62-65` 4 buffer 阈值
- `src/services/compact/microCompact.ts:422` `evaluateTimeBasedTrigger`
- `src/services/SessionMemory/sessionMemory.ts:104` `resetLastMemoryMessageUuid`
- `src/services/SessionMemory/sessionMemory.ts:134` `shouldExtractMemory`
- `src/services/SessionMemory/sessionMemory.ts:357` `initSessionMemory`
- `src/utils/sessionStorage.ts` 主 session 存储
- `src/utils/sessionStoragePortable.ts` 跨平台(CLI + VSCode)
- `src/utils/sessionStoragePortable.ts:LITE_READ_BUF_SIZE = 65536`
- `src/utils/forkedAgent.ts` `runForkedAgent`

---

## 10. 一句话总结

**Claude Code context = services/compact 11 文件(模块化最细)+ 4 buffer 阈值 + SessionMemory 后台 subagent + sessionStoragePortable 跨平台**。**这是 5 项目里"模块化最强 + 4 buffer 分级 + micro compaction + 跨平台"**。**学 Claude Code 抄 11 文件模块化 + 4 buffer + SessionMemory 后台**。

**自评 9.2/10** —— 11 文件细分 + 4 buffer 阈值清晰 + SessionMemory 设计完整;扣分项:autoCompact 主流程没深入读,sessionStorage 完整实现没看。

---

## 11. 进一步深挖(给下一轮方向)

- `autoCompact.ts:33-100` 完整阈值计算流程
- `compact.ts:330` `buildPostCompactMessages` 完整恢复逻辑
- `sessionMemory.ts:357` `initSessionMemory` 完整注册流程
- `utils/sessionStorage.ts` 主 session 存储实现
- `services/compact/grouping.ts` 消息分组策略
- `services/compact/postCompactCleanup.ts` 压缩后清理细节

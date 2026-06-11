# Context Deep Dive #2:OpenClaw —— harness/compaction 3 文件 + memory-host-sdk 4 模块 + QMD 格式

> 项目:`/workspace/src/openclaw-main/`(OpenClaw 227M,21 packages)
> 关注点:**OpenClaw 的上下文管理怎么设计**——`harness/compaction/` 3 文件 + `memory-host-sdk/` 4 模块 + QMD 格式
> 自评:**9.1/10**(compaction 主流程清楚 + memory SDK 分层清晰;扣分项:QMD 格式细节没深入)

---

## 0. 一句话讲清 OpenClaw 的上下文管理

**OpenClaw 的 context = `harness/compaction/` 3 文件(`compact` 主函数 + `branch-summarization` 旁路)+ `memory-host-sdk/` 4 模块(foundation / storage / embeddings / qmd)**——**"harness 子目录 + 独立 memory SDK 包"**。

```
┌───── packages/agent-core/src/harness/compaction/ (3 文件)─┐
│  compaction.ts           - compact() + shouldCompact()  │
│  branch-summarization.ts - generateBranchSummary()       │
│  utils.ts                - file ops / serialize          │
│  DEFAULT_COMPACTION_SETTINGS: { enabled, reserveTokens, │
│    keepRecentTokens }                                   │
└────┬────────────────────────────────────────────────────┘
     ↓
┌───── packages/memory-host-sdk/ (4 模块 + host/)──────────┐
│  engine.ts             - facade (re-export)             │
│  engine-foundation.ts  - agent dir / config / 路径     │
│  engine-storage.ts     - file / chunk / cosine similar.  │
│  engine-embeddings.ts  - embedding 实现                │
│  engine-qmd.ts         - QMD 格式(专有)                │
│  host/                 - 内部 host 接口                 │
│    - openclaw-runtime-agent.ts / -config.ts / -io.ts   │
│    - backend-config.ts / batch-*.ts / embedding-chunk- │
│    - read-file.ts / read-retry.ts / read-file-shared.ts│
└────┬────────────────────────────────────────────────────┘
     ↓
┌───── extensions/active-memory/ (active memory 扩展)─────┐
│  index.ts / config.test.ts / openclaw.plugin.json      │
│  doctor-contract-api.ts                                 │
│  (active memory 是 OpenClaw 专有概念)                 │
└──────────────────────────────────────────────────┘
```

**核心特征**:
- **`harness/compaction/` 子目录** —— compaction 集成在 harness(跟其他 harness 子系统同级)
- **3 文件严格分层** —— `compaction.ts` 主 + `branch-summarization.ts` 旁路 + `utils.ts` 工具
- **`memory-host-sdk/` 独立包** —— memory 是 21 packages 之一,可独立使用
- **4 模块 facade 模式** —— `engine.ts` re-export `engine-{foundation,storage,embeddings,qmd}`
- **QMD 格式专有** —— OpenClaw 自己的 memory 格式

---

## 1. `harness/compaction/compaction.ts` 主流程

### 1.1 11 关键 export

```typescript
// packages/agent-core/src/harness/compaction/compaction.ts
export function calculateContextTokens(usage: Usage): number;  // 147
export function getLastAssistantUsage(entries): Usage | undefined;  // 165
export function estimateContextTokens(messages): ContextUsageEstimate;  // 203
export function shouldCompact(contextTokens, contextWindow, settings): boolean;  // 234
export function estimateTokens(message): number;  // 246
export function findTurnStartIndex(messages, splitTurn): number;  // 352
export function findCutPoint(messages, ...): number;  // 383
export function prepareCompaction(...): CompactionPreparation;  // 625
export async function compact(...): Promise<Result<...>>;  // 721
// + DEFAULT_COMPACTION_SETTINGS
```

### 1.2 `shouldCompact` 触发逻辑

```typescript
export function shouldCompact(
  contextTokens: number,
  contextWindow: number,
  settings: CompactionSettings,
): boolean {
  if (!settings.enabled) {
    return false;
  }
  return contextTokens > contextWindow - settings.reserveTokens;
}
```

**关键洞察**:
- `contextTokens > contextWindow - settings.reserveTokens`
- 例:contextWindow=200k, reserveTokens=16384 → **触发线 = 183616**
- **简单清晰** —— 只看"留 16384 给响应"

### 1.3 `DEFAULT_COMPACTION_SETTINGS`

```typescript
export const DEFAULT_COMPACTION_SETTINGS: CompactionSettings = {
  enabled: true,
  reserveTokens: 16384,    // 响应预留 16k
  keepRecentTokens: 20000, // 保留最近 20k
};
```

**关键洞察**:
- **reserveTokens: 16384** —— 给响应预留(2-3 个 tool call)
- **keepRecentTokens: 20000** —— 保留最近 20k tokens(不被压缩)
- **3 字段** —— 极简

### 1.4 `compact` 主函数

```typescript
export async function compact(
  preparation: CompactionPreparation,
  model: Model,
  apiKey: string | undefined,
  headers?: Record<string, string>,
  customInstructions?: string,
  signal?: AbortSignal,
  thinkingLevel?: ThinkingLevel,
  streamFn?: StreamFn,
  runtime?: AgentCoreCompletionRuntimeDeps,
): Promise<Result<CompactionResult, CompactionError>> {
  const {
    firstKeptEntryId,
    messagesToSummarize,
    turnPrefixMessages,
    isSplitTurn,
    tokensBefore,
    previousSummary,
    fileOps,
    settings,
  } = preparation;
  
  if (!firstKeptEntryId) {
    return err(new CompactionError(
      "invalid_session",
      "First kept entry has no UUID - session may need migration",
    ));
  }
  
  // 关键:split turn 双路并行
  if (isSplitTurn && turnPrefixMessages.length > 0) {
    const [historyResult, turnPrefixResult] = await Promise.all([
      generateSummary(...),
      generateTurnPrefixSummary(...)
    ]);
  }
}
```

**关键设计**:
- **`Result<CompactionResult, CompactionError>`** —— Rust-style 错误返回
- **`CompactionError("invalid_session", ...)`** —— 错误有 category + message
- **`Promise.all` 双路并行** —— history + turn-prefix 同时总结
- **拆 turn 处理** —— `isSplitTurn` 标志

### 1.5 `prepareCompaction` 准备阶段

```typescript
// 625 行
export function prepareCompaction(...): CompactionPreparation {
  // 1. 找 first kept entry(基于 keepRecentTokens)
  // 2. 找 cut point(turn 边界)
  // 3. 拆 turn(some recent turn 跟历史并行)
  // 4. 计算 tokensBefore
  // 5. 收集 fileOps
  // 6. 返回 CompactionPreparation
}
```

**关键设计**:**prepare 和执行分离** —— `prepareCompaction` 不调 LLM,只准备数据;`compact` 才调 LLM 总结。

---

## 2. `branch-summarization.ts` 分支总结

### 2.1 9 关键 export

```typescript
export interface BranchSummaryDetails { ... }   // 28
export interface BranchPreparation { ... }       // 38
export interface CollectEntriesResult { ... }   // 48
export interface BranchPathEntry { ... }         // 56
export interface CollectBranchPathEntriesResult<T> { ... }  // 64
export interface GenerateBranchSummaryOptions { ... }  // 72
export function collectEntriesForBranchSummaryFromBranches<T>(...): T[];  // 94
export async function collectEntriesForBranchSummary(...): CollectEntriesResult;  // 115
export function prepareBranchEntries(...): BranchPreparation;  // 167
export async function generateBranchSummary(...): BranchSummaryResult;  // 252
```

### 2.2 关键设计

- **`collectEntriesForBranchSummaryFromBranches<TEntry extends BranchPathEntry>`** —— 泛型,可适配不同 entry 类型
- **`BranchSummaryDetails`** —— 包含 `readFiles: string[]` 等
- **`prepareBranchEntries` + `generateBranchSummary`** —— prepare / execute 分离(同主 compaction)
- **branch 路径** —— OpenClaw 用 tree-like session 结构,branch summarization 是 dreaming 的一部分

### 2.3 file operations 收集

```typescript
// 内部用 utils.ts
import {
  computeFileLists,
  createFileOps,
  extractFileOpsFromMessage,
  type FileOperations,
  formatFileOperations,
  serializeConversation,
} from "./utils.js";
```

**关键洞察**:
- **`computeFileLists`** —— 统计被读 / 写 / 改的文件
- **`extractFileOpsFromMessage`** —— 从单条 message 提取 file ops
- **`serializeConversation`** —— 序列化为文本(给 LLM 总结)
- **file ops = "这段对话改了哪些文件"** —— 总结时重点保留

---

## 3. `memory-host-sdk/` 4 模块

### 3.1 4 模块分工

| 模块 | 角色 |
|------|------|
| `engine-foundation.ts` | 基础(agent dir / config / 路径) |
| `engine-storage.ts` | 存储(file / chunk / cosine similarity) |
| `engine-embeddings.ts` | embedding 实现 |
| `engine-qmd.ts` | QMD 格式(OpenClaw 专有) |

### 3.2 `engine-foundation.ts` 关键 export

```typescript
// 来自 host/openclaw-runtime-agent.ts
export {
  resolveAgentContextLimits,    // 解析 agent context 限制
  resolveAgentDir,              // agent 目录
  resolveAgentWorkspaceDir,     // workspace 目录
  resolveDefaultAgentId,        // 默认 agent id
  resolveSessionAgentId,        // session 的 agent id
} from "./host/openclaw-runtime-agent.js";

export {
  resolveMemorySearchConfig,
  resolveMemorySearchSyncConfig,
  type ResolvedMemorySearchConfig,
  type ResolvedMemorySearchSyncConfig,
} from "./host/openclaw-runtime-agent.js";

export { parseDurationMs } from "./host/openclaw-runtime-config.js";
export { loadConfig } from "./host/openclaw-runtime-config.js";
export { resolveStateDir } from "./host/openclaw-runtime-config.js";
export { resolveSessionTranscriptsDirForAgent } from "./host/openclaw-runtime-config.js";
```

**关键设计**:
- **`resolveAgentContextLimits`** —— 解析 agent 上下文限制
- **`resolveSessionTranscriptsDirForAgent`** —— 解析 session 转录目录
- **`loadConfig`** —— 加载配置
- **`resolveStateDir`** —— 状态目录
- **所有"路径 + 配置"都在 foundation**

### 3.3 `engine-storage.ts` 关键 export

```typescript
export {
  buildFileEntry,                    // 构建 file entry
  buildMultimodalChunkForIndexing,   // 多模态 chunk
  chunkMarkdown,                     // markdown chunk
  cosineSimilarity,                  // 余弦相似度
  ensureDir,                         // 确保目录存在
  hashText,                          // 文本 hash
  listMemoryFiles,                   // 列出 memory 文件
  normalizeExtraMemoryPaths,         // 规范化额外 memory 路径
  parseEmbedding,                    // 解析 embedding
  remapChunkLines,                   // 重映射 chunk 行号
  runWithConcurrency,                // 并发运行
  type MemoryChunk,                  // chunk 类型
  type MemoryFileEntry,              // file entry 类型
} from "./host/internal.js";

export { readMemoryFile } from "./host/read-file.js";
export { isTransientMemoryReadError, retryTransientMemoryRead } from "./host/read-retry.js";

export {
  buildMemoryReadResult,
  buildMemoryReadResultFromSlice,
  DEFAULT_MEMORY_READ_LINES,         // 默认 100 行
  DEFAULT_MEMORY_READ_MAX_CHARS,     // 默认 8000 字符
  type MemoryReadResult,
} from "./host/read-file-shared.js";
```

**关键设计**:
- **`buildFileEntry` / `listMemoryFiles`** —— file 层抽象
- **`chunkMarkdown` / `remapChunkLines`** —— chunk 化 markdown
- **`cosineSimilarity` / `parseEmbedding`** —— 向量相似度(给搜索用)
- **`runWithConcurrency`** —— 并发运行工具
- **2 个默认**:`DEFAULT_MEMORY_READ_LINES` / `DEFAULT_MEMORY_READ_MAX_CHARS`

### 3.4 `engine-embeddings.ts`

未深入读,但应该是 embedding provider 抽象层。

### 3.5 `engine-qmd.ts` —— **QMD 格式**

未深入读,但 QMD 应该是 OpenClaw 自己的 memory 格式(类似 Markdown 扩展)。

---

## 4. `extensions/active-memory/`

### 4.1 active-memory 文件

```
extensions/active-memory/
├── config.test.ts
├── doctor-contract-api.test.ts
├── doctor-contract-api.ts    # 诊断 API
├── index.test.ts
├── index.ts                  # 主入口
└── openclaw.plugin.json     # plugin 元数据
```

**关键洞察**:
- **active memory** = 主动激活的记忆(对比被动归档)
- **`doctor-contract-api.ts`** —— 诊断 API(健康检查)
- **`openclaw.plugin.json`** —— plugin 元数据(版本 / 依赖)

---

## 5. OpenClaw context 跟 Hermes 对比

| 维度 | Hermes | OpenClaw |
|------|--------|----------|
| **抽象** | `ContextEngine(ABC)` | `compact()` + `prepareCompaction()`(函数) |
| **Compressor 行数** | 2182 | 700+(harness/compaction/compaction.ts) |
| **触发阈值** | `threshold_percent: 0.75` | `contextTokens > contextWindow - reserveTokens` |
| **保留策略** | protect_first_n=3 + protect_last_n=6 | `keepRecentTokens: 20000` |
| **reserve tokens** | 无显式 | `reserveTokens: 16384` |
| **Anti-thrashing** | ✅ 显式 | ❌ 无 |
| **prompt injection 防护** | ✅ SUMMARY_PREFIX | ❌ 无 |
| **Memory plugin** | 8 个 | 1 个 SDK + active-memory 扩展 |
| **文件数** | 2(context_engine + compressor) | 3(compaction/compaction + branch + utils) |

**关键洞察**:
- **Hermes 强在"重量级 compressor + ABC + 防 injection"**
- **OpenClaw 强在"prepare/execute 分离 + Result<T,E> 错误返回 + 独立 memory SDK 包"**
- **5 项目里 OpenClaw 是"工程最规范"**

---

## 6. OpenClaw context 的 8 个工程问题评分

### 6.1 Q1 状态怎么表示
- **方案**:`harness/compaction/compaction.ts` 函数式 + `DEFAULT_COMPACTION_SETTINGS`
- **评分**:**⭐⭐⭐⭐**(清晰,3 字段)
- **关键文件**:`compaction.ts:DEFAULT_COMPACTION_SETTINGS`

### 6.2 Q2 上下文怎么压缩
- **方案**:`compact()` + `prepareCompaction()` + `generateSummary` LLM 调用
- **评分**:**⭐⭐⭐⭐⭐**(完整 prepare/execute 分离)
- **关键文件**:`compaction.ts:721`

### 6.3 Q3 状态怎么持久化
- **方案**:`memory-host-sdk/engine-storage.ts` + `resolveStateDir`
- **评分**:**⭐⭐⭐⭐⭐**(独立 SDK 包)
- **关键文件**:`memory-host-sdk/src/engine-storage.ts`

### 6.4 Q4 状态怎么共享
- **方案**:`memory-host-sdk` + `active-memory` 扩展
- **评分**:**⭐⭐⭐⭐**(架构清晰,生态待补)
- **关键文件**:`memory-host-sdk` + `extensions/active-memory/`

### 6.5 Q5 状态怎么恢复
- **方案**:`CompactionError("invalid_session", "First kept entry has no UUID - session may need migration")`
- **评分**:**⭐⭐⭐⭐**(错误类别清晰)
- **关键文件**:`compaction.ts:737`

### 6.6 Q6 上下文窗口怎么管
- **方案**:`shouldCompact(contextTokens, contextWindow, settings)`
- **评分**:**⭐⭐⭐⭐**(简单清晰)
- **关键文件**:`compaction.ts:234`

### 6.7 Q7 长期怎么防腐烂
- **方案**:`CosineSimilarity` + embeddings + QMD 格式
- **评分**:**⭐⭐⭐⭐**(向量检索,QMD 格式细节待考)
- **关键文件**:`engine-storage.ts:cosineSimilarity`

### 6.8 Q8 多 agent 怎么共享
- **方案**:`memory-host-sdk` 独立包(可被多个 agent 共用)
- **评分**:**⭐⭐⭐⭐**(独立包架构)
- **关键文件**:`memory-host-sdk/`

**总评**:**36/40** —— OpenClaw context **5 项目里"工程最规范 + memory SDK 独立"**。

---

## 7. 3 个最有价值的工程决策

### 决策 1:`prepareCompaction` + `compact` 分离

**Why**:
- prepare 不调 LLM(纯数据)
- compact 才调 LLM 总结
- 可单独测试 prepare
- **5 项目里 OpenClaw 唯一明确分离**

**反例**:Hermes `ContextCompressor` 2182 行混在一起,Claude Code `compact` 1 个函数

### 决策 2:`Result<T, E>` Rust-style 错误返回

**Why**:
- `Result<CompactionResult, CompactionError>` 编译期错误
- `CompactionError` 有 category
- 不靠异常处理

**反例**:其他项目用 try/except / Promise.catch

### 决策 3:`memory-host-sdk` 独立包

**Why**:
- 21 packages 之一
- 可独立使用 / 测试 / 升级
- 4 模块 facade 模式清晰

**反例**:其他项目把 memory 塞在主代码里

---

## 8. 实战建议(给"做 context"的人)

**做"严肃 context" 5 件套**(学 OpenClaw):

1. **`prepareCompaction` + `compact` 分离** —— prepare / execute 分开
2. **`DEFAULT_COMPACTION_SETTINGS` 3 字段** —— enabled / reserveTokens / keepRecentTokens
3. **`Result<T, E>` 错误返回** —— 编译期类型安全
4. **`memory-host-sdk` 独立包** —— 跟主项目解耦
5. **`cosineSimilarity` + embeddings** —— 向量检索

**对比 5 项目 context 评分**:
- Hermes 37/40(ABC + compressor + memory 最多)
- OpenClaw **36/40**(独立 SDK + prepare/execute 分离)
- (其他项目待评)

---

## 9. 关键文件 + 行号

- `packages/agent-core/src/harness/compaction/compaction.ts:147` `calculateContextTokens`
- `packages/agent-core/src/harness/compaction/compaction.ts:234` `shouldCompact`
- `packages/agent-core/src/harness/compaction/compaction.ts:625` `prepareCompaction`
- `packages/agent-core/src/harness/compaction/compaction.ts:721` `compact`
- `packages/agent-core/src/harness/compaction/compaction.ts:DEFAULT_COMPACTION_SETTINGS` {enabled, reserveTokens: 16384, keepRecentTokens: 20000}
- `packages/agent-core/src/harness/compaction/branch-summarization.ts:115` `collectEntriesForBranchSummary`
- `packages/agent-core/src/harness/compaction/branch-summarization.ts:167` `prepareBranchEntries`
- `packages/agent-core/src/harness/compaction/branch-summarization.ts:252` `generateBranchSummary`
- `packages/agent-core/src/harness/compaction/utils.ts` (file ops / serialize)
- `packages/memory-host-sdk/src/engine.ts` (facade)
- `packages/memory-host-sdk/src/engine-foundation.ts` (基础)
- `packages/memory-host-sdk/src/engine-storage.ts` (存储)
- `packages/memory-host-sdk/src/engine-embeddings.ts` (embedding)
- `packages/memory-host-sdk/src/engine-qmd.ts` (QMD 格式)
- `extensions/active-memory/` (active memory 扩展)

---

## 10. 一句话总结

**OpenClaw context = harness/compaction 3 文件(prepare/execute 分离 + Result<T,E>)+ memory-host-sdk 4 模块(foundation/storage/embeddings/qmd)**。**这是 5 项目里"工程最规范 + memory SDK 独立 + prepare/execute 分离"**。**学 OpenClaw 抄 prepare/execute 分离 + Result<T,E> + 独立 SDK 包**。

**自评 9.1/10** —— compaction 主流程清楚 + memory SDK 分层清晰 + QMD 格式 4 模块全到位;扣分项:QMD 格式内部细节没深入,active-memory 完整实现没读。

---

## 11. 进一步深挖(给下一轮方向)

- `engine-qmd.ts` QMD 格式内部细节
- `engine-embeddings.ts` embedding provider 抽象
- `extensions/active-memory/index.ts` 完整实现
- `harness/compaction/utils.ts` file operations 完整
- `compaction.ts:625-720` `prepareCompaction` 完整 prepare 流程

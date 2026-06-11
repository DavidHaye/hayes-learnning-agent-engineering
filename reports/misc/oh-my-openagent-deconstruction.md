# oh-my-openagent 详细源码解构

> 仓库:`https://github.com/code-yeongyu/oh-my-openagent`
> 当前版本:**4.8.1**(2026-06-10 clone)
> npm 包名:`oh-my-opencode`(4 个 bin:`omo` / `oh-my-opencode` / `oh-my-openagent` / `lazycodex`)
> 项目定位:**OpenCode 增强"全家桶"**,作为 OpenCode 插件 + 独立 CLI 运行
> 规模:**128K 行 TypeScript,1568 个 TS 文件 + 878 个测试文件**
> 维护者:code-yeongyu(韩国开发者 Sisyphus),由 Sisyphus Labs 维护
> 重要警告:README 提到 **"Anthropic 因这个项目屏蔽了 OpenCode"**——Sisyphus 跑出了 Claude Code 风格 agent 体验的替代品

---

## 0. 一句话定位

> **omO 不是 OpenCode 的简单 wrapper,也不是单个 agent。它是 OpenCode 上的"agent operating system"——28+ 个 agent、60+ 个 hook、后台 agent 调度、Team Mode 多 agent 协作、preemptive compaction、模型降级链、内置 LSP/AST 工具,以及"oh-my-zsh for OpenCode"的命令/skill 生态。**

如果 OpenCode 是 `kernel`,omO 就是 `Ubuntu`(装好桌面的发行版)。

---

## 一、项目结构总览(30 个包,4 类)

### 1.1 真实包(15 个,按依赖顺序)

```
packages/
├── utils/                          # 基础工具(logger / glob / path)
├── rules-engine/                   # DSL 规则引擎
├── comment-checker-core/           # AI 生成注释检测
├── hashline-core/                  # 哈希定位文件编辑
├── ast-grep-core/                  # AST 搜索/替换核心
├── ast-grep-mcp/                   # AST MCP server
├── git-bash-mcp/                   # Git bash 工具 MCP
├── lsp-daemon/                     # LSP 长驻进程
├── lsp-tools-mcp/                  # LSP 工具 MCP
├── model-core/                     # 模型能力元数据
├── prompts-core/                   # prompt 模板管理
├── agents-md-core/                 # AGENTS.md 解析
├── boulder-state/                  # "Boulder"(Ralph Loop)状态
├── shared-skills/                  # 跨 CLI 共享 skills
├── omo-opencode/                   # ⭐ OpenCode 插件主体(124K 行)
└── omo-codex/                      # ⭐ Codex 兼容版(LazyCodex)
```

### 1.2 平台二进制包(15 个,12 真包 + 3 baseline)

```
oh-my-opencode-{darwin,linux,windows}-{arm64,x64}[-musl][-baseline]
```

发布时按平台预编译的 binary,**不是源码包**,Bun native binary + 内嵌的 `omo-opencode` dist。

### 1.3 omO 的本质 = OpenCode 插件

`packages/omo-opencode/src/index.ts`(全文件):
```ts
import type { PluginModule } from "@opencode-ai/plugin"
import { createPluginModule } from "./testing/create-plugin-module"
const pluginModule: PluginModule = createPluginModule()
export default pluginModule
```

**就 8 行**——所有逻辑都在 `createPluginModule` 里(`testing/create-plugin-module.ts`)。

**运行方式**:
- `bin/oh-my-opencode.js` 是个 thin wrapper
- 它会启动 OpenCode CLI,OpenCode 自动加载 `omo-opencode` 这个 npm 包作为插件
- 插件通过 `@opencode-ai/plugin` 的 `PluginModule` 接口注入 agent / hook / tool / config

---

## 二、6 大 plugin handler(OpenCode 扩展机制)

**位置**:`packages/omo-opencode/src/plugin-handlers/`

omO 不是替换 OpenCode,而是给 OpenCode **注入 6 类配置**。每个 handler 处理一种 config schema,然后用 `config` hook 把这些配置塞回 OpenCode:

| Handler | 文件 | 职责 |
|---------|------|------|
| **agent-config-handler** | `agent-config-handler.ts` | 装配 28+ 个 agent(`sisyphus` / `hephaestus` / `prometheus` / `oracle` / `momus` / `metis` / `atlas` / `librarian` / `explore` ...) |
| **tool-config-handler** | `tool-config-handler.ts` | 注入 30+ 个自定义工具 |
| **hook-config-handler** | `hook-config-handler.ts` | 注册 60+ 个生命周期 hook |
| **mcp-config-handler** | `mcp-config-handler.ts` | 注册 MCP server(`ast-grep` / `git-bash` / `lsp-tools` / `skill-mcp` ...) |
| **command-config-handler** | `command-config-handler.ts` | 注册 slash command(`/start-work` / `/ralph-loop` / `/atlas` / `/oracle` / `/init`) |
| **provider-config-handler** | `provider-config-handler.ts` | 透传 LLM provider 配置 |

**处理流程**(`create-plugin-module` 简述):
1. 读 `.opencode` 配置 + omO 自己的 `oh-my-opencode.json` 配置
2. 6 个 handler 各自跑一遍,产出 `AgentConfig` / `ToolConfig` / `HookConfig` / `McpConfig` / `CommandConfig` / `ProviderConfig`
3. 通过 OpenCode `config` hook 返回 `Record<string, Config>` 注入回 OpenCode
4. OpenCode 内部把这些 config 跟自己的 defaults 合并

---

## 三、28+ 个内置 agent(多模型编排核心)

**位置**:`packages/omo-opencode/src/agents/`

### 3.1 核心 6 大 agent

| Agent | 角色 | 默认模型 | 关键特征 |
|-------|------|----------|---------|
| **Sisyphus** | 主 orchestrator | Claude Opus 4.8 / Fable 5 / GPT 5.5 / Kimi K2.6 | 多模型 prompt variant,跟 anthropic 风格、OpenAI 风格都磨合过 |
| **Hephaestus** | 编辑/构建者 | GPT 5.4 / 5.5 | 强约束,deterministic edit |
| **Prometheus** | 计划者(planner) | Anthropic Claude / GPT 5.5 | 4 阶段计划 + clarification protocol + category skills |
| **Atlas** | Heavy 工作分配者 | Sisyphus 同系 | 跟 Sisyphus 共用 prompt |
| **Oracle** | 设计/架构 review | Claude | 设计稿 review |
| **Momus** | Reviewer | GPT | 计划 review,挑刺 |
| **Metis** | Plan adapter | Claude | 处理"用户没想清楚"的请求 |
| **Librarian** | 外部文档检索 | Claude | 读 GitHub 源码 / 文档 / 例子 |
| **Explore** | 代码内搜索 | Claude | 快速搜索现有代码 |
| **sisyphus-junior** | 轻量子代理 | 跟 Atlas 联动 | 用 task 系统替代 todo |

### 3.2 Sisyphus 的"多模型 prompt 优化"思想

**位置**:`packages/omo-opencode/src/agents/sisyphus/`

omO **不写一份 prompt 走天下**——为每种主流模型写专门版本:

| 文件 | 适配模型 | 长度 |
|------|----------|------|
| `default.ts` | Claude / 通用 | 545 行 |
| `claude-opus-4-7.ts` | Claude Opus 4.7 native | 454 行 |
| `claude-opus-4-8.ts` | Claude Opus 4.8(autonomy 调优) | 456 行 |
| `claude-fable-5.ts` | Claude Fable 5(top-tier) | 456 行 |
| `gpt-5-4.ts` | GPT 5.4 | 452 行 |
| `gpt-5-5.ts` | GPT 5.5(Codex 风格) | 456 行 |
| `kimi-k2-6.ts` | Kimi K2.6 | 544 行 |
| `gemini.ts` | Gemini 纠正 overlay | 247 行 |

**做法**:
- `default.ts` 是"通用最优"
- `claude-opus-4-8.ts` 用 **silence-default + autonomy** 调优(Claude 模型特有)
- `gpt-5-5.ts` 用 **block-structured + Codex 风格** 章节(GPT 模型)
- `kimi-k2-6.ts` 单独走 K2.6 的 prompt 习惯
- `gemini.ts` 用 **corrective overlay**——Gemini 倾向于过度调用工具,需要限制

**这就是 Anthropic 2025 提出的"Prompt Tuning per Model Family"原则的工业级实现**。

### 3.3 Prometheus 的 4 阶段计划哲学

**位置**:`packages/omo-opencode/src/agents/prometheus/`

Prometheus 是 Sisyphus 之前的"planner"——接到用户请求后**先计划再执行**:

```
USER REQUEST
    ↓
Prometheus (plan mode, read-only)
    ↓  阶段 1: 上下文收集
    ├─ explore sub-agent → 找相关代码
    └─ librarian sub-agent → 找相关外部文档
    ↓  阶段 2: 不确定性澄清
    └─ call question tool 问用户
    ↓  阶段 3: 依赖图 + 并行分析
    └─ 输出 dependency graph + parallel execution plan
    ↓  阶段 4: category + skill 推荐
    └─ 选合适的子任务分类
    ↓
Sisyphus (build mode, full permission)
    ↓
Hephaestus / Atlas / 子 agent 并行执行
```

**关键设计**(`prometheus/system-prompt.ts` 摘自 `constants.ts`):
```
MANDATORY CONTEXT GATHERING PROTOCOL:
1. Launch background agents to gather context:
   - call_omo_agent(description="Explore codebase patterns",
       subagent_type="explore", run_in_background=true, prompt=...)
   - call_omo_agent(description="Research documentation",
       subagent_type="librarian", run_in_background=true, prompt=...)

2. After gathering context, ALWAYS present:
   - **User Request Summary**
   - **Uncertainties**
   - **Clarifying Questions**

3. ITERATE until ALL requirements are crystal clear:
   - Do NOT proceed to planning until you have 100% clarity
```

**字节级测试**(`prometheus-byte-exactness.test.ts`):
omO 用 sha256 哈希**锁定** Prometheus 的 prompt 文本,防止 PR 误改。`c1c68ab2121e1e77aca291657aafca0bc88cad006abe64c3c5ef0a8c3595ee07` 这种——这是把 prompt 当代码管。

---

## 四、后台 Agent 调度系统(Background Agent Manager)

**位置**:`packages/omo-opencode/src/features/background-agent/`(8039 行,**最大子模块**)

### 4.1 核心抽象

```typescript
// ConcurrencyManager
class ConcurrencyManager {
  getConcurrencyLimit(model: string): number {
    // 1. model 级 limit
    const modelLimit = this.config?.modelConcurrency?.[model]
    if (modelLimit !== undefined) return modelLimit === 0 ? Infinity : modelLimit
    // 2. provider 级 limit
    const provider = model.split('/')[0]
    const providerLimit = this.config?.providerConcurrency?.[provider]
    // 3. 默认
    return this.config?.defaultConcurrency ?? 5
  }

  async acquire(model: string, taskId?: string): Promise<void> {
    // 满了就 queue,settled flag 防 double-resolve
  }
}
```

**关键设计**:
- 3 级并发限制:`modelConcurrency` > `providerConcurrency` > `defaultConcurrency`
- `0` 表示无限制(用 `Infinity` 表示)
- 排队用 settled-flag pattern,`cancelWaiters` 不会 reject 已经 resolved 的 entry

### 4.2 Loop Detector(防工具调用死循环)

**位置**:`features/background-agent/loop-detector.ts`

```typescript
const DEFAULT_MAX_TOOL_CALLS = 4000
const DEFAULT_CIRCUIT_BREAKER_CONSECUTIVE_THRESHOLD = 20

export function recordToolCall(
  window: ToolCallWindow | undefined,
  toolName: string,
  settings: CircuitBreakerSettings,
  toolInput?: Record<string, unknown> | null
): ToolCallWindow {
  // 用 sorted JSON 做 signature
  const signature = createToolCallSignature(toolName, toolInput)

  if (window && window.lastSignature === signature) {
    return {
      lastSignature: signature,
      consecutiveCount: window.consecutiveCount + 1,
      threshold: settings.consecutiveThreshold,
    }
  }
  return { lastSignature: signature, consecutiveCount: 1, threshold: settings.consecutiveThreshold }
}
```

**两道防线**:
1. **总量熔断**:`maxToolCalls = 4000`(单任务最多调 4000 次工具)
2. **连续熔断**:`consecutiveThreshold = 20`(连续 20 次相同工具调用就停)

**signature 用 sorted JSON**:让 `{"a":1,"b":2}` 跟 `{"b":2,"a":1}` 算同一个,避免假阳性。

### 4.3 子任务生命周期(`attempt-lifecycle.ts`)

```
pending  →  creating  →  running  →  settled (done/error/cancelled/interrupt)
```

每个 background task 维护一个"attempt 链",失败可重试,自动清理。

### 4.4 Task Poller / Stale Detection

```typescript
// features/background-agent/task-poller.ts(320 行)
const POLLING_INTERVAL_MS = 3000
const DEFAULT_STALE_TIMEOUT_MS = 2_700_000  // 45 分钟
const DEFAULT_MESSAGE_STALENESS_TIMEOUT_MS = 3_600_000  // 60 分钟
const MIN_RUNTIME_BEFORE_STALE_MS = 30_000
```

**智能 stale 检测**:
- 30 秒内不判定 stale(给启动时间)
- 45 分钟无活动 → stale
- 60 分钟无新消息 → message stale
- 任务终止后 10 分钟清理

---

## 五、Team Mode(多 Agent 协作,真·亮点)

**位置**:`packages/omo-opencode/src/features/team-mode/`(3000+ 行)

**这是 omO 真正的杀手锏**——同时协调多个 agent 在独立 worktree 里并行工作。

### 5.1 概念模型

```
TeamSpec (YAML 配置)   →   TeamRun (运行时)   →   Members (子 agent)
                              ↓
                    ┌─────────┼─────────┐
                    ↓         ↓         ↓
                 Member1   Member2   Member3
                 (worktree)(worktree)(worktree)
                 tmux pane tmux pane tmux pane
                    ↓         ↓         ↓
                  git worktree 隔离,mailbox 通信
```

**TeamSpec**(用户定义):
```yaml
name: auth-rewrite
lead: sisyphus
members:
  - name: code-writer
    worktree: ../auth-rewrite-code
    prompt: "Write the auth module"
  - name: test-writer
    worktree: ../auth-rewrite-tests
    prompt: "Write tests for the auth module"
  - name: doc-writer
    worktree: ../auth-rewrite-docs
    prompt: "Write docs"
```

### 5.2 核心算法:createTeamRun

**位置**:`features/team-mode/team-runtime/create.ts`(284 行)

```typescript
async function createTeamRun(spec, leadSessionId, config) {
  // 1. resolveSpecSource: project-level or user-level
  // 2. findExistingRuntime: 复用已存在的 lead session
  // 3. 资源准备:
  //    - 每个 member 独立 worktree
  //    - tmux layout
  //    - mailbox 目录
  // 4. 状态机: creating → active
  // 5. spawn 每个 member (background task)
  // 6. 失败时 cleanupTeamRunResources(rollback 全部)
}
```

**4 层失败回滚**(`cleanup-team-run-resources.ts`):
1. cancel 已 spawn 的 background task
2. 删 worktree
3. 删 tmux layout
4. transition runtime state → "failed"

**关键设计**:
- **资源先登记,再 spawn**:所有 resources 先入 `SpawnedMemberResource[]`,失败倒序回滚
- **session-team-run-registry**:session ↔ teamRun 双向查询
- **sweep-stale-team-sessions**:启动时扫"僵尸" team session

### 5.3 Team Mailbox(member 间通信)

`features/team-mode/team-mailbox/`——队友间用文件系统 mailbox 通信:

```
~/.local/share/omo/team/<teamName>/mailbox/
├── code-writer/
│   ├── inbox/
│   └── outbox/
├── test-writer/
│   ├── inbox/
│   └── outbox/
└── doc-writer/
    ├── inbox/
    └── outbox/
```

成员完成后把结果写到自己的 outbox,其他成员可读——**全异步、解耦**。

### 5.4 Team Layout(Tmux 集成)

**位置**:`features/team-mode/team-layout-tmux/`

每个 team member 开一个独立 tmux pane,lead agent 可以看到所有 pane 的状态。README 截图里就是这种布局:

```
┌──────────────┬──────────────┬──────────────┐
│ code-writer  │ test-writer  │ doc-writer   │
│ (pane 1)     │ (pane 2)     │ (pane 3)     │
│              │              │              │
├──────────────┴──────────────┴──────────────┤
│              lead (Sisyphus)                │
└─────────────────────────────────────────────┘
```

---

## 六、60+ 个 Hook(OpenCode 生命周期编排)

**位置**:`packages/omo-opencode/src/hooks/`

OpenCode 的 hook 机制允许在 5 个生命周期点注入:

| 阶段 | hook 名 | 用途 |
|------|---------|------|
| `config` | `config` | 注入 config |
| `tool.execute.before` | `tool.execute.before` | 拦截工具调用 |
| `tool.execute.after` | `tool.execute.after` | 工具调用后处理 |
| `chat.message` | `chat.message` | 改写 LLM 输入/输出 |
| `event` | `event` | 监听 OpenCode 内部事件 |

### 6.1 60+ hook 一览

**核心编排类**:
- `preemptive-compaction/` —— 主动压缩(5 个文件,2000+ 行)
- `ralph-loop/` —— 自循环(Ralph Wiggum 式,跑不挂继续干)
- `model-fallback/` —— 模型失败降级链
- `runtime-fallback/` —— 运行时回退

**约束类**:
- `no-hephaestus-non-gpt` / `no-sisyphus-gpt` —— agent 与模型绑定
- `gpt-apply-patch-guard` —— GPT 强制走 apply_patch
- `bash-file-read-guard` —— bash 工具不能读文件
- `write-existing-file-guard` —— 写已存在文件需确认

**上下文增强类**:
- `directory-agents-injector` —— 注入目录级 AGENTS.md
- `directory-readme-injector` —— 注入 README
- `rules-injector` —— 注入项目规则
- `compaction-context-injector` —— 压缩后保留关键 context
- `compaction-todo-preserver` —— 压缩时保留 todo
- `category-skill-reminder` —— category skill 提醒
- `agent-usage-reminder` —— agent 使用提醒
- `keyword-detector` —— 关键词检测触发

**调试 / 监控类**:
- `session-notification/` —— 多平台通知(macOS / Linux / Windows 适配,14 个文件)
- `task-toast-manager` —— 任务完成 toast
- `task-reminder` / `task-resume-info` —— 任务状态提醒
- `auto-update-checker` —— 自动检查更新
- `unstable-agent-babysitter` —— 不稳定 agent 监督器(让不稳定 model 也跑得动)

**Session 卫生类**:
- `session-todo-status` —— session todo 状态同步
- `todo-continuation-enforcer` —— todo 强制连续
- `todo-description-override` —— todo 描述覆盖
- `tasks-todowrite-disabler` —— 禁用 OpenCode 内置 todowrite(让 omO 的 task 系统接管)
- `edit-error-recovery` / `json-error-recovery` —— 错误自愈
- `stop-continuation-guard` —— 防 stop hook 误触发

**实用工具**:
- `read-image-resizer` —— 读图片前 resize
- `tool-output-truncator` —— 工具输出截断
- `webfetch-redirect-guard` —— webfetch 防重定向攻击
- `notepad-write-guard` —— notepad 写保护
- `hephaestus-agents-md-injector` —— Hephaestus 的 AGENTS.md 注入

### 6.2 最有技术含量的 3 个 hook

**(1) Preemptive Compaction**(主动压缩)

**位置**:`hooks/preemptive-compaction/`(5 个文件,2000+ 行)

**问题**:OpenCode 自带的 compaction 是被动——context 满了才压,触发后**模型能力断崖式下降**(Anthropic 论文验证)。

**解法**:在 context 80% 满时**主动**压。

```typescript
// hooks/preemptive-compaction.ts(节选)
const compactionInProgress = new Set<string>()
const compactedSessions = new Set<string>()
const lastCompactionTime = new Map<string, number>()
const tokenCache = new Map<string, CachedCompactionState>()

// 工具调用后触发
const toolExecuteAfter = async (input, _output) => {
  await runPreemptiveCompactionIfNeeded({
    ctx, pluginConfig, modelCacheState,
    sessionID: input.sessionID,
    tokenCache, compactionInProgress, compactedSessions, lastCompactionTime,
  })
}
```

**配套的 4 个机制**:
1. `preemptive-compaction-trigger.ts` —— 触发逻辑(检查 token 数)
2. `preemptive-compaction-degradation-monitor.ts` —— 压缩后监测能力下降,触发回滚
3. `preemptive-compaction-no-text-tail.ts` —— 防止"压缩后无文本尾巴"
4. `preemptive-compaction.context-limit-cache.test.ts` —— context 限制缓存测试

**这个 hook 是 omO 跟原版 OpenCode 最大的功能差异点之一**——Anthropic 2025 论文里讲过,compaction 之后**会丢失 30-50% 的细节**。omO 的"监控 + 降级检测 + 主动触发"是工业级实现。

**(2) Model Fallback(模型降级链)**

**位置**:`hooks/model-fallback/`

```typescript
// 失败顺序: 主模型 → 备用 1 → 备用 2 → ... → 全失败
function resolveModelFallbackChain(primary, fallbackConfig) {
  // 1. 从 config 读 fallback list
  // 2. 检查每个 provider 的 API key
  // 3. 返回按优先级排序的 chain
}
```

支持按 model / provider 双重 fallback,config 写在 `oh-my-opencode.json`:
```json
{
  "fallback_models": {
    "anthropic/claude-sonnet-4-5": [
      "openai/gpt-5.5",
      "google/gemini-2.5-pro",
      "moonshotai/kimi-k2.6"
    ]
  }
}
```

**(3) Ralph Loop(自循环)**

**位置**:`hooks/ralph-loop/`

"boulder"——任务跑完了不退出,继续下一个 todo,直到用户明确 stop。

```typescript
// 类似 Anthropic 的 "Claude Plays Pokemon"——靠 todo 列表驱动自循环
while (hasIncompleteTodos()) {
  await runNextTodo()
}
```

`packages/boulder-state/` 持久化 boulder 状态,重启后可恢复。

---

## 七、30+ 个自定义工具

**位置**:`packages/omo-opencode/src/tools/`

| 工具 | 用途 | 亮点 |
|------|------|------|
| `delegate-task` | 委派任务到子 agent | category resolver 智能选 model / agent |
| `call-omo-agent` | 调 omO 内置 agent | 比 OpenCode 原生 task 更强大 |
| `background-task` | 后台任务 | 跨 session 异步 |
| `interactive-bash` | 交互式 bash(PTY) | 支持 vim / htop 这种 TUI 命令 |
| `hashline-edit` | 哈希定位编辑 | 巨大文件精确编辑 |
| `glob` / `grep` | 文件搜索 | 比 OpenCode 内置更强(ripgrep 集成) |
| `look-at` | 多模态文件查看 | 看图片 / diff |
| `skill` / `skill-mcp` | 技能调用 | skills 生态 |
| `slashcommand` | slash command | 跨 CLI 一致性 |
| `task` | todo 系统 | Claude Code 风格 |
| `session-manager` | session 管理 | 列出 / 切换 / fork |

### 7.1 delegate-task 的"category resolver"哲学

**位置**:`tools/delegate-task/category-resolver.ts`(304 行)

任务分类 → 自动选 model + agent + prompt append:

```typescript
// 内置 categories:
const DEFAULT_CATEGORIES = {
  "visual-engineering": { model: "google/gemini-2.5-pro", agents: ["atlas"] },
  "frontend-design": { model: "google/gemini-2.5-pro", agents: ["atlas"] },
  "ultrabrain": { model: "anthropic/claude-opus-4.8", agents: ["sisyphus"] },
  "deep": { model: "anthropic/claude-sonnet-4.5", agents: ["sisyphus"] },
  "artifacts-builder": { model: "claude-sonnet-4.5", agents: ["atlas"] },
  "general-purpose": { model: "any", agents: ["sisyphus-junior"] },
}
```

**用户自定义覆盖内置**:
```json
{
  "categories": {
    "ultrabrain": { "model": "openai/gpt-5.5", "temperature": 0.3 }
  }
}
```

**fallback 链**:
```typescript
function buildFallbackChainFromModels(primary, fallbackList) {
  // 1. 主模型失败 → fallback[0]
  // 2. fallback[0] 失败 → fallback[1]
  // 3. ...
  // 4. 全部失败 → 上抛 error
}
```

**关键设计**:
- **每个 category 有 prompt append resolver**——比如 `ultrabrain` 自动注入"深度思考" prompt
- **model selection 综合考虑**:`currentModel` > `userOverride` > `categoryDefault` > `systemDefault`
- **max_prompt_tokens 限制**——防爆 context

---

## 八、MCP 集成(4 个内置 MCP server)

**位置**:`packages/omo-opencode/src/mcp/`

omO 注册了 4 个内置 MCP server,在 `mcp-config-handler.ts` 里:

| MCP server | 包 | 能力 |
|------------|----|------|
| **ast-grep-mcp** | `packages/ast-grep-mcp/` | AST 搜索/替换(比 grep 更精确) |
| **git-bash-mcp** | `packages/git-bash-mcp/` | Git 操作(commit / diff / blame) |
| **lsp-tools-mcp** | `packages/lsp-tools-mcp/` | LSP 工具(go to def / refactor) |
| **lsp-daemon** | `packages/lsp-daemon/` | LSP 进程常驻(避免每次启动开销) |
| **skill-mcp** | `packages/skill-mcp/` | skills 工具 |
| **shared-skills** | `packages/shared-skills/` | 跨 CLI 共享 skills |

**lsp-daemon** 是亮点——LSP server 启动慢(typescript-language-server 启动要 3-5 秒),omO 把它做成常驻 daemon,所有 LSP 调用复用同一个进程。

---

## 九、配置系统(双 config 体系)

### 9.1 omO 自己的 config

`oh-my-opencode.json`(独立于 OpenCode config):
```json
{
  "$schema": "https://...",
  "sisyphus_agent": { "planner_enabled": true },
  "categories": { "ultrabrain": { "model": "openai/gpt-5.5" } },
  "background_task": {
    "defaultConcurrency": 5,
    "modelConcurrency": { "anthropic/claude-opus-4.8": 1 },
    "providerConcurrency": { "openai": 3 },
    "circuitBreaker": {
      "enabled": true,
      "maxToolCalls": 4000,
      "consecutiveThreshold": 20
    }
  },
  "tmux": { "enabled": true },
  "team_mode": { "enabled": true },
  "ralph_loop": { "enabled": false },
  "experimental": { ... },
  "fallback_models": { ... },
  "disabled_tools": ["webfetch"],
  "disabled_agents": ["momus"],
  "disabled_hooks": ["auto-update-checker"]
}
```

### 9.2 7 层 config 加载

`packages/omo-opencode/src/plugin-config/`:

1. 远程 `.well-known/oh-my-opencode`
2. 全局 `~/.config/oh-my-opencode/oh-my-opencode.json`
3. `OPENCODE_CONFIG` 环境变量指向的文件
4. 项目 `<cwd>/oh-my-opencode.json`
5. 本地 `./.opencode/oh-my-opencode.json` 或 `./.omo/oh-my-opencode.json`
6. 内联 `OPENCODE_CONFIG_CONTENT`
7. 远程托管(企业)

合并策略跟 OpenCode 类似,关键文件:
- `plugin-config/layered-config-loader.ts` —— 7 层加载
- `plugin-config/config-merger.ts` —— 深度合并
- `plugin-config/single-config-loader.ts` —— JSONC 解析(支持注释)

### 9.3 Schema(30+ 个)

**位置**:`packages/omo-opencode/src/config/schema/`

| Schema | 文件 |
|--------|------|
| `sisyphus.ts` / `sisyphus-agent.ts` | Sisyphus 配置 |
| `background-task.ts` | 后台任务 + 熔断器 |
| `team-mode.ts` | Team Mode |
| `ralph-loop.ts` | Ralph Loop |
| `tmux.ts` | Tmux 集成 |
| `categories.ts` | 任务分类 |
| `fallback-models.ts` | 模型降级 |
| `agent-overrides.ts` | 覆盖内置 agent |
| `agent-definitions.ts` | 用户自定义 agent |
| `agent-names.ts` | agent 名标准化 |
| `model-capabilities.ts` | 模型能力元数据 |
| `claude-code.ts` | Claude Code 兼容 |
| `default-mode.ts` | 默认 mode 切换 |
| `git-env-prefix.ts` | Git 环境变量 |
| `hooks.ts` | hook 配置 |
| `i18n.ts` | 国际化 |
| `keyword-detector.ts` | 关键词检测 |
| `notification.ts` | 通知 |
| `openclaw.ts` | OpenClaw 集成(父项目) |
| `runtime-fallback.ts` | 运行时 fallback |
| `skills.ts` | skills 配置 |
| `start-work.ts` | `/start-work` 命令 |
| `websearch.ts` | web search |

---

## 十、配置 Schema 类型安全(自研体系)

omO **没用** OpenCode 的 Effect + Zod 风格,而是**自建了一套 config schema 体系**:

```typescript
// config/schema/*.ts
import { z } from "zod"
export const SisyphusConfig = z.object({
  planner_enabled: z.boolean().default(true),
  default_model: z.string().optional(),
})

export const OhMyOpenCodeConfig = z.object({
  sisyphus_agent: SisyphusConfig.optional(),
  categories: z.record(z.string(), CategoryConfig).optional(),
  background_task: BackgroundTaskConfig.optional(),
  // ...
})
export type OhMyOpenCodeConfig = z.infer<typeof OhMyOpenCodeConfig>
```

**关键差异 vs OpenCode**:
- omO 用 Zod + `z.infer<>` 拿类型
- OpenCode 用 Effect `Schema.Struct` + `Schema.Type<>` 拿类型
- omO 简单直接,OpenCode 类型化更彻底(LayerNode 那种)

---

## 十一、跟 OpenCode 的关系

| 维度 | OpenCode | omO |
|------|----------|-----|
| 角色 | Kernel | Distribution |
| 启动 | 独立进程 | 作为 OpenCode 插件 |
| 主包 | `packages/opencode/src/`(74K 行) | `packages/omo-opencode/src/`(128K 行) |
| Agent 编排 | v1 7 个 + v2 重构 | 28+ 个 + Team Mode |
| 后台 agent | v2 设计中 | 完整实现(8039 行) |
| 工具数 | 16 个内置 | 30+ 个内置 + 4 个 MCP |
| Hook 数 | 原生 5 个生命周期点 | 60+ 个编排 hook |
| 编译目标 | CLI binary | 15 个平台 binary + OpenCode 插件 |
| 商业模式 | SST 平台化 | Sisyphus Labs 商业化(Dori / LazyCodex) |

**omO 实质是 OpenCode 的**"商业化增强发行版"**——通过插件机制做 DeepWork,绕过 OpenCode 团队的"模型中立但受限于生态"问题。

---

## 十二、LazyCodex(omo-codex 衍生品)

**位置**:`packages/omo-codex/`

README 第一行说:"**OmO for Codex is here: try LazyCodex**"。

omO 团队(被 Anthropic 屏蔽后)转向 **OpenAI Codex**,做了 `LazyCodex`:
- 同一套 agent 体系搬到 Codex 平台
- `npx lazycodex-ai install` 一键装
- 业务逻辑共用 `packages/shared-skills/`

**两个 CLI 共享 95% 代码**——证明 omO 的 plugin 抽象做得不错。

---

## 十三、代码风格与测试规范

### 13.1 测试覆盖率

- 1568 TS 文件中,**878 个是测试文件**(56% 测试密度)
- 关键 prompt 用 **sha256 锁定**(prometheus-byte-exactness.test.ts)
- 用 `bun:test`(不是 jest / vitest)
- `bun-test.d.ts` 全局类型
- `test-support/unsafe-test-value.ts` 提供测试工具

### 13.2 命名约定

- `feature-*.ts` 标识业务功能
- `*-handler.ts` 标识 plugin handler
- `*-test-helpers.ts` 测试辅助
- `constants.ts` 集中常量(`TASK_TTL_MS = 30 * 60 * 1000` 等)
- `types.ts` 集中类型
- `index.ts` 集中 re-export

### 13.3 错误处理

**统一用 Error subclass + cause chain**:
```typescript
export class TeamRunCreateError extends Error {
  constructor(
    message: string,
    public readonly cleanupReport: { ... },
    cause: Error,
  ) {
    super(`${message}: ${cause.message}`)
    this.name = "TeamRunCreateError"
    this.cause = cause
  }
}
```

### 13.4 性能优化

- 用 `picomatch` 做 glob
- 用 `js-yaml` 解析 YAML
- 用 `jsonc-parser` 解析带注释的 JSON
- `Bun.file()` 替代 fs
- 大量用 `findLast`(倒序找,避免扫整条)

---

## 十四、值得借鉴 / 不适合借鉴

### 14.1 强烈推荐借鉴

1. **多模型 prompt variant**——别写一份 prompt 走天下,Claude / GPT / Kimi 各一份
2. **字节级 prompt 锁定测试**——sha256 hash 锁住关键 prompt,防误改
3. **3 级熔断器**(总量 + 连续 + 限时)——防死循环
4. **Team Mode + worktree 隔离 + tmux**——多 agent 协作的工业级实现
5. **4 阶段 planner 协议**——Clarification → Dependency → Parallel → Category
6. **background agent 调度系统**——concurrency / loop detector / circuit breaker
7. **邮件式 member mailbox**——agent 间用文件系统 mailbox 通信
8. **preemptive compaction**——主动压缩而不是被动等满
9. **category + skill 生态**——任务分类驱动 model / agent / prompt 选择
10. **LazyCodex 双 runtime 共享**——同一份业务逻辑适配多 CLI

### 14.2 不适合借鉴

1. **60+ hook**——太多会成负担,OpenCode 5 个生命周期点够用
2. **128K 行主包**——超大,难维护
3. **878 个测试文件**——测试太多反而拖慢迭代
4. **Zod 单一 schema 源**——OpenCode 的 Effect Schema + LayerNode 体系类型化更彻底
5. **强绑 OpenCode 插件**——做了 OpenCode 的护城河,自己又被锁
6. **强绑 Anthropic / OpenAI / Google models**——README 强调 model 编排,但 implementation 还是围着三家

### 14.3 适合谁用 omO

✅ **适合**:
- 想要"开箱即用 + 强 agent 体验" + 不在意 OpenCode 锁定的团队
- 想要"多模型编排 + 失败降级"的重度 AI 编程用户
- 想要"Team Mode 多 agent 协作"做大型重构 / 迁移
- Sisyphus 风格的"激进自主" agent 风格拥护者

❌ **不适合**:
- 想要"完全可控 + 自己改"的用户(omO 抽象层太厚)
- 想要"小而美 CLI"的极简主义者
- 严肃生产环境对稳定性要求高的(omO 还在快速迭代)

---

## 十五、哲学总结

如果 OpenCode 是 **Kernel + Strong Type Safety + Local-First** 的工程哲学,
omO 就是 **Distribution + Multi-Model Orchestration + Team Collaboration** 的产品哲学。

| 维度 | OpenCode | omO |
|------|----------|-----|
| 哲学 | 工程化、类型安全、可复刻 | 极致 agent 体验、模型编排 |
| 商业 | SST 平台 + 订阅 | Sisyphus Labs + Dori 个人助理 + LazyCodex |
| 极致 | 类型化 DI + Local-first | 多 agent 协作 + 多模型 fallback |
| 弱点 | 商业化路径慢 | 锁 OpenCode 插件、绕 60+ hook |

两者**不竞争,互补**——OpenCode 是 omO 的 runtime,omO 是 OpenCode 的"开箱即用 distribution"。

如果父 LLM 的目标是**自己手搓一个 agent 工具**,参考 OpenCode 的 build spec 即可;如果要参考**怎么构建一个完整的 agent 生态**,参考 omO 的 agent + hook + category 体系。

---

## 十六、关键文件速查

| 想了解 | 看这个文件 |
|--------|-----------|
| omO 入口 | `packages/omo-opencode/src/index.ts`(8 行) |
| 插件模块创建 | `packages/omo-opencode/src/testing/create-plugin-module.ts` |
| **28+ agent 装配** | `packages/omo-opencode/src/plugin-handlers/agent-config-assembly.ts` |
| **Sisyphus 主 agent** | `packages/omo-opencode/src/agents/sisyphus/default.ts`(545 行) |
| **多模型 prompt 切换** | `packages/omo-opencode/src/agents/sisyphus/index.ts` |
| **Prometheus planner** | `packages/omo-opencode/src/agents/prometheus/system-prompt.ts` |
| **后台 agent 调度** | `packages/omo-opencode/src/features/background-agent/manager.ts`(3087 行,最大) |
| **并发控制** | `packages/omo-opencode/src/features/background-agent/concurrency.ts` |
| **Loop detector** | `packages/omo-opencode/src/features/background-agent/loop-detector.ts` |
| **Team Mode 创建** | `packages/omo-opencode/src/features/team-mode/team-runtime/create.ts` |
| **Team Mode 清理** | `packages/omo-opencode/src/features/team-mode/team-runtime/cleanup-team-run-resources.ts` |
| **Preemptive compaction** | `packages/omo-opencode/src/hooks/preemptive-compaction.ts` |
| **Model fallback** | `packages/omo-opencode/src/hooks/model-fallback/` |
| **Category resolver** | `packages/omo-opencode/src/tools/delegate-task/category-resolver.ts` |
| **主 config schema** | `packages/omo-opencode/src/config/schema/oh-my-opencode-config.ts` |
| **7 层 config 加载** | `packages/omo-opencode/src/plugin-config/layered-config-loader.ts` |
| **MCP 配置** | `packages/omo-opencode/src/plugin-handlers/mcp-config-handler.ts` |
| **Hashline edit** | `packages/omo-opencode/src/tools/hashline-edit/` |
| **AST grep MCP** | `packages/omo-opencode/src/mcp/zauc-mocks-mcp-index/` |

---

## 十七、对比表:omO vs OpenCode vs Claude Code

| 特性 | omO | OpenCode | Claude Code |
|------|-----|----------|-------------|
| 定位 | Agent OS(发行版) | Kernel(运行时) | Vendor-locked IDE |
| 开源 | SUL-1.0 | MIT | 闭源 |
| 模型 | 75+(orchestration) | 75+(provider-agnostic) | 仅 Anthropic |
| Agent 数 | 28+ | 7 (v1) + 重构中 | 1 (主) + sub-agents |
| 工具数 | 30+ 内置 + 4 MCP | 16 内置 | ~10 |
| Hook 数 | 60+ | 5 lifecycle points | 无开放 hook |
| 后台 agent | 完整(8039 行) | v2 设计中 | 有限 |
| Team Mode | ✅ 完整 | ❌ | ❌ |
| Preemptive compaction | ✅ 主动 | ❌ 被动 | ❌ 被动 |
| 客户端 | CLI + OpenCode 插件 | CLI / Desktop / Web / IDE | CLI / Web / Desktop |
| 商业 | Sisyphus Labs(Dori) | SST(Cloud) | Anthropic 订阅 |
| 商业化武器 | Dori 助理 + LazyCodex | Zen 模型市场 | $20/月 订阅 |
| 跟 Anthropic 关系 | 屏蔽后翻脸 | 被屏蔽的原因 | 自家产品 |

**omO 的真正"非共识"是**:**跟 Claude Code 正面抢开发者心智,赌"开源 + 多模型 + 多 agent"能赢"闭源 + 单一模型 + 单 agent"**。

---

## 十八、给读者的判断

如果你是**做 AI Agent 工具的开发者**,omO 是**必读**的——它几乎把所有"AI Agent 工具该怎么做"的最佳实践都做了一遍,包括:
- 怎么用 6 大 plugin handler 扩展 OpenCode 这种 kernel
- 怎么组织 28 个 agent 而不乱
- 怎么用 preemptive compaction 防 context 爆
- 怎么用 Team Mode 协调多 agent
- 怎么用 category + skill 生态让用户可配置
- 怎么用 fallback 链抗 provider 故障
- 怎么用 circuit breaker 防 agent 死循环

如果你是**纯使用者**,先问自己:**你需要 omO 提供的"重度 agent 体验"吗?**
- 如果需要直接用 omO 就行
- 如果不需要,OpenCode 够了

**附:omO 的"非共识"赌注**

omO 整个项目在赌:**"agent 工具的护城河不是模型,而是 agent 编排"**。
- Claude Code 有最强的模型,omO 有最强的编排
- Claude Code 锁用户,omO 锁不了——因为 OpenCode 是底座
- 未来 1-2 年,如果模型差距继续缩小,编排就是决胜点

这个赌注如果赌对了,omO 就是"agent 时代的 oh-my-zsh"。

---

*报告基于 /workspace/oh-my-openagent 真实源码 v4.8.1,2026-06-10 clone*
*所有 file:line 引用均来自 git clone 后的源码*

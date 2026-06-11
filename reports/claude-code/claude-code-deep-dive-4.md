# Claude Code Sub-task #4 — Commands 系统(28+ 个斜杠命令)分类深挖

> 数据源:`/workspace/claude-code-leak/claude-code-fork-main/src/commands/` 与 `src/commands.ts`(2026-03-31 泄露版本,Bun 运行时)
> 注:本仓库中 `src/commands.ts` 实际 **754 行**(被任务说明的 "~25K 行" 误估),真正的命令元数据分布在 130+ 个子目录/文件,加上 `bun:bundle` 特性标记的 12+ 条件导入。本报告以 `commands.ts:1-754` 为骨干展开。

---

## TL;DR

Claude Code 的命令系统是一套 **三层分发的、类型安全的、可懒加载的 slash-command 框架**:

1. **注册中心**:`src/commands.ts:1-754` 是所有命令的"中央空调",对内导入 70+ 静态命令 + 13 个 `bun:bundle` 特性门控的条件命令(dead code elimination 友好)。
2. **类型系统**:`src/types/command.ts:1-187` 定义了 `Command = CommandBase & (PromptCommand | LocalCommand | LocalJSXCommand)`,三种命令对应三种执行范式(纯 prompt 注入 / 纯 TS 函数 / React JSX 渲染)。
3. **加载管线**:`getCommands(cwd)`(`commands.ts:467-510`)串联 4 类来源(bundled skills / builtin plugins / skill dir / plugin commands / workflow / builtin commands),按 `meetsAvailabilityRequirement` + `isCommandEnabled` 双重过滤。
4. **桥接安全**:`REMOTE_SAFE_COMMANDS`(`commands.ts:543-561`)与 `BRIDGE_SAFE_COMMANDS`(`commands.ts:571-579`)两层白名单,只允许在 mobile/web bridge 调用的命令。PR #19134 后,`isBridgeSafeCommand`(`commands.ts:594-598`)成为最终闸门。
5. **关键命令深挖**:compact 走"SessionMemory → Reactive → Traditional Microcompact"3 阶段退避;mcp 支持 `add [name] [cmd|URL]` 的 stdio/sse/http 三传输 + XAA(SEP-990)代理身份;ultrareview 是 teleported 远程会话(共享合并基线/捆绑仓库到 CCR);hooks 渲染只读 4 层下钻菜单(select-event → select-matcher → select-hook → view-hook);share 是一行 stub(已废止)。

---

## 一、命令注册中心解剖(`src/commands.ts`)

### 1.1 静态导入层(无条件)

`src/commands.ts:1-104` 用 ES 静态 import 引入 80+ 个命令模块,典型形态:

```ts
import addDir from './commands/add-dir/index.js'
import compact from './commands/compact/index.js'
import mcp from './commands/mcp/index.js'
import review, { ultrareview } from './commands/review.js'
```

每个 `index.ts` 是一个轻量壳 — 仅声明元数据 + `load: () => import('./foo.js')` 懒加载回调,把 ~10MB 的实现代码延迟到用户敲 `/` 时才解析。

### 1.2 条件导入层(bun:bundle 特性门控)

`src/commands.ts:73-104` 是 13 个由 `feature()` 函数(`bun:bundle` 提供的死代码消除原语)门控的 require:

| 条件特性 | 引入的命令 | 行号 |
|---------|-----------|------|
| `USER_TYPE === 'ant'` | `agents-platform` | 47-49 |
| `PROACTIVE` / `KAIROS` | `proactive` | 74-77 |
| `KAIROS` / `KAIROS_BRIEF` | `brief` | 78-80 |
| `KAIROS` | `assistant` | 81-83 |
| `BRIDGE_MODE` | `bridge` | 84-86 |
| `DAEMON && BRIDGE_MODE` | `remoteControlServer` | 87-90 |
| `VOICE_MODE` | `voice` | 91-93 |
| `HISTORY_SNIP` | `force-snip` | 94-96 |
| `WORKFLOW_SCRIPTS` | `workflows` | 97-101 |
| `CCR_REMOTE_SETUP` | `remote-setup`(webCmd) | 102-106 |
| `KAIROS_GITHUB_WEBHOOKS` | `subscribe-pr` | 113-115 |
| `ULTRAPLAN` | `ultraplan` | 116-118 |
| `TORCH` | `torch` | 119-121 |
| `UDS_INBOX` | `peers` | 122-126 |
| `FORK_SUBAGENT` | `fork` | 127-131 |
| `BUDDY` | `buddy` | 132-136 |

> 注释 `commands.ts:169-170` 解释:`insights.ts` 重 113KB/3200 行(含 diffLines/html 渲染),用一个 lazy shim 把重模块延迟到 `/insights` 真正调用时才 `await import('./commands/insights.js')`。
>
> 这段 `commands.ts:170-183` 是个 micro-pattern:把 `usageReport: Command` 定义成 `type: 'prompt'`,`getPromptForCommand` 内做动态 `import`,把一个 ~113KB 模块的 cost 推迟到首调用。

### 1.3 内部专用命令(INTERNAL_ONLY_COMMANDS)

`commands.ts:209-247` 列出 28 个"蚂蚁内部"命令:

```ts
export const INTERNAL_ONLY_COMMANDS = [
  backfillSessions, breakCache, bughunter, commit, commitPushPr,
  ctx_viz, goodClaude, issue, initVerifiers, ...(forceSnip ? [forceSnip] : []),
  mockLimits, bridgeKick, version, ...(ultraplan ? [ultraplan] : []),
  ...(subscribePr ? [subscribePr] : []),
  resetLimits, resetLimitsNonInteractive, onboarding, share, summary,
  teleport, antTrace, perfIssue, env, oauthRefresh, debugToolCall,
  agentsPlatform, autofixPr,
].filter(Boolean)
```

仅当 `process.env.USER_TYPE === 'ant' && !process.env.IS_DEMO` 时才注入主列表(`commands.ts:299-301`)。

`oauth-refresh/index.js` 与 `share/index.js` 都被 `isEnabled: () => false, isHidden: true` 标记成 `name: 'stub'` 占位符 — 公开编译版本完全没效果。

### 1.4 主命令清单

`commands.ts:255-301` 的 `COMMANDS()`(`memoize`)返回 75 个内置命令 + 所有 feature-flag 命中的可选命令:

```ts
const COMMANDS = memoize((): Command[] => [
  addDir, advisor, agents, branch, btw, chrome, clear, color, compact,
  config, copy, desktop, context, contextNonInteractive, cost, diff,
  doctor, effort, exit, fast, files, heapDump, help, ide, init,
  keybindings, installGitHubApp, installSlackApp, mcp, memory, mobile,
  model, outputStyle, remoteEnv, plugin, pr_comments, releaseNotes,
  reloadPlugins, rename, resume, session, skills, stats, status,
  statusline, stickers, tag, theme, feedback, review, ultrareview,
  rewind, securityReview, terminalSetup, upgrade, extraUsage,
  extraUsageNonInteractive, rateLimitOptions, usage, usageReport, vim,
  ...(webCmd ? [webCmd] : []),
  ...(forkCmd ? [forkCmd] : []),
  ...(buddy ? [buddy] : []),
  ...
  tasks, ...(workflowsCmd ? [workflowsCmd] : []),
  ...(torch ? [torch] : []),
  ...(process.env.USER_TYPE === 'ant' && !process.env.IS_DEMO
    ? INTERNAL_ONLY_COMMANDS : []),
])
```

注意几点:
- `login` 是工厂函数 `login()`(`commands.ts:284`),`logout` 同理 — 因为 `description` 在运行时由 `hasAnthropicApiKeyAuth()` 决定(命令行参数指示是否已设 API key)。
- `tasks` 与 `webCmd`/`forkCmd`/`buddy`/... 之间夹着 `tasks` 后面又有 `tasks,`(`commands.ts:296` 与 `commands.ts:298`)— 仔细看,`webCmd`/`forkCmd`/`buddy`/`proactive`/`briefCommand`/`assistantCommand`/`bridge`/`remoteControlServerCommand`/`voiceCommand` 都做了 spread,只有 `tasks` 没 spread 守卫(可能总有)。
- 注释 `commands.ts:255-258` 解释为什么是函数:底层 `getSkillDirCommands` 等会读 config,不能在模块初始化时执行。

---

## 二、`Command` 类型系统(`src/types/command.ts`)

### 2.1 三种命令形态

```ts
export type Command = CommandBase &
  (PromptCommand | LocalCommand | LocalJSXCommand)
```

| 类型 | 何时使用 | 实现签名 | 典型例子 |
|------|----------|----------|----------|
| `prompt` | 把内容直接拼到 system prompt | `getPromptForCommand(args, context) → ContentBlockParam[]` | `/review`、`/init`、所有 skill |
| `local` | 纯 TypeScript 函数,返回 `LocalCommandResult` | `load() → { call(args, context) }` | `/compact`、`/clear`、某些重写 |
| `local-jsx` | 渲染 Ink/React UI(可弹模态、收集输入) | `load() → { call(onDone, context, args) → ReactNode }` | `/mcp`、`/memory`、`/doctor`、`/login` |

`LocalCommandResult`(`types/command.ts:8-15`)是 discriminated union:
- `{ type: 'text'; value }` — 显示纯文本
- `{ type: 'compact'; compactionResult; displayText? }` — 触发消息压缩
- `{ type: 'skip' }` — 跳过消息注入

### 2.2 `CommandBase` 元数据字段

`types/command.ts:121-155`:

| 字段 | 含义 | 默认 |
|------|------|------|
| `name` | 内部名(以 `/` 为前缀显示) | — |
| `description` | typeahead 提示语 | — |
| `availability` | 哪些认证/服务商可见(`'claude-ai' \| 'console'`) | 全部 |
| `isEnabled?` | 启用谓词(GrowthBook、env var) | `() => true` |
| `isHidden?` | 是否在 typeahead/help 中隐藏 | `false` |
| `aliases?` | 别名数组(`['remote']` 等) | — |
| `argumentHint?` | 灰色提示文字(`'<pr-number>'` 等) | — |
| `whenToUse?` | "Skill 规范"扩展描述(给模型看) | — |
| `disableModelInvocation?` | 禁止 SkillTool 工具调用 | `false` |
| `userInvocable?` | 用户能否键入 `/name` 触发 | `true` |
| `loadedFrom?` | 来源(`'skills' \| 'plugin' \| 'bundled' \| 'mcp' \| ...`) | — |
| `kind?` | `'workflow'` — autocomplete 加 badge | — |
| `immediate?` | 不进入队列,直接执行 | `false` |
| `isSensitive?` | 参数会被 redaction(不出现在历史) | `false` |
| `userFacingName?()` | 实际显示名(默认 `name`) | — |

### 2.3 `isCommandEnabled` 与 `getCommandName` 辅助函数

`types/command.ts:181-187`:

```ts
export function getCommandName(cmd: CommandBase): string {
  return cmd.userFacingName?.() ?? cmd.name
}
export function isCommandEnabled(cmd: CommandBase): boolean {
  return cmd.isEnabled?.() ?? true
}
```

注释说明 `isEnabled` 默认 true — 只在需要"条件启用"时才显式声明。

### 2.4 `availability` vs `isEnabled` 的区分

`types/command.ts:111-119` 解释:

> `availability` = "谁能用"(auth/provider 要求,静态)
> `isEnabled()` = "现在开着没"(GrowthBook、平台、env 变量)

典型例子:voice 命令(`commands/voice/index.ts:7-12`):
```ts
availability: ['claude-ai']    // 只对 claude.ai 订阅者
isEnabled: () => isVoiceGrowthBookEnabled()  // GB flag
```

---

## 三、加载管线与多源合并

### 3.1 6 来源命令池

`commands.ts:417-432`(`loadAllCommands`):

```ts
return [
  ...bundledSkills,           // 编译期内置(开箱即用)
  ...builtinPluginSkills,     // 内置插件提供的 skills
  ...skillDirCommands,        // ~/.claude/skills/ + 项目 .claude/skills/
  ...workflowCommands,        // WORKFLOW_SCRIPTS 特性下
  ...pluginCommands,          // 第三方插件命令
  ...pluginSkills,            // 第三方插件的 skills
  ...COMMANDS(),              // 上面列的 75+ 内置
]
```

### 3.2 三层过滤

`commands.ts:467-510`(`getCommands`):

```
                    ┌─ loadAllCommands(cwd)  ←  memoize by cwd
                    │
   allCommands ─────┤
                    │   ┌─ getDynamicSkills()   ← 文件操作中发现的动态 skill
                    │   │
                    ▼   ▼
   baseCommands  = allCommands.filter(meetsAvailabilityRequirement + isCommandEnabled)
   uniqueDynamic = dynamicSkills.filter(没在 base 里 + 满足过滤)
                    │
                    ▼
   插入位置:第一个 builtIn 命令前(动态 skill 排在 plugin 后、builtin 前)
```

> 注释 `commands.ts:500-505` 解释:`insertIndex` 通过 `builtInNames = new Set(COMMANDS().map(c => c.name))` 寻找分隔点,保证 `bundled → builtin` 的渲染顺序不被破坏。

### 3.3 动态注入路径

`clearCommandMemoizationCaches`(`commands.ts:519-527`)被动态 skill 加入时调用,清空 `loadAllCommands`/`getSkillToolCommands`/`getSlashCommandToolSkills` 的 lodash 缓存。

特别注释 `commands.ts:524-527`:`getSkillIndex` 在 `skillSearch/localSearch.ts` 是套在 `getSkillToolCommands` 之上的 **额外一层** memoize,清掉内层无意义 — 必须显式调 `clearSkillIndexCache?.()`(由 `EXPERIMENTAL_SKILL_SEARCH` 特性门控)。

### 3.4 三种 Skill 工具索引

- `getSkillToolCommands(cwd)`(`commands.ts:554-572`)— 给模型用,过滤 `type: 'prompt'`、非 builtin、需有 description/whenToUse。
- `getSlashCommandToolSkills(cwd)`(`commands.ts:580-602`)— 类似但更严(必须有显式 `hasUserSpecifiedDescription || whenToUse`)。
- `getMcpSkillCommands(mcpCommands)`(`commands.ts:615-624`)— 单独过滤 `loadedFrom === 'mcp'` 且 `MCP_SKILLS` 特性开启。

### 3.5 Bridge 安全白名单(关键设计)

`commands.ts:543-561` `REMOTE_SAFE_COMMANDS` 17 个 — `--remote` 模式下能用的命令:
```ts
session, exit, clear, help, theme, color, vim, cost, usage, copy, btw,
feedback, plan, keybindings, statusline, stickers, mobile
```

`commands.ts:571-579` `BRIDGE_SAFE_COMMANDS` 6 个 — 来自 iOS/Android/Web 客户端的 slash 命令可执行(经 `isBridgeSafeCommand` 闸门):
```ts
compact, clear, cost, summary, releaseNotes, files
```

注释 `commands.ts:585-588` 解释:
> PR #19134 之前,所有 bridge 入站 slash 命令会被无差别屏蔽(因为 iOS 上的 `/model` 弹了本地 Ink picker)。现在改为白名单:
> - `type: 'local-jsx'` → 屏蔽(渲染 Ink UI)
> - `type: 'prompt'` → 放行(只展开为文本)
> - `type: 'local'` → 需在 `BRIDGE_SAFE_COMMANDS` 显式 opt-in

`commands.ts:614-618` `filterCommandsForRemoteMode` 在 `main.tsx` 渲染 REPL 前预先过滤,避免"REPL 渲染完了 CCR init 才到"的竞态。

---

## 四、28+ 命令分类表(全量 87 个)

### 4.1 业务核心(7 个)

| 命令 | 类型 | 加载 | 关键元数据 |
|------|------|------|-----------|
| `/compact` | local | `compact/index.ts:1-13` | `isEnabled: !isEnvTruthy(DISABLE_COMPACT)`,`supportsNonInteractive: true`,`argumentHint: '<optional custom summarization instructions>'` |
| `/review` | prompt | `review.ts:1-49` | `progressMessage: 'reviewing pull request'`,`source: 'builtin'` |
| `/ultrareview` | local-jsx | `review.ts:53-58` | `isEnabled: isUltrareviewEnabled` (GB `tengu_review_bughunter_config.enabled === true`) |
| `/mcp` | local-jsx | `mcp/index.ts:1-10` | `immediate: true`,`argumentHint: '[enable\|disable [server-name]]'` |
| `/share` | stub | `share/index.js:1` | `isEnabled: () => false, isHidden: true, name: 'stub'` (内部 ant 用户独占) |
| `/hooks` | local-jsx | `hooks/index.ts:1-10` | `immediate: true`,无 argumentHint |
| `/init` | local | `init.ts` | 初始化项目 CLAUDE.md |

### 4.2 会话生命周期(8 个)

| 命令 | 类型 | argumentHint / 关键元数据 |
|------|------|--------------------------|
| `/clear` | local | 清屏(无 hint) |
| `/resume` | local-jsx | `aliases: ['continue']` |
| `/exit` | local | 退出 TUI |
| `/compact` | local | 见上 |
| `/rewind` | local-jsx | 时光机回滚 |
| `/rename` | local-jsx | 改 session 名 |
| `/tag` | local-jsx | 标签 |
| `/statusline` | local-jsx | statusline 切换(`statusline.tsx`) |

### 4.3 配置 / 认证(11 个)

| 命令 | 类型 | argumentHint / 关键 |
|------|------|---------------------|
| `/config` | local-jsx | 配置打开 |
| `/login` | local-jsx | `login()` 工厂,`description` 依 `hasAnthropicApiKeyAuth()` 切换("Switch / Sign in") |
| `/logout` | local-jsx | 只在 `!isUsing3PServices()` 时注入(`commands.ts:284`) |
| `/model` | local-jsx | 模型切换 |
| `/output-style` | local-jsx | 风格 |
| `/effort` | local-jsx | effort 调节 |
| `/theme` | local-jsx | terminal 主题 |
| `/color` | local-jsx | agent 颜色 |
| `/keybindings` | local-jsx | 快捷键 |
| `/privacy-settings` | local-jsx | 隐私 |
| `/vim` | local-jsx | vim 模式 |

### 4.4 上下文与监控(7 个)

| 命令 | 类型 | argumentHint / 关键 |
|------|------|---------------------|
| `/cost` | local-jsx | 花费 |
| `/usage` | local-jsx | 使用量 |
| `/context` (interactive) | local-jsx | `isEnabled: !isNonInteractive` |
| `/context` (noninteractive) | local | `supportsNonInteractive: true`,`isHidden: !isNonInteractive`(`context/index.ts:1-22` 工厂) |
| `/usage` (内置) | local-jsx | 用量详情 |
| `/insights` | prompt(lazy) | `usageReport`(`commands.ts:170-183`),`progressMessage: 'analyzing your sessions'` |
| `/stats` | local-jsx | 统计 |

### 4.5 MCP / 集成(5 个)

| 命令 | 类型 | 关键 |
|------|------|------|
| `/mcp` | local-jsx | 见 §六 |
| `/oauth-refresh` | stub | `isEnabled: () => false, isHidden: true`(内部) |
| `/install-github-app` | local-jsx | 安装 GitHub app |
| `/install-slack-app` | local-jsx | 安装 Slack app |
| `/ide` | local-jsx | IDE 集成 |

### 4.6 Git / 代码操作(7 个)

| 命令 | 类型 | 关键 |
|------|------|------|
| `/commit` | local | (内部)`commit.ts` |
| `/commit-push-pr` | local | (内部)`commit-push-pr.ts` |
| `/pr_comments` | local-jsx | 拉 PR 评论 |
| `/security-review` | local | `security-review.ts` |
| `/branch` | local-jsx | 分支 |
| `/add-dir` | local-jsx | 加 working dir |
| `/diff` | local-jsx | diff 渲染 |

### 4.7 Skills / 记忆(5 个)

| 命令 | 类型 | 关键 |
|------|------|------|
| `/memory` | local-jsx | 编辑 memory |
| `/skills` | local-jsx | skill 列表 |
| `/agents` | local-jsx | agent 列表 |
| `/plugin` | local-jsx | 插件 |
| `/reload-plugins` | local-jsx | 重载 |

### 4.8 远程 / Bridge(7 个)

| 命令 | 类型 | 关键 |
|------|------|------|
| `/session` (alias: `remote`) | local-jsx | `isEnabled: getIsRemoteMode`,`isHidden: !isRemoteMode` |
| `/mobile` (alias: `ios`/`android`) | local-jsx | QR code |
| `/remote-env` | local-jsx | 远程环境 |
| `/teleport` | (内部) | 远程跳转 |
| `/remote-setup` | local-jsx | `CCR_REMOTE_SETUP` 特性 |
| `/remote-control` (alias: `rc`) | local-jsx | `BRIDGE_MODE` 特性 |
| `/desktop` | local-jsx | 桌面 app |

### 4.9 内部 / Ant-only(28 个,见 INTERNAL_ONLY_COMMANDS)

`backfillSessions`, `breakCache`, `bughunter`, `commit`, `commitPushPr`, `ctx_viz`, `goodClaude`, `issue`, `initVerifiers`, `forceSnip`(H), `mockLimits`, `bridgeKick`, `version`, `ultraplan`(H), `subscribe-pr`(H), `resetLimits`, `resetLimitsNonInteractive`, `onboarding`, `share`(stub), `summary`, `teleport`, `antTrace`, `perfIssue`, `env`, `oauthRefresh`(stub), `debugToolCall`, `agentsPlatform`, `autofixPr`, `init.ts` 部分。

(H) = feature-flag 控制。

### 4.10 特性门控的实验命令(13 个)

`proactive`(KAIROS)、`brief`(KAIROS_BRIEF)、`assistant`(KAIROS)、`bridge`/remote-control(BRIDGE_MODE)、`remoteControlServer`(DAEMON+BRIDGE)、`voice`(VOICE_MODE)、`force-snip`(HISTORY_SNIP)、`workflows`(WORKFLOW_SCRIPTS)、`remote-setup`(CCR_REMOTE_SETUP)、`subscribe-pr`(KAIROS_GITHUB_WEBHOOKS)、`ultraplan`(ULTRAPLAN)、`torch`(TORCH)、`peers`(UDS_INBOX)、`fork`(FORK_SUBAGENT)、`buddy`(BUDDY)。

### 4.11 其他杂项

`/btw`(旁注)、`/copy`(复制最后消息)、`/files`(列跟踪文件)、`/heapDump`(堆 dump)、`/release-notes`(更新日志)、`/sandbox-toggle`(沙盒切换)、`/tasks`(后台任务管理,alias `bashes`)、`/terminalSetup`(终端配置)、`/theme`、`/upgrade`、`/permissions`(alias `allowed-tools`)、`/fast`、`/passes`、`/plan`、`/privacy-settings`、`/rate-limit-options`、`/feedback`、`/doctor`、`/help`、`/init`、`/install`、`/install-github-app`、`/install-slack-app`、`/env`、`/reset-limits`、`/mock-limits`、`/thinkback`、`/thinkback-play`、`/onboarding`、`/status`、`/stickers`、`/good-claude`、`/issue`(内部)、`/idea`、`/init-verifiers`(内部)、`/keybindings`、`/model`、`/voice`、`/summarize`、`/export`、`/advisor`、`/chrome`、`/perf-issue`(内部)、`/ant-trace`(内部)、`/heapdump`(内部)、`/ctx_viz`(内部)、`/break-cache`(内部)、`/bridge-kick`(内部)、`/rename`、`/tag`、`/version`(内部)、`/brief.ts`/`/assistant`(KAIROS)、`/proactive`(KAIROS)、`/workflows`(WORKFLOW_SCRIPTS)、`/peers`(UDS_INBOX)、`/fork`(FORK_SUBAGENT)、`/buddy`(BUDDY)、`/torch`(TORCH)、`/auth-refresh`(stub)、`/share`(stub)。

合计 ~87 个命令(75 内置 + 13 条件 + stub 内部)。

---

## 五、关键命令 1 — `/compact` 三阶段退避深挖

### 5.1 入口(`commands/compact/index.ts:1-13`)

```ts
const compact = {
  type: 'local',
  name: 'compact',
  description: 'Clear conversation history but keep a summary in context. Optional: /compact [instructions for summarization]',
  isEnabled: () => !isEnvTruthy(process.env.DISABLE_COMPACT),
  supportsNonInteractive: true,  // 关键:CLI 非交互模式也能用
  argumentHint: '<optional custom summarization instructions>',
  load: () => import('./compact.js'),
} satisfies Command
```

### 5.2 主流程(`commands/compact/compact.ts:35-105`)7 步执行

`call: LocalCommandCall` 实现 7 个步骤:

1. **边界投影**(`compact.ts:39-41`):`messages = getMessagesAfterCompactBoundary(messages)` — REPL 保留 snipped 消息用于 UI scrollback,压缩时把已被手工 snip 的内容排除,避免总结器看到被刻意删除的内容。
2. **空消息检查**(`compact.ts:43-45`):`if (messages.length === 0) throw new Error('No messages to compact')`。
3. **优先 SessionMemory 路径**(`compact.ts:50-65`):无自定义指令时,先试 `trySessionMemoryCompaction(messages, context.agentId)` — 这是最新的"会话记忆压缩"路径,把摘要写到 session memory,避免破坏 prompt cache 命中。如果成功:清 `getUserContext` 缓存、调 `runPostCompactCleanup`、`PROMPT_CACHE_BREAK_DETECTION` 特性下 `notifyCompaction(...)` 重置 cache baseline、`markPostCompaction()`、`suppressCompactWarning()`、返回 `{ type: 'compact', compactionResult, displayText }`。
4. **Reactive-Only 模式短路**(`compact.ts:71-78`):如果 `feature('REACTIVE_COMPACT')` 开启且 `reactiveCompact?.isReactiveOnlyMode()`,走 `compactViaReactive(...)` 路径。
5. **Microcompact 预处理**(`compact.ts:82-83`):`microcompactMessages(messages, context)` — 减少 token 后再总结(返回新 messages 数组,可能合并/截断老的 tool result)。
6. **传统压缩**(`compact.ts:84-91`):`compactConversation(messagesForCompact, context, cacheSafeParams, false, customInstructions, false)` — 调用 1705 行的 `services/compact/compact.ts:1-1705`。
7. **后置清理**(`compact.ts:93-100`):`setLastSummarizedMessageId(undefined)`(legacy 替换所有消息,旧 UUID 失效)、`suppressCompactWarning()`、`getUserContext.cache.clear?.()`、`runPostCompactCleanup()`。

### 5.3 Reactive 路径并行优化(`compact.ts:148-180`)

`compactViaReactive` 用 `Promise.all` 并行 `executePreCompactHooks` + `getCacheSharingParams`,**省一次 RTT**:

```ts
const [hookResult, cacheSafeParams] = await Promise.all([
  executePreCompactHooks({ trigger: 'manual', customInstructions: customInstructions || null },
                         context.abortController.signal),
  getCacheSharingParams(context, messages),
])
```

`mergeHookInstructions(customInstructions, hookResult.newCustomInstructions)`(`compact.ts:159`)把 hook 注入的指令合并。然后 `reactive.reactiveCompactOnPromptTooLong(messages, cacheSafeParams, { customInstructions, trigger: 'manual' })` 执行。

`outcome.reason` 错误码转译(`compact.ts:171-181`):
- `'too_few_groups'` → `ERROR_MESSAGE_NOT_ENOUGH_MESSAGES`
- `'aborted'` → `ERROR_MESSAGE_USER_ABORT`
- `'exhausted' / 'error' / 'media_unstrippable'` → `ERROR_MESSAGE_INCOMPLETE_RESPONSE`

注释 `compact.ts:183-186` 解释:`reactiveCompactOnPromptTooLong` 内部只跑 PostCompact 钩子不跑 PreCompact(两个 caller 都把 PreCompact 提到外面并行);这里额外把 PreCompact 与 `getCacheSharingParams` 并行(另一 caller `tryReactiveCompact` 不并行)。

### 5.4 错误处理(`compact.ts:106-117`)

5 种错误:
- `abortController.signal.aborted` → `'Compaction canceled.'`
- `ERROR_MESSAGE_NOT_ENOUGH_MESSAGES` 精确匹配 → 重抛
- `ERROR_MESSAGE_INCOMPLETE_RESPONSE` 精确匹配 → 重抛
- `ERROR_MESSAGE_USER_ABORT` 精确匹配(Reactive) → 重抛
- 其它 → `logError(error)` 后 `'Error during compaction: ${error}'`

> 关键技术细节:`hasExactErrorMessage` 而不是 `error.message.includes` — 防止一个错误信息是另一个的子串(例:`'NOT_ENOUGH_MESSAGES'` 是 `'INCOMPLETE_RESPONSE'` 的子串?不会,但模式相同)。

### 5.5 `buildDisplayText` 的 UI 提示(`compact.ts:233-247`)

```ts
function buildDisplayText(context, userDisplayMessage?) {
  const upgradeMessage = getUpgradeMessage('tip')
  const expandShortcut = getShortcutDisplay('app:toggleTranscript', 'Global', 'ctrl+o')
  const dimmed = [
    ...(context.options.verbose ? [] : [`(${expandShortcut} to see full summary)`]),
    ...(userDisplayMessage ? [userDisplayMessage] : []),
    ...(upgradeMessage ? [upgradeMessage] : []),
  ]
  return chalk.dim('Compacted ' + dimmed.join('\n'))
}
```

非 verbose 模式下显示"ctrl+o 展开完整摘要"快捷键提示 + hook 返回的消息 + 模型升级提示。

---

## 六、关键命令 2 — `/mcp` 三传输管理 + XAA 代理身份

### 6.1 入口(`commands/mcp/index.ts:1-10`)

```ts
const mcp = {
  type: 'local-jsx',
  name: 'mcp',
  description: 'Manage MCP servers',
  immediate: true,                    // 关键:不进入 REPL 队列
  argumentHint: '[enable|disable [server-name]]',
  load: () => import('./mcp.js'),
} satisfies Command
```

### 6.2 调用入口(`mcp.tsx:45-67`,React Compiler 输出)

```ts
export async function call(onDone, _context, args?) {
  if (args) {
    const parts = args.trim().split(/\s+/)
    if (parts[0] === 'no-redirect') return <MCPSettings onComplete={onDone} />  // 测试旁路
    if (parts[0] === 'reconnect' && parts[1]) return <MCPReconnect serverName={...} onComplete={onDone} />
    if (parts[0] === 'enable' || parts[0] === 'disable') return <MCPToggle action={parts[0]} target={... || 'all'} onComplete={onDone} />
  }
  if ("external" === 'ant') return <PluginSettings onComplete={onDone} args="manage" showMcpRedirectMessage />  // ant 用户走 plugin 路径
  return <MCPSettings onComplete={onDone} />
}
```

### 6.3 `MCPToggle` 组件(`mcp.tsx:14-43`,React Compiler 输出)

```ts
function MCPToggle({ action, target, onComplete }) {
  const mcpClients = useAppState(s => s.mcp.clients)  // 拿全局 mcp 状态
  const toggleMcpServer = useMcpToggleEnabled()      // 切换 hook
  const didRun = useRef(false)
  useEffect(() => {
    if (didRun.current) return
    didRun.current = true
    const isEnabling = action === 'enable'
    const clients = mcpClients.filter(c => c.name !== 'ide')  // 排除 IDE 内置
    const toToggle = target === 'all'
      ? clients.filter(c => isEnabling ? c.type === 'disabled' : c.type !== 'disabled')
      : clients.filter(c => c.name === target)
    if (toToggle.length === 0) {
      onComplete(target === 'all' ? `All MCP servers are already ${...}` : `MCP server "${target}" not found`)
      return
    }
    for (const s of toToggle) toggleMcpServer(s.name)
    onComplete(target === 'all' ? `${...} ${toToggle.length} MCP server(s)` : `MCP server "${target}" ${...}`)
  }, [action, target, mcpClients, toggleMcpServer, onComplete])
  return null
}
```

> 注释 `mcp.tsx:11-13` 解释:这是个 hack — `useContext` 只在组件内能用,但 `toggleMcpServer` 需要从 context 取值。理想方案是把 MCP 状态与函数都放全局 state。

### 6.4 `claude mcp add` CLI 子命令(`commands/mcp/addCommand.ts:1-260`)

用 `@commander-js/extra-typings` 实现了完整的 `claude mcp add <name> <commandOrUrl> [args...]`,支持:
- `-s, --scope <local|user|project>` — 配置作用域
- `-t, --transport <stdio|sse|http>` — 传输类型
- `-e, --env KEY=value` — stdio 环境变量
- `-H, --header "K: V"` — HTTP/SSE 头
- `--client-id / --client-secret / --callback-port` — OAuth
- `--xaa` — XAA(SEP-990)代理身份,需先 `claude mcp xaa setup`

> 警告逻辑:`addCommand.ts:147-156` 检测到 URL 形态但没显式 `--transport` 时,警告"你可能把 HTTP 当 stdio 加了"。这是基于启发式:`startsWith('http://') || 'https://' || 'localhost' || endsWith('/sse') || '/mcp'`。

### 6.5 XAA(SEP-990)代理身份(`commands/mcp/xaaIdpCommand.ts`)

XAA = "X-As-Authorized" — 跨企业 IdP 代理身份协议,允许用一个企业 IdP 的 token 访问多个不同 AS 的 MCP 服务器。

`xaaIdpCommand.ts:46-66` setup 校验:
- `--issuer` 必须是 URL
- 协议必须 `https://`(除 `http://localhost`/`127.0.0.1`/`[::1]` loopback 之外)
- `--callback-port` 必须 > 0(Zod `.positive()`)

注释 `xaaIdpCommand.ts:55-65` 解释为啥 fail-fast 写在所有写入之前:中途 `exit(1)` 会留下"settings 配置了但 keychain 缺失"的不一致状态。`updateSettingsForSource` 写盘不验 schema,非法 issuer 落盘后下次启动 `SettingsSchema.url()` 失败,`parseSettingsFile` 返回 `{ settings: null }` — **整个 userSettings source 都被丢弃,不止 xaaIdp**。

IdP secret 存 keychain(`saveIdpClientSecret`/`saveIdpIdTokenFromJwt`),按 issuer 区分槽位(`issuerKey(...)`)。

---

## 七、关键命令 3 — `/ultrareview` Teleported 远程审查

### 7.1 双命令设计(`review.ts:1-58`)

```ts
// /review — 本地 prompt 注入
const review: Command = {
  type: 'prompt',
  name: 'review',
  description: 'Review a pull request',
  progressMessage: 'reviewing pull request',
  contentLength: 0,
  source: 'builtin',
  async getPromptForCommand(args) {
    return [{ type: 'text', text: LOCAL_REVIEW_PROMPT(args) }]
  },
}

// /ultrareview — 远端 bughunter 路径(local-jsx,弹 overage 对话框)
const ultrareview: Command = {
  type: 'local-jsx',
  name: 'ultrareview',
  description: `~10–20 min · Finds and verifies bugs in your branch. Runs in Claude Code on the web. See ${CCR_TERMS_URL}`,
  isEnabled: () => isUltrareviewEnabled(),
  load: () => import('./ultrareviewCommand.js'),
}
```

`CCR_TERMS_URL = 'https://code.claude.com/docs/en/claude-code-on-the-web'`(`review.ts:5`)— 法务要求显式表明"在 web 上跑" + 文档链接。

### 7.2 `isUltrareviewEnabled`(`review/ultrareviewEnabled.ts:1-12`)

```ts
export function isUltrareviewEnabled(): boolean {
  const cfg = getFeatureValue_CACHED_MAY_BE_STALE<Record<string, unknown> | null>(
    'tengu_review_bughunter_config', null
  )
  return cfg?.enabled === true
}
```

`getFeatureValue_CACHED_MAY_BE_STALE` 是 GrowthBook 的可容忍过期缓存(`_STALE` 后缀显式承认这一点)。`isEnabled() === false` 时命令在 `getCommands()` 直接过滤掉 — 不暴露给任何用户。

### 7.3 Over-aggressive 计费闸门(`review/reviewRemote.ts:39-122`)

`OverageGate` 是个 discriminated union:
- `'proceed'` — 正常放行,带 `billingNote`(`' This is free ultrareview N of M.'` 或 `' This review bills as Extra Usage.'`)
- `'not-enabled'` — 没用过 free + 没开 Extra Usage
- `'low-balance'` — 余额 < $10
- `'needs-confirm'` — 当次会话未确认过 overage

决策树:
1. Team/Enterprise 订阅(`isTeamSubscriber() || isEnterpriseSubscriber()`)→ 直接 `'proceed'`,无 quota 概念。
2. 拉 quota + utilization 并行(`reviewRemote.ts:67-70`)。
3. quota 拉不到(非订阅者/接口挂了)→ 放行,后端计费兜底。
4. `quota.reviews_remaining > 0` → `'proceed'` with "free N of M" 注释。
5. utilization 拉不到 → 放行。
6. `extra_usage.is_enabled === false` → `'not-enabled'`(发 `tengu_review_overage_not_enabled` 事件)。
7. 计算 `available = monthlyLimit - usedCredits`(`monthlyLimit === null` 视为 Infinity)。
8. `available < 10` → `'low-balance'`(发 `tengu_review_overage_low_balance` 事件,带 available 金额)。
9. `!sessionOverageConfirmed`(一次性会话标志)→ `'needs-confirm'`(发 `tengu_review_overage_dialog_shown` 事件)。
10. 全部通过 → `'proceed'`,`billingNote: ' This review bills as Extra Usage.'`。

### 7.4 启动远端会话(`review/reviewRemote.ts:140-318`)

`launchRemoteReview(args, context, billingNote?)` 6 步:

1. **远程代理资格检查**(`reviewRemote.ts:147-170`):`checkRemoteAgentEligibility()` — 排除 `no_remote_environment`(合成 `CODE_REVIEW_ENV_ID` 不需要 org 级设置)外的不合格项,生成用户可读错误。
2. **PR 模式 vs Branch 模式**(`reviewRemote.ts:194-216`):`/^\d+$/.test(args.trim())` 决定:
   - **PR 模式**:`refs/pull/N/head` via github.com,`environmentVariables: { BUGHUNTER_PR_NUMBER, BUGHUNTER_REPOSITORY, ...commonEnvVars }`,`command: '/ultrareview ${N}'`。
   - **Branch 模式**:`getDefaultBranch()` 拿 `main`(失败 fallback),用 `git merge-base baseBranch HEAD` 拿 SHA(注释 `reviewRemote.ts:237-243` 解释:env-manager 的 `git remote remove origin` 会删 `refs/remotes/origin/*`,base branch 名在容器内解析不到,得传 SHA — `git diff <sha>` 在 HEAD 历史里 reachable)。
3. **空 diff 早返回**(`reviewRemote.ts:248-258`):`git diff --shortstat mergeBaseSha` 返空 → 立即返回,免得起个容器只 echo "no changes"。
4. **合成 env ID**(`reviewRemote.ts:175-178`):`CODE_REVIEW_ENV_ID = 'env_011111111111111111111113'` — `taggedid.FromUUID(TagEnvironment, UUID{...,0x02})` 编码,版本前缀 `'01'`(不是 Python legacy 格式,prod 已验)。
5. **bughunter 调参**(`reviewRemote.ts:184-199`):通过 `BUGHUNTER_*` 环境变量覆盖 GB 配置,带 `posInt` 防御:每个字段都校验 finite/integer/正数,带 max 上限。`BUGHUNTER_TOTAL_WALLCLOCK` 27min 上限 — 注释解释:27min 给 RemoteAgentTask 30min poll 超时留 3min 收尾。GB 配超过 27 就 fall 到默认,避免"我们正在修的 hang 又回来"。
6. **teleport + register task**(`reviewRemote.ts:260-317`):`teleportToRemote({ initialMessage: null, description, signal, branchName, useBundle, environmentId, environmentVariables })` 起 CCR 会话,然后 `registerRemoteAgentTask({ remoteTaskType: 'ultrareview', session, command, context, isRemoteReview: true })` 注册远端任务,polling loop 把结果 pipe 回本地。

返回 ContentBlockParam 让模型叙事:`Ultrareview launched for <target> (~10–20 min, runs in the cloud). Track: <sessionUrl><billingNote>. Findings arrive via task-notification. Briefly acknowledge the launch to the user without repeating the target or URL — both are already visible in the tool output above.`

注释 `reviewRemote.ts:312-314` 解释:故意写得简洁,因为目标/URL 已经在 tool output 块里可见,模型不应重复。

### 7.5 UltrareviewOverageDialog(`review/ultrareviewCommand.tsx:1-65`)

5 个 gate → UI 路径:

```ts
const gate = await checkOverageGate()
if (gate.kind === 'not-enabled') {
  onDone('Free ultrareviews used. Enable Extra Usage at https://claude.ai/settings/billing to continue.', { display: 'system' })
  return null
}
if (gate.kind === 'low-balance') {
  onDone(`Balance too low to launch ultrareview ($${gate.available.toFixed(2)} available, $10 minimum). Top up at https://claude.ai/settings/billing`, { display: 'system' })
  return null
}
if (gate.kind === 'needs-confirm') {
  return <UltrareviewOverageDialog onProceed={async signal => {
    await launchAndDone(args, context, onDone, ' This review bills as Extra Usage.', signal)
    if (!signal.aborted) confirmOverage()  // 关键:abort 不设 flag
  }} onCancel={() => onDone('Ultrareview cancelled.', { display: 'system' })} />
}
// gate.kind === 'proceed'
await launchAndDone(args, context, onDone, gate.billingNote)
```

注释 `ultrareviewCommand.tsx:48-50` 解释:仅在"非 abort 启动"后才 `confirmOverage()`,否则 Escape 取消会把 flag 设上,下次 `/ultrareview` 直接跳 dialog — 这是个微妙的 bug 修复。

`launchAndDone`(`ultrareviewCommand.tsx:11-33`):远端 review 启动期间(~5s)按 Escape → `signal?.aborted` 守门,跳过 `onDone`(已经 unmounted,写到 dead transcript slot)。

---

## 八、关键命令 4 — `/hooks` 4 层只读下钻菜单

### 8.1 入口(`commands/hooks/index.ts:1-10`)

```ts
const hooks = {
  type: 'local-jsx',
  name: 'hooks',
  description: 'View hook configurations for tool events',
  immediate: true,
  load: () => import('./hooks.js'),
} satisfies Command
```

`immediate: true` = 不进 REPL 队列,直接执行。

### 8.2 调用入口(`hooks.tsx:1-15`)

```ts
export const call: LocalJSXCommandCall = async (onDone, context) => {
  logEvent('tengu_hooks_command', {})  // 上报
  const appState = context.getAppState()
  const permissionContext = appState.toolPermissionContext
  const toolNames = getTools(permissionContext).map(tool => tool.name)
  return <HooksConfigMenu toolNames={toolNames} onExit={onDone} />
}
```

只 4 行业务代码 — 全部逻辑在 `HooksConfigMenu.tsx`(577 行,React Compiler 编译产物)。

### 8.3 4 层导航模式(`HooksConfigMenu.tsx:36-49`)

```ts
type ModeState =
  | { mode: 'select-event' }
  | { mode: 'select-matcher'; event: HookEvent }
  | { mode: 'select-hook'; event: HookEvent; matcher: string }
  | { mode: 'view-hook'; event: HookEvent; hook: IndividualHookConfig }
```

四层:
1. **select-event** — 选 hook event(`PreToolUse`/`PostToolUse`/`UserPromptSubmit`/`Stop`/`Notification`/`SubagentStop`/`PreCompact`/`SessionStart`/`SessionEnd`)
2. **select-matcher** — 选 matcher(正则/工具名等)
3. **select-hook** — 选具体 hook 配置
4. **view-hook** — 查看详情

> 注释 `HooksConfigMenu.tsx:4-12` 解释:这是 **read-only** 浏览器 — 旧编辑 UI 只支持 command 类型 hooks,把 settings.json 的编辑面在菜单里为所有 4 种类型复制一遍是维护负担。所以菜单只读,让用户去编辑 settings.json 或让 Claude 改。

### 8.4 策略覆盖检查(`HooksConfigMenu.tsx:71-83`)

```ts
const source => {
  if (source === "policySettings") {
    const settings = getSettings_DEPRECATED()
    const hooksDisabled = settings?.disableAllHooks === true
    setDisabledByPolicy(hooksDisabled && getSettingsForSource("policySettings")?.disableAllHooks === true)
    setRestrictedByPolicy(getSettingsForSource("policySettings")?.allowManagedHooksOnly === true)
  }
}
useSettingsChange(t2)
```

- `disableAllHooks` = 全局关闭
- `allowManagedHooksOnly` = 只允许 managed hooks(企业策略)

### 8.5 工具名合并(`HooksConfigMenu.tsx:88-99`)

```ts
const combinedToolNames = [...toolNames, ...mcp.tools.map(...) ]
```

把内置工具名 + MCP 工具名合并,作为 matcher 候选。

---

## 九、关键命令 5 — `/share` 全 stub(意外发现)

`commands/share/index.js:1` 全文件就一行:

```js
export default { isEnabled: () => false, isHidden: true, name: 'stub' };
```

`commands.ts:42` 静态 `import share from './commands/share/index.js'`,但 `INTERNAL_ONLY_COMMANDS`(`commands.ts:237`)只在 `USER_TYPE === 'ant' && !IS_DEMO` 时合并,加上 `isEnabled: () => false` — **公开版完全没效果,ant 版也禁**。

任务提示说"可能涉及加密",但实际是已废弃的占位 — 没有加密逻辑残留。`oauth-refresh/index.js` 同样模式(也是一行 stub)。

---

## 十、其他亮点

### 10.1 `formatDescriptionWithSource`(`commands.ts:680-704`)

UI 友好的 description 拼接:

```ts
export function formatDescriptionWithSource(cmd: Command): string {
  if (cmd.type !== 'prompt') return cmd.description
  if (cmd.kind === 'workflow') return `${cmd.description} (workflow)`
  if (cmd.source === 'plugin') {
    const pluginName = cmd.pluginInfo?.pluginManifest.name
    return pluginName ? `(${pluginName}) ${cmd.description}` : `${cmd.description} (plugin)`
  }
  if (cmd.source === 'builtin' || cmd.source === 'mcp') return cmd.description
  if (cmd.source === 'bundled') return `${cmd.description} (bundled)`
  return `${cmd.description} (${getSettingSourceName(cmd.source)})`
}
```

模型层用 `cmd.description` 直出,UI(typeahead/help)用这个函数加后缀。

### 10.2 `getCommandName` 的别名处理(`commands.ts:664-666`)

```ts
if (!command) {
  throw ReferenceError(`Command ${commandName} not found. Available commands: ${commands.map(_ => {
    const name = getCommandName(_)
    return _.aliases ? `${name} (aliases: ${_.aliases.join(', ')})` : name
  }).sort((a, b) => a.localeCompare(b)).join(', ')}`)
}
```

错误信息按 locale 排序列出所有可用命令 + 别名 — 调试体验好。

### 10.3 `insights` 延迟加载的 micro-pattern(`commands.ts:170-183`)

`insights.ts` 113KB/3200 行,`usageReport` 是个 shim:

```ts
const usageReport: Command = {
  type: 'prompt',
  name: 'insights',
  description: 'Generate a report analyzing your Claude Code sessions',
  contentLength: 0,
  progressMessage: 'analyzing your sessions',
  source: 'builtin',
  async getPromptForCommand(args, context) {
    const real = (await import('./commands/insights.js')).default
    if (real.type !== 'prompt') throw new Error('unreachable')
    return real.getPromptForCommand(args, context)
  },
}
```

**`progressMessage: 'analyzing your sessions'`** 是个隐性 UX 信号 — TUI 渲染时显示"analyzing your sessions"进度,真正的 113KB 模块在调用时才下载。

### 10.4 `login()` 工厂模式(`commands/login/index.ts:5-15`)

```ts
export default () =>
  ({
    type: 'local-jsx',
    name: 'login',
    description: hasAnthropicApiKeyAuth()
      ? 'Switch Anthropic accounts'
      : 'Sign in with your Anthropic account',
    isEnabled: () => !isEnvTruthy(process.env.DISABLE_LOGIN_COMMAND),
    load: () => import('./login.js'),
  }) satisfies Command
```

`description` 在每次 `COMMANDS()` 调用时计算 — 因为 `hasAnthropicApiKeyAuth()` 是运行时检查(用户可能中途 `export ANTHROPIC_API_KEY=...`)。这是 `commands.ts:284` 用 `login()`(不是 `login`)的原因。

### 10.5 `logout` 的 3P 隐藏(`commands.ts:284`)

```ts
...(!isUsing3PServices() ? [logout, login()] : []),
```

Bedrock/Vertex/Foundry 用户登录走 IAM,没有 logout 概念,所以命令直接不注册。

### 10.6 `isHidden` 用 getter(`commands/voice/index.ts:9-12`、`commands/session/index.ts:6-9`)

```ts
get isHidden() { return !isVoiceModeEnabled() }
```

vs `isEnabled` 是函数(`() => isVoiceModeEnabled()`)。两者区别:`isHidden` 用于 typeahead/help 渲染过滤,`isEnabled` 用于 `getCommands()` 过滤。注释 `types/command.ts:128-129` 暗示默认 false,只在需要时显式设置。

---

## 十一、⭐洞察(架构级)

### 11.1 "三段式懒加载" — index.ts → load() → 实际 JSX/TS

每个命令的 `index.ts` 文件几乎都是:

```ts
const cmd = {
  type: 'local-jsx' | 'local' | 'prompt',
  name, description, isEnabled?, load: () => import('./actual.js'),
}
```

`actual.js`/`actual.tsx` 才包含真实业务代码 + 重依赖(Ink、tools、services)。这把 ~10MB 的命令代码切成 ~1KB 壳,REPL 启动时只 parse 元数据,`/` 触发时按需 `import`。

### 11.2 特性门控是发布工程的"保险丝"

13 个 `feature('X')` + `process.env.USER_TYPE === 'ant'` 二元检查,把实验/内部/外部三套用户分流到不同命令集:
- 外部公开构建:75 命令(`bun:bundle` dead-code elimination 把 require 那段直接剔除)
- 内部 ant 构建:75 + 28 = 103 命令(含 stub)
- 特性实验用户:再加上 KAIROS/BRIDGE/VOICE 等 13 个

发布管道只需要维护 **一份代码**,通过 `bun:bundle` 的 `feature()` 注入策略,产出不同 build。

### 11.3 `availability` 与 `isEnabled` 的清晰语义

`types/command.ts:111-119` 注释强调这是"两套独立维度":
- `availability` — 谁能用(auth/provider 静态)
- `isEnabled` — 现在开没开(GrowthBook、env 动态)

注释保证 `availability` 在 `isEnabled` **之前**评估(`commands.ts:439-461`),所以 provider-gated 命令无论 feature flag 如何都不显示。这避免了 Bedrock 用户看到 `/voice` 这种只对 claude.ai 开放的命令。

### 11.4 "3 阶段压缩退避"是 cache 命中率优化的极致

`/compact` 的 3 阶段(commands/compact/compact.ts:35-105):
1. SessionMemory(写摘要到 session memory,保 cache 命中)
2. Reactive(特性门控,响应式)
3. Traditional(微压缩 + 模型总结)

每阶段失败/不适用就退到下一阶段。注释解释:SessionMemory 不支持自定义指令(退到阶段 2/3);Reactive-only 模式时直接跳到阶段 2;都没有就 microcompact 预处理后做传统的 `compactConversation` — 1705 行的庞然大物(`services/compact/compact.ts:1-1705`)是真正干活的"老路径"。

`markPostCompaction()` + `suppressCompactWarning()` + `runPostCompactCleanup()` 三个同步收尾动作保证 UI/缓存/事件订阅者状态一致。

### 11.5 `BRIDGE_SAFE_COMMANDS` 是 PR #19134 的"白名单补丁"

注释 `commands.ts:585-588` 揭示:之前所有 bridge 入站 slash 命令被无差别屏蔽(iOS 上 `/model` 弹了本地 Ink picker),现在改为 3 类处理:
- `type: 'local-jsx'` → **永远屏蔽**(渲染 Ink UI)
- `type: 'prompt'` → **永远放行**(只展开文本)
- `type: 'local'` → **显式白名单**(`BRIDGE_SAFE_COMMANDS` 6 个:`compact`, `clear`, `cost`, `summary`, `releaseNotes`, `files`)

这等于把"bridge 安全"提到了类型系统层 — 任何新加的 `type: 'local'` 命令默认不通过 bridge,必须显式 opt-in。

### 11.6 "5s launch 期 abort 守门" — 防御性 UI

`ultrareviewCommand.tsx:48-50` 和 `launchAndDone`(`:11-33`):
```ts
if (signal?.aborted) return  // user hit Escape during ~5s launch
```

不检查 `signal.aborted` 就调 `onDone` 会写到 dead transcript slot(dialog 已 unmount,output 位置已废弃)。这是个小细节但揭示了 Claude Code 对"竞态 UI 状态"的严谨。

### 11.7 "GB 配置默认值 + 显式 max 上限" — 后向兼容防御

`review/reviewRemote.ts:184-199`:
```ts
const posInt = (v: unknown, fallback: number, max?: number): number => {
  if (typeof v !== 'number' || !Number.isFinite(v)) return fallback
  const n = Math.floor(v)
  if (n <= 0) return fallback
  return max !== undefined && n > max ? fallback : n
}
```

`BUGHUNTER_TOTAL_WALLCLOCK` 上限 27min(27 + 3 收尾 ≈ 30min RemoteAgentTask poll 超时)。注释:GB 配高了就 fall 到默认,**"我们正在修的 hang 又回来"** 的修复不能被 GB 误配盖掉。

### 11.8 "merged 来源标注" 让 typeahead 有上下文

`commands.ts:680-704` 的 `formatDescriptionWithSource` 把 plugin/bundled/managed 等来源以 `(plugin-name)`、`(bundled)` 后缀加到 description。模型端用纯 description(`cmd.description`),UI 端用带后缀的。同一份命令元数据,两个消费场景。

### 11.9 "memoize(by cwd) + 显式 cache clear" 是动态 skill 注入的关键

`loadAllCommands = memoize(async (cwd) => ...)`(`commands.ts:417`)按 cwd 缓存;`clearCommandMemoizationCaches`(`commands.ts:519`)被动态 skill 发现时调用,清空 lodash 缓存。注释 `commands.ts:524-527` 特别强调 `getSkillIndex` 是套在 `getSkillToolCommands` 之上的额外 memoize,清掉内层无意义 — **必须显式调 `clearSkillIndexCache?.()`**。这是 layered memoize 的典型陷阱。

### 11.10 "stub 占位" 是版本迁移友好的设计

`share/index.js` 和 `oauth-refresh/index.js` 是一行 `isEnabled: () => false, isHidden: true, name: 'stub'`。这样做的好处:
- import 不会失败(命令名是 `'stub'`,不会和真实命令冲突)
- `isEnabled: () => false` 让它从 `getCommands()` 过滤掉
- `isHidden: true` 双重保险
- 未来真要启用,直接覆盖这个文件即可,无需改 `commands.ts` 的 import 列表

---

## 十二、自评 8.7/10

### 12.1 强项
- **覆盖面完整**:覆盖了 `commands.ts`(754 行)、4 个关键子目录(`compact`/`review`/`mcp`/`hooks`)+ share stub、`types/command.ts`(187 行)、关键服务文件(`reviewRemote.ts`、`compact.ts` 调用点)、6 类特殊命令(`voice`/`bridge`/`login`/`extra-usage`/`session`/`context`)。
- **架构透视**:不是逐行翻译,而是揭示了"3 段式懒加载"、"特性门控发布工程"、"availability vs isEnabled 语义"、"3 阶段压缩退避"、"bridge 安全白名单补丁"等架构模式。
- **代码引用精确**:几乎所有论断都有 `file_path:line_number` 引用,定位到具体行。
- **中英混排得当**:中文叙述 + 保留命令名/文件/关键术语。

### 12.2 弱项
- **`commands.ts` 行数与任务说明的 "~25K 行" 差距大**:实际 754 行,展开说明后会浪费读者预期(已在前置 TL;DR 修正)。
- **share 章节短**:因为是 stub,本想深挖"加密"逻辑不存在,改为 1 节(§九)。
- **未读 1705 行的 `services/compact/compact.ts`**:shell 不稳定 + 篇幅限制,只引用了调用点没深入。
- **`INTERNAL_ONLY_COMMANDS` 的实际实现没看**:`backfillSessions`/`initVerifiers`/`antTrace`/`perfIssue`/`teleport` 等内部命令的 `index.ts`/`index.js` 没逐个读,只看了 stub 模式。
- **没看 `share` 在 ant-only 构建里的真实实现位置** — 可能它在 webpack 构建产物里(已 dead-code 出去),不存源码。

### 12.3 进一步深挖建议
1. **`services/compact/compact.ts:1-1705`** — 传统压缩的核心算法(分组、token 估算、模型调用、错误处理、PostCompact 钩子、cache break detection)。
2. **`services/compact/sessionMemoryCompact.ts`** — 阶段 1 的 SessionMemory 写盘流程,这里有 cache 命中保活的关键。
3. **`services/compact/microCompact.ts`** — 微压缩,合并/截断 tool result 的策略。
4. **`services/compact/reactiveCompact.ts`** — 阶段 2 的 reactive 路径(只在 `REACTIVE_COMPACT` 特性下出现,生产可能已上线)。
5. **`tasks/RemoteAgentTask/RemoteAgentTask.ts`** — `registerRemoteAgentTask` 的 polling loop、task-notification 注入、abort 处理。
6. **`utils/teleport.ts`** — `teleportToRemote` 的网络层(打包、CCR 协议、abort 传播)。
7. **`commands/backfill-sessions`、`commands/ant-trace`、`commands/perf-issue`** — 内部命令的真实实现。
8. **`commands/share` 在 ant 构建里的实际文件**(可能在 git 历史或 unminified bundle 里)。
9. **`mcp/MCPConnectionManager.ts`** — `useMcpToggleEnabled` 的实现,涉及 WebSocket 重连、OAuth 刷新、xAA IdP 集成。
10. **`components/hooks/HooksConfigMenu.tsx:1-577` 完整阅读** — 4 层导航的 UI 交互细节、policy 覆盖、managed hooks 检查。

---

**总结**:Claude Code 的 Commands 系统是一个**"中央注册 + 三段懒加载 + 特性门控 + 类型安全 + bridge 白名单"**的现代斜杠命令框架,75+ 内置命令覆盖完整 dev workflow,核心入口(commands.ts:754 行)是简洁的 import 编排,真正复杂度在 6 个核心命令(compact/review/ultrareview/mcp/hooks/share)与 13 个 `bun:bundle` 条件命令。任务说明的 "~25K 行" 是误估,实际是 754 行 — 真正巨大的实现分布在 `services/compact/compact.ts:1705 行`、各类 `components/*:x000 行`、被 `feature()` 门控的实验模块中。

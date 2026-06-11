# OpenCode 项目深度解构(修订版)

> 仓库:`https://github.com/anomalyco/opencode`(注意是 `anomalyco` 组织,不是 `sst`)
> 版本:`1.17.0`
> 当前状态:**172,250 ⭐ / 20,666 fork**(半年多从 0 干到 GitHub 顶流)
> 报告日期:2026-06-10
> 修订原因:第一版基于二手资料,这一版基于 `git clone` 后的真实源码(35 万+ 行代码,500+ TS 文件)

---

## 0. 七件最重要的事

1. **这不是一个"AI coding agent"项目,是一个完整的 AI 开发平台**。`packages/` 下面 27 个包,覆盖 CLI/TUI/Desktop/Web/SaaS Console/Stripe 订阅/企业版/Cloudflare Workers 同步服务/Slack 集成/Honeycomb 监控/CI 容器/SDK 自动生成。
2. **`opencode` 和 `core` 不是简单的依赖关系,而是两个并行的实现 —— v1 和 v2**:
   - `packages/opencode/src/`(349 TS 文件)= **v1** 实现,正在生产跑
   - `packages/core/src/`(独立模块)= **v2** 实现,完成度约 60-70%,作为"v1 schema 提纯 + 抽到 Effect Service"的产物并行存在
   - v2 引入了 v1 没有的 `Location` / `WorkspaceV2` / `SystemContext` / `Context Epoch` / `SessionRunner` 等新抽象
3. **Effect 架构不是"用了 Effect",而是"重构成 Effect 架构"**:OpenCode 自研了一套**类型化 DI 框架 `LayerNode`**(`packages/core/src/effect/layer-node.ts`),用 phantom type 解决 `Layer.provide` 缺类型检查的痛点;还自研了 `serviceUse`、`InstanceState`、`EffectBridge`、`KeyedMutex`、`RuntimeFlags` 等 10+ 个 Effect 工具。
4. **Provider 动态加载是核心机制**:`BUNDLED_PROVIDERS` 用动态 `import()` 加载 23 个 AI SDK provider;`resolveSDK` 走两阶段 —— 命中已装包直接工厂调用,未命中用 `Npm.add(model.api.npm)` **即时安装**到本地再动态 import。这等于支持任何 AI SDK provider,无需改代码。
5. **真正的"LSP server"模块其实是 LSP client**:`lsp/server.ts`(1983 行)管理 16+ 种 LSP 语言服务器的 spawn/connect,按文件扩展名 + workspace 标识符(package.json / pyproject.toml / Cargo.toml)决定根目录,二进制缺失时**自动从 GitHub Releases 下载**(zls、terraform-ls、texlab、tinymist 等)。
6. **"Snapshot" 是个隔离 git 仓库**:`snapshot/index.ts`(762 行)在 `~/.local/share/opencode/snapshot/<projectID>/<worktree-hash>/` 维护一个独立的 git 仓库,跟踪 ≤2MB 的文件变化,提供 revert、prune、diff;7 天 prune;只跟踪 file mode,不入 index,只针对 git 项目。
7. **双 runtime LLM 客户端并存**:`session/llm.ts` 是双 runtime 调度器 —— `experimentalNativeLlm` flag 开启时走 `session/llm/native-runtime.ts`(自研 `@opencode-ai/llm` LLMClient + RequestExecutor + WebSocketExecutor),失败时 fallback 到 AI SDK。这是为了支持 **GitLab Duo Workflow 那种 server-side 工具审批流**。

---

## 一、真实目录结构(27 个 workspace 包)

```
opencode/
├── packages/
│   ├── opencode/                 # v1 主包 — CLI 入口(349 TS)
│   ├── core/                     # v2 新架构(独立目录树)
│   ├── cli/                      # 通用 CLI 框架(yargs + Effect)
│   ├── tui/                      # Solid.js + OpenTUI(自研终端 UI 库)
│   ├── server/                   # HTTP server,14 个 group + 自动 OpenAPI
│   ├── sdk/                      # 自动从 server/api.ts 生成的 TS SDK
│   ├── app/                      # SolidStart 写的 Web UI
│   ├── ui/                       # 共享组件库(1698 文件,最大 UI 包)
│   ├── web/                      # 静态站点 + 着陆页
│   ├── desktop/                  # Electron 桌面应用
│   ├── console/                  # OpenCode Cloud SaaS 聚合包
│   ├── console/app/              # SaaS 前端
│   ├── console/core/             # SaaS 后端
│   ├── console/function/         # Cloudflare Worker
│   ├── console/mail/             # 邮件
│   ├── console/resource/         # 静态资源
│   ├── console/support/          # 客服
│   ├── enterprise/               # 分享页 + 公共网站(SolidStart)
│   ├── function/                 # 同步后端 — Cloudflare Workers + Durable Object
│   ├── stats/                    # 用量统计 worker
│   ├── slack/                    # Slack bot(thread 中创建独立 session)
│   ├── storybook/                # UI 组件文档
│   ├── containers/               # CI 用的预构建 Docker 镜像
│   ├── effect-drizzle-sqlite/    # 自研:Effect 集成 Drizzle ORM
│   ├── effect-sqlite-node/       # 自研:Effect 集成 node:sqlite
│   ├── identity/                 # 图标
│   ├── plugin/                   # 插件公开类型
│   ├── script/                   # 构建脚本
│   ├── llm/                      # 自研 LLM 协议层(@opencode-ai/llm)
│   ├── http-recorder/            # HTTP 录制/回放(测试用)
│   └── docs/                     # 文档站
├── install                       # 421 行 bash 安装脚本
├── sst.config.ts                 # SST 部署配置
├── bunfig.toml
├── turbo.json
├── AGENTS.md                     # 代码风格规约(7.6KB)
├── CONTEXT.md                    # v2 架构纲领(14KB,150+ 术语表)
└── CONTRIBUTING.md
```

`packages/opencode/src/` 顶层 30 个目录,349 个 TS 文件;`packages/core/src/` 约 80+ 个 TS 文件。`packages/ui` 最大(1698 文件)。

---

## 二、四大核心模块源码级真相

### 2.1 Agent 系统 —— 7 个内置 agent(不是 4 个)

| Agent | mode | hidden | 关键 permission | 用途 |
|-------|------|--------|----------------|------|
| `build` | primary | ❌ | 默认 allow,question/plan_enter allow | **默认 agent**,Tab 切换的正常模式 |
| `plan` | primary | ❌ | 禁所有 edit 工具,允许 plan file | 只读模式(Tab 切换) |
| `general` | subagent | ❌ | 禁用 todowrite | 多步任务并行委派(`@general` 触发) |
| `explore` | subagent | ❌ | 禁用所有,只开 grep/glob/list/bash/webfetch | **代码搜索** |
| `compaction` | primary | ✅ | 全 deny | 内部 compaction 流程 |
| `title` | primary | ✅ | 全 deny,temp 0.5 | 内部生成 session 标题 |
| `summary` | primary | ✅ | 全 deny | 内部 session 摘要 |

**Permission 三层合并**(`agent.ts:151-157`):
```ts
Permission.merge(defaults, agentOverride, user)
```
用户配置总是胜出。

**`disable` 机制**(`agent.ts:212-215`):用户可以禁用任何内置 agent,完全删除。

**`generate()` 动态生成 agent**(`agent.ts:367-455`):调 LLM 输出一段 JSON schema `{ identifier, whenToUse, systemPrompt }`,自动创建新 agent。

**外部目录白名单**(`agent.ts:117-128`):
- 默认所有外部目录 `ask`
- 例外:truncate 临时目录 + skill 目录 + reference 目录

### 2.2 Provider 系统 —— 30+ provider,动态 import

**BUNDLED_PROVIDERS(23 个,`provider.ts:107-131`)**:动态 `import()` 加载,只有用到的才进 bundle。

| 类别 | Provider |
|------|----------|
| **云厂商** | amazon-bedrock, google, google-vertex, azure |
| **通用** | anthropic, openai, openai-compatible, gateway, vercel |
| **推理** | xai, mistral, groq, deepinfra, cerebras, cohere |
| **聚合** | openrouter, alibaba, togetherai, perplexity |
| **专业** | github-copilot, gitlab-ai-provider, venice-ai-sdk-provider |

**两阶段 resolveSDK**(`provider.ts:1672`):
1. **命中已装包** → 直接工厂调用
2. **未命中** → `Npm.add(model.api.npm)` 即时安装到本地再动态 import

这意味着 OpenCode 几乎支持**任何 AI SDK provider**,无需改代码。

**双 runtime**:
- 默认走 Vercel AI SDK
- `experimentalNativeLlm` flag 开启走自研 `@opencode-ai/llm`(`packages/llm/`)
- 失败时自动 fallback 到 AI SDK

### 2.3 Tool 系统 —— 16 个内置 tool

`packages/opencode/src/tool/` 下面 16 个内置工具,**每个工具的 .ts 实现 + .txt 提示词**:

| 工具 | 文件 | 提示词 | 用途 |
|------|------|--------|------|
| `bash` | shell.ts | - | shell 执行(跨平台抽象) |
| `read` | read.ts | read.txt | 读文件 |
| `edit` | edit.ts | edit.txt | 编辑文件(737 行) |
| `write` | write.ts | write.txt | 写文件 |
| `glob` | glob.ts | glob.txt | 文件匹配 |
| `grep` | grep.ts | grep.txt | 内容搜索 |
| `webfetch` | webfetch.ts | webfetch.txt | HTTP 请求 |
| `websearch` | websearch.ts | websearch.txt | 联网搜索(Exa 集成) |
| `apply_patch` | apply_patch.ts | apply_patch.txt | Git patch 应用(只对 GPT 模型启用) |
| `lsp` | lsp.ts | lsp.txt | LSP 操作(实验性) |
| `skill` | skill.ts | skill.txt | 调用 Skill |
| `task` | task.ts | task.txt | 启动 sub-agent |
| `todo` | todo.ts | todowrite.txt | Todo 管理 |
| `question` | question.ts | question.txt | 反问用户 |
| `plan` | plan.ts | plan-enter/exit.txt | Plan 模式控制 |
| `invalid` | invalid.ts | - | 工具失败占位 |

**GPT 模型特殊规则**(`registry.ts`):
```ts
const usePatch = input.modelID.includes("gpt-") 
  && !input.modelID.includes("oss") 
  && !input.modelID.includes("gpt-4")
if (tool.id === ApplyPatchTool.id) return usePatch
if (tool.id === EditTool.id || tool.id === WriteTool.id) return !usePatch
```
GPT 系列(非 oss/4)用 `apply_patch` 不用 edit/write。

**插件工具自动发现**(`registry.ts`):
- 扫描 `~/.opencode/tool/` 目录的 `*.{js,ts}` 文件
- 扫描 `~/.opencode/plugins/` 的 npm 包
- 走 `defineTool()` 注册,统一 Zod 参数校验

### 2.4 Session 系统 —— 23 个子文件,6 个核心子模块

| 子模块 | 文件 | 职责 |
|--------|------|------|
| **主流程** | session.ts (1119 行)、processor.ts (1084 行) | 会话生命周期、消息处理循环 |
| **消息模型** | message.ts、message-v2.ts (744 行)、message-error.ts | 消息 schema 与错误处理 |
| **LLM 调用** | llm.ts (411 行)、llm/ 子目录 | 双 runtime 调度(AI SDK + native) |
| **Prompt 模板** | prompt.ts (1704 行)、prompt/ 14 个模板 | 按模型家族优化 prompt |
| **状态管理** | compaction.ts (524 行)、overflow.ts、revert.ts、retry.ts、summary.ts、reminders.ts、system.ts、todo.ts、status.ts、run-state.ts、instruction.ts、schema.ts、tools.ts | 会话内各种状态机 |
| **辅助** | id/、markdown.d.ts、sql.d.ts、audio.d.ts | ID 生成、类型定义 |

**Prompt 模板按模型家族优化**(`session/prompt/`):
- `anthropic.txt`、`gemini.txt`、`gpt.txt`、`kimi.txt`、`trinity.txt`
- `beast.txt`(自研模型?)、`codex.txt`、`copilot-gpt-5.txt`
- `default.txt`、`plan.txt`、`plan-mode.txt`
- `build-switch.txt`、`max-steps.txt`、`plan-reminder-anthropic.txt`

每个模型的 prompt 都针对其特性调过,这是个不折不扣的"模型适配层"。

**Compaction(上下文压缩)**:`compaction.ts` 524 行,提供会话级 summary,让长会话不至于爆 context。

**Revert**:`revert.ts` 提供回滚能力,跟 `/undo` 命令配合。

---

## 三、关键技术决策

### 3.1 Effect 4.0-beta 全量采用 + 自研整套 DI

**自研 `LayerNode`**:用 phantom type 解决 `Layer.provide` 缺类型检查的痛点。

```ts
// 典型模式
export const node = LayerNode.make(layer.pipe(Layer.provide(Ripgrep.defaultLayer)), [
  Config.node, Plugin.node, ..., Database.node,
])
```

**自研的工具集**(`packages/opencode/src/effect/`、`packages/core/src/effect/`):
- `LayerNode`:类型化 DI 容器
- `serviceUse(Service)`:Proxy 把 Service 暴露成零类型损失的模块
- `InstanceState`:把全局可变状态装进 Effect Service
- `EffectBridge`:Promise ↔ Effect 互转并恢复 ALS Context
- `KeyedMutex`:键控互斥锁
- `RuntimeFlags`:feature flag 服务
- `EffectPromise`:把 Effect 暴露成 Promise 兼容层

**为什么这么彻底?** —— Effect 4.0-beta 还在演进,OpenCode 等不及社区补齐这些工具,就自己造了。

### 3.2 7 层配置合并

```
1. 远程 .well-known/opencode(组织默认)
2. 全局 ~/.config/opencode/opencode.json
3. 环境变量 OPENCODE_CONFIG 指定的文件
4. 项目 ./opencode.json(c)
5. 本地 ./.opencode/opencode.json(c)
6. 内联 OPENCODE_CONFIG_CONTENT
7. 托管配置(企业级,最高优先级)
```

**关键特性**:配置**合并而非替换**,非冲突项全部保留;后一层仅覆盖冲突键。

### 3.3 权限系统

`packages/opencode/src/permission/`:

```ts
{ permission: "edit", pattern: "*.env", action: "ask" | "allow" | "deny" }
```

**最后匹配胜出**(`evaluate.ts`):遍历规则数组,最后一个匹配的 action 胜出。

支持的 `permission` 类型:bash、edit、write、read、webfetch、task、todowrite、question、plan_enter、plan_exit、external_directory、doom_loop。

**`external_directory` 白名单**:默认所有外部目录 `ask`,truncate 临时目录/skill/reference 目录 `allow`。

### 3.4 自研 LLM 协议层

`packages/llm/` 是 OpenCode 自研的 LLM 客户端,目的是:
- 支持 GitLab Duo Workflow 那种 server-side 工具审批流
- 统一 WebSocket 实时通信
- 自定义 RequestExecutor 调度

启动时通过 `experimentalNativeLlm` flag 开启,失败时自动 fallback 到 AI SDK。

### 3.5 自研 native 工具/平台抽象

- `effect-sqlite-node`:把 Node `node:sqlite` 包装成 `effect/unstable/sql/SqlClient`
- `effect-drizzle-sqlite`:在其上做 Drizzle ORM 集成
- `http-recorder`:HTTP 录制/回放(测试用)
- `lsp/server.ts`:管理 16+ 种语言 server 的 spawn/connect,二进制缺失时**自动从 GitHub Releases 下载**

---

## 四、关键反直觉点

### 4.1 ACP —— OpenCode 是 Agent,不是 Client

`packages/opencode/src/acp/service.ts`(1048 行)实现的是 **Agent Client Protocol** server 端 —— 把 OpenCode 自身打包成 **可以被 IDE(Zed、JetBrains、VS Code)调用的 agent**。

这意味着:VS Code 装个 ACP 插件,就能把 OpenCode 当成后端 agent 跑,享受 IDE 编辑体验 + OpenCode 的 agent 能力。

### 4.2 `control-plane/` —— OpenCode Cloud 的 Workspace 抽象

`packages/opencode/src/control-plane/`:
- `adapters/` —— 本地/Dev/Cloud 多 adapter
- `dev/` —— 开发模式 adapter
- `workspace.ts`(910 行)—— Workspace 抽象

这是给 **OpenCode Cloud**(SaaS 服务)用的 Workspace 抽象,支持本地开发、远程 dev 容器、云端沙箱多种环境。

### 4.3 `cli/tui/` vs `packages/tui/` —— 实际 TUI 在 `packages/tui/`

我第一版搞错了。TUI 的**实际实现**在 `packages/tui/`,基于 Solid.js + OpenTUI(自研终端 UI 库)。
`packages/opencode/src/cli/tui/` 只是**适配层**,把 TUI 接到 CLI 启动流程。

### 4.4 `enterprise/` —— 不是企业版 SDK,是 SolidStart 公开分享页

误读了!`enterprise/` 121K,实际是 SolidStart 写的**分享页 + 公共网站**:
- `share.tsx` —— 分享对话的公开页面
- `[...404].tsx` —— 404 处理
- 跟"企业版"没关系

### 4.5 `function/` / `containers/` / `slack` / `enterprise` 等小包

| 包 | 实际用途 |
|----|---------|
| `function/` | Cloudflare Workers 上的 Durable Object `SyncServer` + R2 bucket + Octokit GitHub App |
| `containers/` | GitHub Actions 用的预构建 Docker 镜像(base / bun-node / rust / tauri-linux / publish) |
| `slack/` | Slack bot,thread 中创建独立 session |
| `identity/` | 图标、favicon |
| `script/` | 构建脚本 |
| `llm/` | 自研 LLM 协议层 |
| `http-recorder/` | HTTP 录制/回放(测试用) |

### 4.6 `lsp/server.ts` 1983 行 —— 是 LSP Client,不是 Server

LSP 协议本身是 Client ↔ Server 架构。OpenCode 这个文件是**管理 16+ 种 LSP server 的 client**,负责:
- 按文件扩展名 + workspace 标识符决定根目录
- 二进制缺失时**自动从 GitHub Releases 下载**(zls、terraform-ls、texlab、tinymist 等)
- 维护 LSP 进程的 spawn/connect/通信

### 4.7 `snapshot/index.ts` 762 行 —— 是隔离 git 仓库

`~/.local/share/opencode/snapshot/<projectID>/<worktree-hash>/` 维护一个独立的 git 仓库:
- 跟踪 ≤2MB 的文件变化
- 只跟踪 file mode,不入 index
- 只针对 git 项目
- 提供 revert、prune、diff
- 7 天 prune

这是 OpenCode 实现 `/undo` 撤销的底层机制。

### 4.8 `session/prompt/` 14 个 prompt 模板的真实作用

- `anthropic.txt` —— Claude 系列专项
- `gemini.txt` —— Gemini 专项
- `gpt.txt` —— GPT 专项
- `kimi.txt` —— Moonshot Kimi 专项
- `trinity.txt` —— 某个三方模型?
- `beast.txt` —— 自研/测试用
- `codex.txt` —— OpenAI Codex 专项
- `copilot-gpt-5.txt` —— GitHub Copilot + GPT-5
- `default.txt` —— 默认 fallback
- `plan.txt` / `plan-mode.txt` —— Plan 模式
- `build-switch.txt` —— Plan → Build 切换提示
- `max-steps.txt` —— 最大步数限制
- `plan-reminder-anthropic.txt` —— Anthropic 专用 Plan 提醒

每个模型家族都有专属 prompt 优化。

---

## 五、项目现状

| 指标 | 数值 |
|------|------|
| Stars | 172,250 |
| Forks | 20,666 |
| Issues | 6,804 |
| 创建 | 2025-04-30 |
| 当前版本 | 1.17.0 |
| 默认分支 | dev |
| License | MIT |
| 主语言 | TypeScript |
| 仓库大小 | 286 MB |

**核心依赖**(`packages/opencode/package.json`):
- `ai` —— Vercel AI SDK
- `effect` —— Effect 4.0-beta
- `solid-js` —— UI 框架
- `drizzle-orm` + `better-sqlite3` / `node:sqlite` —— 数据库
- `tree-sitter` —— 代码解析
- `fuzzysort` —— 模糊搜索
- `remeda` —— 函数式工具

**Install 脚本**(`install`,421 行 bash):一站式安装,处理各种 Linux/macOS 发行版,自动选 Bun/Node,提供 dry-run、debug、verbose 等选项。

---

## 六、我自己的判断

### OpenCode 真正在解决的问题

**1. AI 编程工具的"模型 + 工具"标准化**

它不押注任何一家模型厂商,而是把 30+ 提供商抽象成统一接口 + 统一工具集。这等于给整个行业做了一层"AI 编程工具的 SDK 标准化层"。

**2. 多端同源体验**

CLI / TUI / Desktop / Web / Slack / ACP,所有端共享同一套 `server/api.ts` 暴露的 14 个 group(Health/Agent/Session/Message/Model/Provider/Permission/FileSystem/Command/Skill/Event/Question/Reference/Location),自动生成 OpenAPI + TS SDK。

这是真正在做"AI Agent 平台" —— 不只是 CLI 工具。

**3. 企业级落地**

7 层配置 + 4 种扩展(MCP / Plugin / Skill / Tool) + 托管配置下发 + Cloudflare Workers 同步后端 + Stripe 订阅 + Honeycomb 监控 + SSO,企业级一站式铺路。

### 性能 / 设计亮点

1. **LSP 自动下载 + 多语言管理** —— 装 opencode 就能用 LSP,无需手动配置
2. **Snapshot 用 git 隔离** —— 比 checkpoint 简单,跟现有 Git 工作流兼容
3. **provider 动态安装** —— 用户加新模型零成本
4. **prompt 按模型家族优化** —— 不是"一套 prompt 走天下",这点很专业
5. **Effect 全量采用 + 自研整套 DI** —— 工程化做到极致,代码风格规约 AGENTS.md 7.6KB

### 容易踩的坑

1. **Bun 锁定** —— 不是 Node,是 Bun 1.3+。开发者必须装 Bun
2. **Effect 4.0-beta** —— Effect 还是 beta,跟着升级有风险
3. **v1 + v2 双轨** —— 看代码要分清楚哪个是 v1 哪个是 v2,容易混
4. **巨文件** —— `provider.ts` 1962 行、`prompt.ts` 1704 行、`session.ts` 1119 行、`processor.ts` 1084 行,后续维护需要拆

### 不要被 README 误导

README 强调 "open source coding agent",但实际上:
- 完整定位是 **AI Agent 平台**(27 个包,含 SaaS、Cloud、Workers、Slack、监控)
- v2 架构已经在重构,不是稳定版
- 商业化路径是 **OpenCode Cloud**(Stripe 订阅 + 企业版 + 托管),CLI 工具本身只是入口

### 适合借鉴 / 不适合借鉴

**适合借鉴**:
- Effect 4.0 全量采用的工程化思路
- Provider 动态 import 机制
- LSP client 自动管理(下载、spawn、workspace 识别)
- prompt 按模型家族拆分
- 多端同源架构(server/api.ts 共享)

**不适合借鉴**:
- Bun 锁定(生态不够成熟)
- v1/v2 双轨同时存在(过渡期状态,新项目不需要这样)
- 27 个包 + 自研整套 Effect 工具(对小项目过度工程化)

### 如果要 fork / 二次开发,先看什么

1. **README + AGENTS.md + CONTEXT.md** —— 理解定位 + 代码风格 + v2 架构纲领
2. **`packages/opencode/src/index.ts`** —— CLI 入口
3. **`packages/opencode/src/agent/agent.ts`** —— 7 个内置 agent 真相
4. **`packages/opencode/src/provider/provider.ts`** —— 多 provider 抽象
5. **`packages/opencode/src/tool/registry.ts`** —— 工具注册机制
6. **`packages/opencode/src/session/llm.ts` + `session/prompt/`** —— LLM 调度 + prompt 模板
7. **`packages/opencode/src/lsp/server.ts`** —— LSP client 实现
8. **`packages/core/src/effect/layer-node.ts`** —— 自研 DI 框架
9. **`packages/core/src/session/runner/`** —— v2 SessionRunner(看未来方向)
10. **`packages/llm/`** —— 自研 LLM 协议层

---

## 七、价值评估(我的建议)

**OpenCode 适合谁**:
- 想要**一个工具打通所有模型**的开发者
- **终端党 / Vim 党** + 可定制需求
- **企业内统一 AI 编程工具**的团队
- **研究 AI Agent 架构**的学习者(代码质量极高,值得读)
- 想做 **IDE 集成**(Zed/JetBrains/VS Code)的团队 —— ACP server 已就位

**OpenCode 不适合谁**:
- 想要"开箱即用 GUI"的用户(Cursor/Claude Desktop 更合适)
- **纯新手** —— Bun + Effect + 27 个包 + 7 层配置的复杂度劝退
- **生产环境强依赖稳定**的团队 —— v2 还在 60-70% 完成度,API 变动可能

**核心竞争优势**:
- 开源 + 模型无关 + 平台化(竞品都没有同时占齐这三点的)
- 工程化做到极致(Effect 4.0 全量 + 自研 DI + 类型严格)
- 商业化路径清晰(OpenCode Cloud + 企业版 + Zen 模型市场)

**核心风险**:
- 27 个包 + v1/v2 双轨,长期维护成本高
- Bun 生态 + Effect beta,有不可控依赖风险
- 商业化和开源的张力(企业版特性可能影响开源体验)

---

## 八、关键文件速查表(更新版)

| 想了解 | 看这个文件 |
|--------|-----------|
| CLI 入口 | `packages/opencode/src/index.ts` |
| **7 个内置 agent** | `packages/opencode/src/agent/agent.ts`(456 行) |
| **30+ provider 抽象** | `packages/opencode/src/provider/provider.ts`(1962 行) |
| **Provider 转换逻辑** | `packages/opencode/src/provider/transform.ts`(1408 行) |
| **16 个工具注册** | `packages/opencode/src/tool/registry.ts` |
| **edit 工具实现** | `packages/opencode/src/tool/edit.ts`(737 行) |
| **shell 跨平台** | `packages/opencode/src/tool/shell.ts` + `tool/shell/` |
| **会话主流程** | `packages/opencode/src/session/session.ts`(1119 行) |
| **会话消息处理** | `packages/opencode/src/session/processor.ts`(1084 行) |
| **LLM 双 runtime** | `packages/opencode/src/session/llm.ts`(411 行) + `session/llm/` |
| **Prompt 模板** | `packages/opencode/src/session/prompt.ts`(1704 行) + `session/prompt/` |
| **上下文压缩** | `packages/opencode/src/session/compaction.ts`(524 行) |
| **ACP server 端** | `packages/opencode/src/acp/service.ts`(1048 行) |
| **LSP client** | `packages/opencode/src/lsp/server.ts`(1983 行) |
| **Snapshot 隔离 git** | `packages/opencode/src/snapshot/index.ts`(762 行) |
| **Control Plane** | `packages/opencode/src/control-plane/workspace.ts`(910 行) |
| **MCP 实现** | `packages/opencode/src/mcp/index.ts`(1010 行) |
| **HTTP Server** | `packages/opencode/src/server/routes/`(多个 group) |
| **TUI 入口** | `packages/opencode/src/cli/cmd/tui/app.tsx` |
| **TUI 实际实现** | `packages/tui/`(198 TS 文件) |
| **Web App 入口** | `packages/app/src/app.tsx` |
| **HTTP API 端点** | `packages/server/src/api.ts` |
| **配置加载** | `packages/opencode/src/config/config.ts`(676 行) |
| **权限系统** | `packages/opencode/src/permission/evaluate.ts` + `permission/index.ts` |
| **v2 DI 框架** | `packages/core/src/effect/layer-node.ts` |
| **v2 Session Runner** | `packages/core/src/session/runner/index.ts` |
| **v2 SystemContext** | `packages/core/src/system-context/builtins.ts` |
| **自研 LLM 协议** | `packages/llm/`(100 TS 文件) |
| **部署** | `sst.config.ts` + `infra/` |
| **代码风格** | `AGENTS.md` |
| **v2 架构纲领** | `CONTEXT.md`(14KB,150+ 术语表) |

---

## 九、读后感

**这个项目的真实分量远超 README 给的印象**。

- README 说"open source AI coding agent",实际是 **AI Agent 平台**(27 包 + v1/v2 双轨 + 商业化)
- 一周内能 clone 下来的项目里,这个是少数能让你"读源码就像看生产级架构书"的
- 半年从 0 到 17 万 star,这个速度说明产品定位和市场都打对了
- 工程化做到 Effect 4.0 全量 + 自研 DI,这不是普通创业团队能堆出来的代码量

**最让我意外的几个点**:
1. **LSP 自动下载二进制** —— 用户装 opencode 就能直接享受多语言 LSP,这个体验很少有工具给到
2. **provider 动态 import + Npm.add** —— 加新模型零成本,这个设计很优雅
3. **v1/v2 双轨 + `core/v1/*` 适配层** —— 业务不停的情况下重构,这是教科书级的迁移模式
4. **prompt 按模型家族拆 14 个模板** —— 细节做到这个程度的真不多
5. **Snapshot 用独立 git 仓库** —— 比 checkpoint 简单太多,而且跟 Git 生态完全兼容

**如果你是做 AI Agent 的同行,这个仓库值得花一两周通读一遍**。不是学怎么用,而是学**架构怎么演进、模块怎么拆、平台怎么搭**。

---

*报告基于 /workspace/opencode 真实源码 + 51KB 详细子报告(REPORT.md)*
*所有 file:line 引用均来自 git clone 后的源码,非二手资料*

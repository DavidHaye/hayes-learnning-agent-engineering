# OpenCode 项目深度解构

> 项目仓库:https://github.com/sst/opencode
> 官网:https://opencode.ai
> 一句话定位:**面向终端的开源 AI 编程代理**(The AI coding agent built for the terminal),由 SST 团队开发,MIT 开源协议。

---

## 一、项目概览

### 1.1 它到底是什么

OpenCode 是一款 **CLI/TUI 优先** 的 AI 编程助手(coding agent),跟 Cursor、Claude Code、Codex CLI、Gemini CLI 属于同一赛道。它的几个核心标签:

- **开源透明** — MIT 协议,代码可审计
- **模型无关** — 支持 75+ 模型提供商(Anthropic、OpenAI、Google、Azure、Mistral、Groq、AWS Bedrock、X.AI、OpenRouter、GitHub Copilot、Ollama 本地模型等),不绑定单一厂商
- **隐私优先** — 不存储你的代码和上下文,可完全自托管
- **原生 TUI** — 不是套壳 IDE,终端体验做了深度优化(基于 SolidJS + @opentui/solid)
- **零工具成本** — 工具免费,只付模型 API 费用

### 1.2 跟同类工具的差异化

| 维度 | OpenCode | Claude Code | Cursor |
|------|----------|-------------|--------|
| 形态 | CLI + TUI | CLI | IDE |
| 学习成本 | 中 | 中 | 低 |
| 模型锁定 | 无(75+) | 仅 Anthropic | 多模型但需订阅 |
| 扩展机制 | Skills + MCP + 插件 | 有限 | MCP |
| 开源 | MIT | 闭源 | 闭源 |
| 自托管 | ✅ | ❌ | ❌ |

---

## 二、技术栈全景

OpenCode 的技术选型比较激进,几乎全是当下最 hot 的工具链:

| 类别 | 选型 | 备注 |
|------|------|------|
| 运行时 | **Bun 1.3+** | 不用 Node.js,启动速度和 TS 性能都更好 |
| 语言 | **TypeScript 5.8** | 全栈 TS |
| Monorepo | Bun Workspaces + Turborepo | 经典组合 |
| AI 抽象层 | **Vercel AI SDK (ai@5.x)** | 多模型统一接口 |
| Web 框架 | Hono(服务端)+ SolidJS(前端) | 轻量、高性能 |
| 桌面框架 | **Tauri 2.x** | 取代 Electron |
| 数据库 | **SQLite + Drizzle ORM** | 本地持久化 |
| TUI 渲染 | **@opentui/solid** | SolidJS 语法的终端渲染 |
| 代码解析 | **Tree-sitter** | AST 级精确编辑 |
| 配置格式 | JSONC(JSON with Comments) | 比纯 JSON 友好 |
| 函数式工具 | **Effect 库** | 错误处理、依赖管理 |
| Schema 验证 | **Zod 4.x** | 类型安全 |
| 样式 | Tailwind CSS 4.x | |
| 部署 | **SST + Cloudflare Workers** | 边缘部署 |

**亮点观察**:Bun + Effect + Tree-sitter 这套组合在开源项目里不算常见,工程味道很浓。SolidJS 用在 TUI 上(用 @opentui/solid)是个亮点,等于把 React/Solid 那种组件化思路搬到了终端里。

---

## 三、Monorepo 目录结构

```
opencode/
├── packages/
│   ├── opencode/          # 核心:CLI + TUI + AI 引擎(最大)
│   ├── ui/                # 共享组件库
│   ├── app/               # Web 前端(SolidJS)
│   ├── desktop/           # Tauri 桌面应用
│   ├── console/           # SaaS 控制台后台
│   └── plugin/            # 插件 SDK(@opencode-ai/plugin)
├── infra/                 # 基础设施代码(SST)
│   ├── app.ts
│   ├── console.ts
│   └── enterprise.ts
├── sst.config.ts          # SST 部署配置
└── AGENTS.md              # AI 行为规约 + 代码风格
```

### 核心包 `packages/opencode/src/` 内部

```
src/
├── index.ts              # 项目入口
├── cli/cmd/              # CLI 命令定义(tui/run/auth/...)
├── provider/             # 多模型抽象层(最大单文件,~54KB)
├── tool/                 # 内置工具集
│   ├── bash.ts           # shell 执行(tree-sitter 解析)
│   ├── read.ts           # 文件读取
│   ├── edit.ts           # 文件编辑(21KB 复杂实现)
│   ├── write.ts          # 文件写入
│   ├── glob.ts           # 文件匹配
│   ├── grep.ts           # 内容搜索
│   ├── webfetch.ts       # HTTP 请求
│   ├── websearch.ts      # 联网搜索(Exa)
│   ├── codesearch.ts     # 代码搜索
│   ├── task.ts           # 子任务
│   ├── todowrite.ts      # Todo 管理
│   ├── apply_patch.ts    # Git patch 应用
│   ├── skill.ts          # Skill 调用
│   └── lsp.ts            # LSP 集成(实验性)
├── session/              # 会话管理
├── agent/                # Agent 编排
│   └── agent.ts          # Agent 配置
├── permission/           # 权限控制
│   └── service.ts
├── config/               # 配置加载
├── storage/              # 数据库层(Drizzle Schema)
├── server/routes/        # API 路由
│   ├── session.ts
│   ├── project.ts
│   ├── provider.ts
│   ├── permission.ts
│   ├── config.ts
│   ├── file.ts
│   ├── pty.ts
│   └── mcp.ts
├── mcp/                  # MCP 协议实现
├── lsp/                  # LSP 集成
├── plugin/               # 插件系统
└── skill/                # Skill 系统
```

---

## 四、四大核心子系统

### 4.1 Provider 系统(多模型抽象)

这是 OpenCode 最大的设计亮点之一。它在 `provider/provider.ts` 实现了统一的模型接口,上面跑 75+ 提供商:

```
┌─────────────────────────────────────┐
│         Agent / Session 层          │
└──────────────┬──────────────────────┘
               │ 统一接口
┌──────────────▼──────────────────────┐
│      Vercel AI SDK (ai@5.x)         │
└──────────────┬──────────────────────┘
               │
   ┌───────────┼────────────┬──────────┐
   ▼           ▼            ▼          ▼
Anthropic   OpenAI       Google     本地 Ollama
(直连)      (直连)       (直连)     (兼容 OpenAI)
   │
   └─ 通过 SDK ──► Bedrock / X.AI / Together / Perplexity / OpenRouter / GitLab
```

**集成方式分类**:
- **直连**:Anthropic、OpenAI、Google、Azure、Mistral、Groq、Cohere、DeepInfra
- **SDK 桥接**:AWS Bedrock、X.AI、Together AI、Perplexity、OpenRouter、GitLab
- **特殊协议**:GitHub Copilot(OpenAI 兼容 API)
- **自定义端点**:任意 OpenAI 兼容 API

### 4.2 Tool 系统(Agent 工具调用)

OpenCode 内置了 13 个核心工具,Agent 可以像 Claude Code 一样自动调用:

| 工具 | 功能 | 实现细节 |
|------|------|---------|
| `bash` | 执行 shell 命令 | 用 tree-sitter 解析输出,结构化返回 |
| `read` | 读文件 | 支持行号偏移读取 |
| `edit` | 编辑文件 | 字符串精确替换,21KB 的复杂逻辑(支持多模匹配、patch 校验) |
| `write` | 写文件 | 创建/覆盖 |
| `glob` | 文件模式匹配 | 类似 glob 库 |
| `grep` | 内容搜索 | ripgrep 风格 |
| `webfetch` | HTTP 请求 | 抓取并转换内容 |
| `websearch` | 联网搜索 | 集成 Exa 搜索 |
| `codesearch` | 代码搜索 | 跨项目符号搜索 |
| `task` | 子任务 | 启动 sub-agent |
| `todowrite` | Todo 列表 | 任务规划与跟踪 |
| `apply_patch` | Git patch | 应用 diff |
| `skill` | Skill 调用 | 调用预定义技能 |
| `lsp` | LSP 操作 | 实验性,提供 IDE 级代码智能 |

**关键设计**:工具通过 `tool/registry.ts` 注册,统一 Schema 校验(Zod),所有调用都受权限系统约束。

### 4.3 Agent 系统(编排)

内置三种 Agent 模式:

| Agent | 定位 | 权限 |
|-------|------|------|
| `build`(主) | 实际开发 | 全权限,可编辑/执行 |
| `plan`(子) | 方案设计 | 只读,不允许编辑 |
| `sandbox`(子) | 隔离实验 | 受限权限 |

**核心工作流**:
1. 用户在 TUI 输入需求
2. 默认进入 `build` 模式,Agent 自主决定调用哪些工具
3. 用户可按 `Tab` 切到 `plan` 模式,AI 只能分析不能改
4. 通过 `task` 工具可启动 sub-agent 做并行子任务

### 4.4 Permission 系统(权限控制)

这是 OpenCode 在安全上的核心设计。配置示例:

```json
{
  "permissions": [
    { "permission": "bash:*", "action": "ask" },
    { "permission": "edit:*.ts", "action": "allow" }
  ]
}
```

支持 `allow` / `ask` / `deny` 三种动作,可针对:
- 工具名(`bash`、`edit`、`write`...)
- 路径模式(`*.ts`、`src/**`)
- 域名(网络请求)

**配置合并**:全局 → 项目 → 本地 → 托管配置,后者可覆盖前者,但非冲突项会保留。

---

## 五、配置系统(7 层优先级)

从低到高:

1. **远程配置** — `.well-known/opencode`(组织级默认值)
2. **全局配置** — `~/.config/opencode/opencode.json`
3. **环境变量** — `OPENCODE_CONFIG` 指定的文件
4. **项目配置** — `./opencode.json(c)`
5. **本地配置** — `./.opencode/opencode.json(c)`
6. **内联配置** — `OPENCODE_CONFIG_CONTENT` 环境变量
7. **托管配置** — 企业级管理(最高优先级,可由企业强制下发)

最简配置示例:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "theme": "opencode",
  "model": "anthropic/claude-sonnet-4-5",
  "autoupdate": true
}
```

---

## 六、扩展机制(4 大扩展点)

OpenCode 把"扩展"做成了完整的生态:

| 扩展类型 | 位置 | 形式 |
|---------|------|------|
| **自定义工具** | `~/.opencode/tool/*.ts` | TS 文件,用 `defineTool()` 定义 |
| **自定义命令** | `~/.opencode/commands/` | Markdown 模板 |
| **自定义 Skill** | `~/.opencode/skills/` | Skill 包 |
| **MCP 服务器** | `opencode.json` 配置 | 通过 MCP 协议扩展外部工具 |
| **插件包** | `~/.opencode/plugins/` | npm 包形式 |

### Plugin SDK 示例

```typescript
import { defineTool } from "@opencode-ai/plugin"
import { z } from "zod"

export default defineTool({
  name: "my-tool",
  description: "A custom tool",
  parameters: z.object({ query: z.string() }),
  execute: async ({ query }) => ({ result: `Processed: ${query}` })
})
```

---

## 七、TUI 体验设计

技术亮点:
- 用 SolidJS 组件化思路写终端 UI(@opentui/solid)
- 支持自定义主题
- LSP 集成,提供 IDE 级代码智能(跳转、补全)
- 图片支持(直接拖到终端)
- 实时文件变更可视化
- 会话分享(`/share` 生成链接)

**关键快捷键**:
- `Tab` — 切换 Plan/Build 模式
- `Ctrl+K` — 调出命令面板
- `Ctrl+X T` — 切换主题
- `@` — 模糊搜索项目文件

---

## 八、数据库与存储

| 平台 | 数据库路径 |
|------|-----------|
| macOS/Linux | `~/.local/share/opencode/opencode.db` |
| Windows | `%APPDATA%/opencode/opencode.db` |
| 自定义 | `OPENCODE_DB` 环境变量 |

用 **Drizzle ORM + SQLite** 存会话、消息、配置、权限规则等。

---

## 九、典型工作流

```
1.  cd your-project
2.  opencode              # 启动 TUI
3.  /init                 # 生成 AGENTS.md,初始化项目上下文
4.  Tab → Plan            # 切到规划模式
5.  "设计一个用户认证系统"  # AI 输出方案
6.  Tab → Build           # 切回构建模式
7.  "按刚才的方案实现"      # AI 执行
8.  /undo                 # 不满意就回滚
9.  /compact              # 上下文太长就压缩
10. /share                # 分享对话给同事
```

**黄金口诀**:**先 Plan 再 Build,小步快跑,永远可回滚**。

---

## 十、基础设施与商业化

- **部署**:SST + Cloudflare Workers + D1 Database
- **Console 后端**:用 PlanetScale(MySQL)做 SaaS 控制台
- **计费**:Stripe
- **保护机制**:`production` 阶段受 SST 保护,防误删
- **企业版**:`infra/enterprise.ts` 提供托管配置下发能力

---

## 十一、代码风格(看 AGENTS.md)

这个项目的代码规约很有意思,有点 Rust/Go 那种克制风:

- **命名**:优先单词 `cfg` `err` `opts` `dir` `root`,避免冗长驼峰
- **变量**:优先 `const`,能用三元就别 `let + 赋值`;只用一次的值直接内联
- **控制流**:避免 `else`,用 early return;避免 `try/catch`(除非必要);优先 `map/filter/flatMap` 而非 for 循环
- **解构**:别瞎解构,用点号访问保留上下文
- **类型**:避免 `any`;依赖类型推断,减少显式标注
- **DB Schema**:字段用 `snake_case`,避免手动映射
- **运行时**:用 Bun API(如 `Bun.file()`)

---

## 十二、学习路径建议

| 阶段 | 目标 | 重点文件 |
|------|------|---------|
| 1. 全局 | 建立整体印象 | README、CONTRIBUTING、AGENTS.md |
| 2. 核心引擎 | 吃透核心逻辑 | `config/` → `storage/` → `provider/provider.ts` → `tool/registry.ts` → `session/` → `agent/agent.ts` → `permission/` → `server/` |
| 3. 前端 | 理解 UI | `packages/ui/`、`packages/app/src/app.tsx`、`cli/cmd/tui/` |
| 4. 扩展 | 掌握扩展 | `mcp/`、`lsp/`、`plugin/`、`skill/` |
| 5. 基础设施 | 看懂部署 | `sst.config.ts`、`infra/`、`packages/console/` |

---

## 十三、与主流 CLI 编程 Agent 的横向对比

| 工具 | 厂商 | 模型锁定 | 开源 | 扩展机制 | 终端体验 |
|------|------|---------|------|---------|---------|
| **OpenCode** | SST(独立团队) | ❌ 75+ | ✅ MIT | Skills + MCP + Plugin | ⭐⭐⭐⭐⭐ |
| Claude Code | Anthropic | ✅ Claude 系 | ❌ | 有限 | ⭐⭐⭐⭐ |
| Codex CLI | OpenAI | ✅ OpenAI | ✅ Apache | 自定义命令 | ⭐⭐⭐ |
| Gemini CLI | Google | ✅ Gemini | ✅ Apache | Extension | ⭐⭐⭐⭐ |
| Cline | 社区 | ❌ 多模型 | ✅ Apache | MCP | (VS Code 插件) |
| Qoder CLI | 阿里 | ❌ | ❌ | 自定义命令 | ⭐⭐⭐ |

OpenCode 的差异化在于:**完全开源 + 模型无关 + TUI 体验做到极致**。

---

## 十四、价值判断(我自己的看法)

**优势**:
- 技术选型前沿,工程化做得很到位(Bun + Effect + Drizzle + Tree-sitter)
- 75+ 模型支持是真功夫,等于"用 AI 编程工具的瑞士军刀"
- 7 层配置系统 + 4 种扩展机制,企业级友好
- TUI 渲染用 SolidJS 是个亮点,UI 灵活度比传统 TUI 高一档
- 团队(SST)有持续运营能力,Cloudflare 上的服务也在跑

**潜在顾虑**:
- 工具完全免费,商业化路径(SaaS Console + 企业版)还在探索
- Bun 生态相对小众,出问题 debug 资料不如 Node 多
- 内部有些单文件特别大(provider.ts 54KB、edit.ts 21KB),后续维护需要拆

**适合谁**:
- 想用一个工具打通所有模型的开发者
- 终端党、Vim 党、喜欢可定制的工程师
- 需要在企业内统一 AI 编程工具的团队
- 喜欢研究 AI Agent 架构的学习者(代码质量够好,值得读)

---

## 十五、关键文件速查表

| 想了解 | 看这个文件 |
|--------|-----------|
| 项目入口 | `packages/opencode/src/index.ts` |
| CLI 命令 | `packages/opencode/src/cli/cmd/` |
| AI 调用 | `packages/opencode/src/provider/provider.ts` |
| 工具定义 | `packages/opencode/src/tool/*.ts` |
| 会话管理 | `packages/opencode/src/session/` |
| Agent 编排 | `packages/opencode/src/agent/agent.ts` |
| 数据库 Schema | `packages/opencode/src/storage/` |
| API 路由 | `packages/opencode/src/server/routes/` |
| Web 入口 | `packages/app/src/app.tsx` |
| TUI 入口 | `packages/opencode/src/cli/cmd/tui/app.tsx` |
| 配置加载 | `packages/opencode/src/config/` |
| 权限系统 | `packages/opencode/src/permission/service.ts` |
| MCP 集成 | `packages/opencode/src/mcp/` |
| 插件 SDK | `packages/plugin/` |
| 部署 | `sst.config.ts` + `infra/` |

---

*报告生成于 2026-06-10。OpenCode 仍在快速迭代,部分细节可能随版本变化,建议直接看 GitHub 仓库最新代码。*

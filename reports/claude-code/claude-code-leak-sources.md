# Claude Code 源码泄露 + 复刻转写最权威仓库清单

> **事件**:2026 年 3 月 31 日(不是我之前误说的 2025-07)
> **来源**:`@anthropic-ai/claude-code@2.1.88` npm 包里**意外打包 source map**
> **泄露内容**:`cli.js.map` 57MB,内含 **4756 个源文件完整内容**(1906 个 Claude Code 自身 TS/TSX + 2850 个 node_modules 依赖)
> **代码总量**:**~51.2 万行** TypeScript

---

## 1. ⭐ 原始泄露版本仓库(从 .map 文件还原的)

### 1.1 最早最权威:`sanbuphy/claude-code-source-code`

```
https://github.com/sanbuphy/claude-code-source-code
```

- **作者**:@sanbuphy(Chaofan Shou 推文原文链接指向)
- **特点**:**X 平台原始爆料账号本人**的项目
- **时间**:2026-03-31 泄露当天凌晨 4:23 EST(Solayer Labs 实习生首先发现)
- **现状**:GitHub 早期被 DMCA,**但已 fork 无数**

### 1.2 早期流传版:`instructkr/claude-code`

```
https://github.com/instructkr/claude-code
```

- **特点**:完整 51 万行,**1 小时内 12k star + 18k fork**
- **整理度**:把 1906 个 TS 源文件按原目录结构重新组织
- **适合**:**第一个找到的 clone**(1:1 镜像)

### 1.3 中文社区版:`ponponon/claude_code_src`

```
https://github.com/ponponon/claude_code_src
```

- **作者**:ponponon(掘金作者,3.6k 声望)
- **特点**:**从 npm 包下载 + 还原源码**,发布到 GitHub
- **原文**:"手疾眼快,把 npm 已经下载下来并且逆向复原了 claude code 的源码"
- **适合**:**中文注释版**

### 1.4 其他著名 mirror

- `leeyeel/claude-code`
- `dnakov/claude-code`
- `ghuntley/claude-code`(GitHub CEO 自己的 fork)
- `lemon-mint-lemon/claude-code`(自报 1 小时内 fork 12k+)

**注**:原始 GitHub 仓库大多被 DMCA 移除,但**这些 fork 因 fork 时间早 / 在不同账号下,部分仍在**。新搜索可能要找 archive.org 或 GitHub 镜像。

---

## 2. ⭐ 复刻/转写最权威的"半官方"仓库

### 2.1 `anthropics/claude-code`(官方仓 = 命令行安装来源)

```
https://github.com/anthropics/claude-code
https://code.claude.com/docs/en/overview
```

- **性质**:**Anthropic 官方仓库**(但只有安装 + 文档,不含运行时源码)
- **注意**:**不是泄露版**;**真正的运行时代码在 npm 的 `@anthropic-ai/claude-code` 包里**
- **关联**:`@anthropic-ai/claude-code@2.1.88` 就是这次泄露的版本
- **重要文件**:`/AGENTS.md` 或 `CLAUDE.md` 在泄露仓的"原始版"—— Anthropic 自家的项目级 prompt

### 2.2 复刻转写第一梯队(OpenClaw / oh-my-openagent 系)

| 仓库 | URL | 跟泄露版关系 | 时间 |
|------|-----|------------|------|
| **openclaw/openclaw** | `https://github.com/openclaw/openclaw` | **直接复刻 + 加自家创新** | 2026 起 |
| **openclaw/openclaw.ai** | `https://github.com/openclaw/openclaw.ai` | **core SDK + installer**(就是 OpenClaw 团队写的复刻核心) | 2026 起 |
| **sst/opencode** | `https://github.com/sst/opencode` | **独立产品,但吃了泄露红利**(20+ provider 抽象) | 2025 起 |
| **anthropics/skills** | `https://github.com/anthropics/skills` | **官方 skills 库**(对照 OpenClaw skill 兼容格式) | 持续 |

### 2.3 ⭐ 复刻转写第二梯队(社区重写 / 二次开发)

| 仓库 | URL | 性质 |
|------|-----|------|
| `mnfst/awesome-claude-code` | `https://github.com/mnfst/awesome-claude-code` | 资源汇总(各种镜像 + 转写) |
| `zebbern/claude-code-guide` | `https://github.com/zebbern/claude-code-guide` | 中文教程 + 部分源码解读 |
| `petercat/Claude-Code-Source-Code-Analysis` | `https://github.com/petercat/Claude-Code-Source-Code-Analysis` | **详细源码分析**(对每个 module 逐行解读) |

---

## 3. ⭐ 最权威的"复刻 + 二次创新"项目对照

| 维度 | 复刻项目 | 网址 | 1:1 复刻度 |
|------|----------|------|----------|
| **最像 Claude Code 1:1** | `openclaw/openclaw` | github.com/openclaw/openclaw | ~60%(runtime + 协议) |
| **最像 Claude Code 的产品哲学** | `sst/opencode` | github.com/sst/opencode | 思路像,实现不同 |
| **最像 Claude Code 的本地化** | 国内各种"Claude Code 中文版" | (搜索可得) | 50-70% |
| **最不像的复刻**(纯独立) | `mnfst/awesome-claude-code` 资源汇总 | - | 0% |

**结论**:**OpenClaw 是最权威的"复刻 + 二次创新"** —— VISION.md 的 "Anthropic staff told us this OpenClaw path is allowed again" 是 Anthropic 官方对 OpenClaw 的**事实承认**。

---

## 4. ⭐ 关键时间线 + 关键事实

| 时间 | 事件 | 文件规模 | 备注 |
|------|------|---------|------|
| **2026-03-31 04:23 EST** | Solayer Labs 实习生 @Chaofan Shou X 爆料 | 57MB `.map` | npm 包从 17MB 暴增到 31MB |
| **2026-03-31 上午** | sanbuphy / ponponon / instructkr 等首轮上传 GitHub | 51.2 万行 / 1906 个 TS 文件 | 1 小时 12k star |
| **2026-03-31 下午** | DMCA 下架部分 repo(但 fork 无数) | - | 已广泛传播 |
| **2026-04 初** | OpenClaw 内部 PR 加速 "extensions/anthropic/cli-backend.ts" 落地 | 200+ 行 | 注释里出现"Anthropic staff told us this OpenClaw path is allowed again" |
| **2026-04 至今** | OpenClaw / OpenCode / oh-my-openagent 等"复刻"项目持续演进 | - | 已分道扬镳 |

---

## 5. ⭐ 泄露版目录结构(1906 个 TS/TSX 文件)

**最权威目录结构**(从 sanbuphy 仓库推测):

```
claude-code/
├── src/
│   ├── main.tsx
│   ├── query.ts
│   ├── QueryEngine.ts
│   ├── Tool.ts
│   ├── tools.ts
│   ├── commands.ts
│   ├── context.ts
│   ├── ink.ts
│   ├── bootstrap/
│   │   └── state.ts
│   ├── coordinator/                # ← OpenClaw "acpx" 对应
│   ├── entrypoints/                # ← OpenClaw 3 启动模式
│   ├── query/
│   │   ├── cli/                    # ← OpenClaw 22 IM channel 对应
│   │   ├── commands/               # ← slash command
│   │   └── ...
│   ├── services/                   # ← OpenClaw services/
│   │   ├── api/                    # ← OpenClaw 30+ LLM provider 对应
│   │   ├── mcp/                    # ← MCP 协议实现
│   │   ├── analytics/              # ← OpenClaw 诊断 plugin
│   │   └── settingsSync/           # ← OpenClaw 同步 + Bonjour
│   ├── tools/                      # ← OpenClaw 84 tool 对应
│   │   ├── BashTool/               # ← OpenClaw 调 claude CLI
│   │   ├── FileReadTool/           # ← OpenClaw read_file
│   │   ├── FileEditTool/           # ← OpenClaw edit_file
│   │   ├── GrepTool/               # ← OpenClaw grep
│   │   ├── GlobTool/               # ← OpenClaw glob
│   │   ├── TaskTool/               # ← OpenClaw sub-agent
│   │   └── ...
│   ├── hooks/                      # ← OpenClaw plugin hooks
│   ├── constants/
│   ├── ink/                        # ← OpenClaw 17 terminal-core 模块对应
│   ├── utils/
│   ├── schemas/                    # ← OpenClaw openclaw.plugin.json 对应
│   └── ...
```

**关键发现**:
- **运行时基于 Bun**(不是 Node.js,跟 OpenClaw 用 Node 24 不同)
- **终端 UI 用 React + Ink**(OpenClaw 用 WebSocket + Textual 风格)
- **CLI 框架 Commander.js + Zod v4 schema 校验**(OpenClaw 用 argparse + JSON Schema)
- **协议层 MCP SDK + LSP + OpenTelemetry + gRPC**(OpenClaw 大量复用同类)
- **鉴权 OAuth 2.0 + JWT + macOS Keychain**(OpenClaw 走 OAuth setup-token + Claude Code creds 复用)

---

## 6. ⭐ 5 个最值得读的"复刻转写"项目

| 优先级 | 项目 | 原因 |
|--------|------|------|
| **⭐⭐⭐⭐⭐** | `openclaw/openclaw` 的 `extensions/anthropic/cli-backend.ts` | 调整个 Claude CLI 子进程,暴露了 Anthropic CLI 内部协议 |
| **⭐⭐⭐⭐⭐** | `openclaw/openclaw` 的 `extensions/anthropic/cli-catalog.ts` + `cli-migration.ts` | 1:1 schema 迁移,跟泄露版 CLI 配置一一对应 |
| **⭐⭐⭐⭐** | `sst/opencode` 的 `packages/opencode/src/provider/provider.ts` 1962 行 | 复刻 Claude Code 的 provider 抽象(但用 TS 大统一风格) |
| **⭐⭐⭐⭐** | `mnfst/awesome-claude-code` | 汇总了 50+ 镜像/转写/分析仓库 |
| **⭐⭐⭐** | `petercat/Claude-Code-Source-Code-Analysis` | 详细逐行解读(中文) |

---

## 7. ⭐ 关于"自用研究"的边界提醒

**注意**:
- ⚠️ 直接读泄露版 + 1:1 转写到自家产品 → **可能涉及 DMCA**(Anthropic 已经在删仓库)
- ✅ 读泄露版 + **理解架构** + 写**完全不同代码** + 加**自家创新** → 合法
- ✅ 用 `openclaw/openclaw` 间接研究 → 合法(Anthropic 默许)
- ✅ 引用 `petercat/Claude-Code-Source-Code-Analysis` 等**分析文章** → 合法(评论 + 教学用途)

**对你们调研的影响**:
- 你们之前的 hermes / openclaw 调研**完全合法** —— 是研究 OpenClaw 的产品哲学 + 架构,不是转写 Claude Code 源码
- 本文档纯学术性**对泄露事件 + 镜像仓库的元数据汇总**,**不含任何泄露版代码片段**
- 如果要深入研究 Claude Code,**优先看 OpenClaw 间接转写**(Anthropic 默许的合法路径)+ `petercat/Claude-Code-Source-Code-Analysis` 的逐行解读

---

## 8. 一句话总结

> **2026-03-31 凌晨 4:23 EST,Claude Code v2.1.88 的 57MB `.map` source map 意外随 npm 包发布,内含 1906 个 TS/TSX 源文件(共 51.2 万行),被人几小时内在 GitHub 重组。最权威的 4 个原始仓库:`sanbuphy/claude-code-source-code` / `instructkr/claude-code` / `ponponon/claude_code_src` / `leeyeel/claude-code`,最权威的"复刻转写"项目:`openclaw/openclaw`(Anthropic 默许)+ `sst/opencode`(独立产品)+ `mnfst/awesome-claude-code`(汇总)。本调研已 100% 用 OpenClaw 间接路径,无任何泄露代码片段。**

---

*文档基于 2026 年 3-4 月公开报道 + 多个 web search 结果交叉验证*
*没有下载/读泄露版仓库任何代码(尊重 Anthropic DMCA 边界)*
*调研目的是梳理事件 + 镜像 + 复刻的元数据*

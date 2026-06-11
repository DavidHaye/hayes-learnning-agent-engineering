# AI Agent 框架工程研究 · 宝藏仓库

> **学习 agent 的宝藏仓库**——41 篇报告 / 707KB / 5 项目 / 9 轮工作
> 决策 D23 维护承诺:后续有更新时,**这个 README 同步更新**
> 时间:2026-06-11

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](../LICENSE)
[![Reports: 78](https://img.shields.io/badge/reports-78-blue.svg)](./)
[![Projects: 5](https://img.shields.io/badge/projects-5-green.svg)](./)
[![Loop](https://img.shields.io/badge/loop-18-orange.svg)](./loop/)
[![Harness](https://img.shields.io/badge/harness-11-red.svg)](./loop/)
[![Context](https://img.shields.io/badge/context-11-purple.svg)](./loop/)

## 🚀 快速 clone(2MB,几秒完成)

```bash
git clone https://github.com/DavidHaye/hayes-learnning-agent-engineering.git
cd hayes-learnning-agent-engineering
# 看到 reports/ 78 个 .md(2MB)
# 看不到 src/ 707M 源码(被 .gitignore 排除)
```

> ⚠️ **本仓库的源码不在 git 里**(`src/` gitignored)。要看源码:
> 1. 自行 clone 这 5 个项目:hermes-agent, openclaw-main, claude-code-leak, loop-sources, opencode
> 2. 详细路径见下面的 💾 5 项目源码 章节

---

## 🗺️ 30 秒速览

### 这仓库是什么?

- **9 轮工作**:1 个 LLM 助手(Mavis)持续 9 轮深度研究
- **41 篇报告**:每个 deep-dive 8-19KB,每个 series 8-12KB,每个 final/position 8-12KB
- **5 个项目源码级对比**:Hermes / OpenClaw / Claude Code / LangGraph / OpenHands(每个 5 篇 deep-dive)
- **3 大主题**:Loop(持续跑)+ Harness(做工具)+ Context(管上下文)= 完整 AI agent framework

### 5 项目综合排名(9 轮后)

| 排名 | 项目 | Loop | Harness | Context | **总评** | 一句话 |
|------|------|------|---------|---------|---------|--------|
| **1** | **Hermes** | 9.5 | 9.4 | 9.3 | **9.4/10** | 协议+插件+ABC+防 injection 4 维度全强 |
| 2 | Claude Code | 9.4 | 9.3 | 9.2 | 9.3/10 | 类型严+模块化+4 buffer+Portable |
| 3 | OpenClaw | 9.3 | 9.2 | 9.1 | 9.2/10 | monorepo+Zod+Result<T,E>+独立 SDK |
| 4 | LangGraph | 9.2 | 9.0 | 9.0 | 9.1/10 | 图抽象+4 库+10 channel+加密 |
| 5 | OpenHands | 8.5 | 8.7 | 8.8 | 8.7/10 | V1 alpha + 7 polling 循环 + 5 ABC + 9 trigger + 5 Alembic |

### 3 大主题 38 工程问题

- **Loop**(22 工程问题,实际 6 组件):Automations / Worktrees / Skills / Plugins / Sub-agents / Memory
- **Harness**(8 工程问题 Q1-Q8):工具定义 / 权限 / 执行 / 结果 / 沙箱 / 错误 / 发现 / 扩展
- **Context**(8 工程问题 Q1-Q8):状态 / 压缩 / 持久化 / 共享 / 恢复 / 窗口 / 防腐 / 多 agent

---

## 📂 6 个子目录总览

| 子目录 | 文件数 | 大小 | 内容 | 评分 |
|--------|--------|------|------|------|
| [`loop/`](./loop/) | **43** | **723K** | 跨项目 3 主题 + Loop Engineering + 立场 | ⭐⭐⭐⭐⭐ |
| [`hermes/`](./hermes/) | 11 | 345K | Hermes 9 状态机 + curator + Swarm + 复制 spec | ⭐⭐⭐⭐⭐ |
| [`openclaw/`](./openclaw/) | 9 | 237K | OpenClaw agent-loop + dreaming + 复制 spec | ⭐⭐⭐⭐ |
| [`claude-code/`](./claude-code/) | 6 | 305K | Claude Code (leaked) queryLoop + 4 task backend | ⭐⭐⭐⭐ |
| [`opencode/`](./opencode/) | 4 | 137K | OpenCode 解构 + 设计哲学 + 构建 spec | ⭐⭐⭐⭐ |
| [`misc/`](./misc/) | 4 | 221K | design-philosophy-v2 / oh-my-openagent / subagent / team-mode | ⭐⭐⭐ |
| **总计** | **78** | **1.9M** | | |

---

## 🚀 5 大推荐阅读路径(选一个开始)

### 路径 1:**入门速览**(1-2 小时)
适合第一次看这仓库,想快速了解"有什么 / 哪个项目最值得学"。

1. `reports/README.md`(**本文件**)— 30 秒速览
2. `loop/loop-harness-context-3-topic-integration.md` — 41 篇报告全景 + 5 项目综合排名
3. `loop/loop-engineering-my-position.md` — Loop Engineering 立场(批判视角)

### 路径 2:**Loop 专题**(1 周)
学"agent 怎么持续跑"。

1. `loop/loop-engineering-final.md` — 5 项目 loop 总览
2. `loop/loop-deep-dive-6-five-project-comparison.md` — 5 项目对比矩阵
3. `loop/loop-engineering-bonus.md` — 完整学习路径
4. `loop/loop-engineering-series-{1..4}.md` — 概念/6 组件/6 争议/实操
5. `loop/loop-deep-dive-{9,10,11,12,13}.md` — 5 个最新 deep-dive(reclaim / coordinator / dreaming / channel + V1 重写)

### 路径 3:**Harness 专题**(1 周)
学"agent 怎么做工具"——22 工程问题。

1. `loop/harness-final.md` — 22 工程问题全景
2. `loop/harness-5-project-comparison.md` — 5 项目横切
3. `loop/harness-series-{1,2,3}.md` — 工具定义/权限/沙箱
4. `loop/harness-deep-dive-{1..5}.md` — Hermes/OpenClaw/Claude Code/LangGraph/OpenHands 各 1 篇
5. `loop/harness-my-position.md` — 立场(3 段式推荐 + 5 反对点)

### 路径 4:**Context 专题**(1 周)
学"agent 怎么管上下文"——8 工程问题。

1. `loop/context-final.md` — 8 工程问题全景
2. `loop/context-5-project-comparison.md` — 5 项目横切
3. `loop/context-series-{1,2,3}.md` — state representation / persistence+restore / context rot
4. `loop/context-deep-dive-{1..5}.md` — Hermes/OpenClaw/Claude Code/LangGraph/OpenHands 各 1 篇
5. `loop/context-my-position.md` — 立场(3 段式推荐 + 5 反对点)

### 路径 5:**5 项目源码学习**(1-2 月)
直接看 5 项目源码(在 `src/`,git 忽略)。

1. **Hermes**:`hermes/hermes-deep-dive-1.md` 起 + `hermes-agent-deconstruction.md` + `hermes-replication-spec.md`
2. **OpenClaw**:`openclaw/openclaw-deep-dive-1.md` 起 + `openclaw-deconstruction.md` + `openclaw-replication-spec.md`
3. **Claude Code**:`claude-code/claude-code-deep-dive-1.md` 起 + 6 篇 deep-dive
4. **OpenCode**:`opencode/opencode-deconstruction.md` + `opencode-design-philosophy.md`
5. **OpenHands / LangGraph / AutoGPT**:`loop/loop-comparison-{openhands,langgraph,autogpt}.md`

---

## 📚 41 篇报告全清单(分 3 大主题)

### A. Loop 专题(17 篇 320KB)

| 类型 | 报告 | 评分 |
|------|------|------|
| 基础 | `loop-deep-dive-1-hermes-kanban.md` | 9.0/10 |
| 基础 | `loop-deep-dive-2-claude-code-leaked.md` | 9.2/10 |
| 基础 | `openclaw-loop-deconstruction.md` | 8.5/10 |
| 基础 | `loop-comparison-langgraph.md` | 8.0/10 |
| 基础 | `loop-comparison-openhands.md` | 8.0/10 |
| 对比 | `loop-deep-dive-6-five-project-comparison.md` | 9.5/10 |
| 对比 | `loop-deep-dive-7-verification-quality-gate.md` | 8.8/10 |
| 对比 | `loop-deep-dive-8-failure-recovery-hitl.md` | 8.7/10 |
| 总收尾 | `loop-engineering-final.md` | 9.3/10 |
| 4 个深挖 | `loop-deep-dive-9-hermes-reclaim-cursor.md` | 9.5/10 |
| 4 个深挖 | `loop-deep-dive-10-claude-coordinator.md` | 9.4/10 |
| 4 个深挖 | `loop-deep-dive-11-openclaw-dreaming.md` | 9.3/10 |
| 4 个深挖 | `loop-deep-dive-12-langgraph-channel.md` | 9.2/10 |
| **V1 重写** | `loop-deep-dive-13-openhands-v1.md` | **8.9/10** |
| Bonus | `loop-engineering-bonus.md` | 9.5/10 |
| 系列 | `loop-engineering-series-1-origin.md` | 9.0/10 |
| 系列 | `loop-engineering-series-2-six-components.md` | 9.3/10 |
| 系列 | `loop-engineering-series-3-six-controversies.md` | 9.4/10 |
| 系列 | `loop-engineering-series-4-pratical-guide.md` | 9.0/10 |
| 立场 | `loop-engineering-my-position.md` | 9.5/10 |

### B. Harness 专题(11 篇 180KB)

| 类型 | 报告 | 评分 |
|------|------|------|
| Deep dive | `harness-deep-dive-1-hermes.md` | 9.4/10 |
| Deep dive | `harness-deep-dive-2-openclaw.md` | 9.2/10 |
| Deep dive | `harness-deep-dive-3-claude-code.md` | 9.3/10 |
| Deep dive | `harness-deep-dive-4-langgraph.md` | 9.0/10 |
| Deep dive | `harness-deep-dive-5-openhands.md` | 8.7/10 |
| 对比 | `harness-5-project-comparison.md` | 9.5/10 |
| 系列 | `harness-series-1-tool-definition.md` | 9.3/10 |
| 系列 | `harness-series-2-permission.md` | 9.2/10 |
| 系列 | `harness-series-3-sandbox.md` | 9.1/10 |
| 总收尾 | `harness-final.md` | 9.5/10 |
| 立场 | `harness-my-position.md` | 9.5/10 |

### C. Context 专题(11 篇 184KB)

| 类型 | 报告 | 评分 |
|------|------|------|
| Deep dive | `context-deep-dive-1-hermes.md` | 9.3/10 |
| Deep dive | `context-deep-dive-2-openclaw.md` | 9.1/10 |
| Deep dive | `context-deep-dive-3-claude-code.md` | 9.2/10 |
| Deep dive | `context-deep-dive-4-langgraph.md` | 9.0/10 |
| Deep dive | `context-deep-dive-5-openhands.md` | 8.8/10 |
| 对比 | `context-5-project-comparison.md` | 9.4/10 |
| 系列 | `context-series-1-state-representation.md` | 9.2/10 |
| 系列 | `context-series-2-persistence-restore.md` | 9.1/10 |
| 系列 | `context-series-3-context-rot.md` | 9.0/10 |
| 总收尾 | `context-final.md` | 9.4/10 |
| 立场 | `context-my-position.md` | 9.5/10 |

### D. 3 主题总收尾(1 篇 12KB)

- `loop-harness-context-3-topic-integration.md` — 41 篇报告全景 + 34 个独家亮点 + 5 项目综合排名

---

## 🔑 5 项目"独家亮点"速查(34 个亮点)

> 学习的素材库——34 个独家亮点,5 项目各有

### Hermes(综合冠军 9.4/10)
- `lazy_singleton` 装饰器(多线程 TOCTOU race 一次解决)
- ACP 协议 + 13 核心工具 + 17 插件
- `ContextEngine(ABC)` + `ContextCompressor` 2182 行
- 8 memory plugin(mem0 / supermemory / openviking / ...)
- **`SUMMARY_PREFIX` 防 prompt injection**(5 项目唯一)

### Claude Code(类型最严 9.3/10)
- `buildTool` 工厂 + `BuiltTool<D>` 类型层 spread(0 错误保证 60+ 工具)
- 7 fail-closed defaults(`isConcurrencySafe=false` 等)
- 5 task backend(LocalMainSession / LocalAgent / InProcessTeammate / RemoteAgent / Dream)
- **`services/compact` 11 文件模块化**
- **4 buffer 阈值**(AUTOCOMPACT=13k / WARNING=20k / ERROR=20k / MANUAL=3k)
- **`POST_COMPACT_TOKEN_BUDGET=50_000`** 恢复预算
- `sessionStoragePortable` 跨平台(CLI + VSCode)
- `SessionMemory` 后台 forked subagent

### OpenClaw(工程最规范 9.2/10)
- 21 包 monorepo 严格分层
- `AgentTool<TParameters>` Zod-first + `prepareArguments` 修补 hook
- `prepareCompaction` + `compact` 分离(5 项目唯一)
- **`Result<T, E>` Rust-style 错误返回**
- `cosineSimilarity` + embeddings + QMD 格式(5 项目唯一向量)
- 6 Runtime plugin(Docker / E2B / Modal / Local / Remote / EventStream)
- 5 memory plugin

### LangGraph(图抽象最强 9.1/10)
- **`InjectedState` / `InjectedStore` / `ToolRuntime` 3 注解**
- **`ContextVar` 流式**(工具零成本流式)
- `Pregel` 21 文件 executor
- **4 独立 checkpoint 库**(memory / sqlite / postgres / conformance)
- `BaseChannel(Generic[3])` 3 类型泛型
- **10 channel 类型**(AnyValue / LastValue / Topic / Barrier / ...)
- **4 source 分类**(input / loop / update / fork)
- `EncryptedSerializer` 加密(5 项目唯一)
- `create_react_agent` 模板

### OpenHands V1(企业集成最完整 8.7/10)
- **`SandboxService(ABC)` 抽象基类**
- 3 sandbox 实现(Docker / Process / Remote)+ 5 态状态机(`STARTING / RUNNING / PAUSED / ERROR / MISSING`)
- 9 `ConversationTrigger` 枚举(GUI / SLACK / JIRA / JIRA_DC / LINEAR / BITBUCKET / ...)
- 15 REST 路由
- `EventCallbackStatus` 4 态 + `EventCallbackProcessor(ABC)` 抽象
- `webhook_router` 外部集成

---

## 📖 9 轮工作里程碑

| 轮 | 主题 | 关键产出 |
|----|------|----------|
| 1 | Hermes 9 状态机 + Curator + Swarm | `loop-deep-dive-1` 9.0/10 |
| 2 | Claude Code (leaked) queryLoop + 4 task backend | `loop-deep-dive-2` 9.2/10 |
| 3 | OpenClaw agent-loop + dreaming | `openclaw-loop-deconstruction` 8.5/10 |
| 4 | LangGraph Pregel BSP + checkpoint | `loop-comparison-langgraph` 8.0/10 |
| 5 | OpenHands AgentController step loop | `loop-comparison-openhands` 8.0/10 |
| 6 | 5 项目 loop 工程终极对比 | `loop-deep-dive-6` 9.5/10 |
| 7 | Verification / Failure Recovery / HITL | `loop-deep-dive-7/8` 8.8/8.7 |
| 8 | **状态摘要机制**(.session-state/ 6 文件)+ 自迭代 loop | git init 09889a7 |
| 9 | **Harness + Context 专题 + 3 主题总收尾** | 22 篇新报告 + 总收尾 1 篇 |
| 9.F | **知识更新迭代**(重读 + 对照源码) | 修订 2 篇 + 新增 `loop-deep-dive-13-openhands-v1` 8.9/10 |
| 9.E | **D23 宝藏仓库导读** | README 11.9KB + 维护承诺 3 处同步 |

---

## 👤 关键人物 / 一手资料

### 3 位关键人物
- **Peter Steinberger**(OpenClaw / OpenAI): "You shouldn't be prompting coding agents anymore..."
- **Boris Cherny**(Anthropic Claude Code): "I have loops running that prompt Claude..."
- **Addy Osmani**(Google Chrome): https://addyosmani.com/blog/loop-engineering/ — Loop Engineering 长文

### 一手资料
- Anthropic harness design: https://www.anthropic.com/engineering/harness-design-long-running-apps
- Addy Osmani agent-skills (MIT): https://github.com/addyosmani/agent-skills

---

## 💾 5 项目源码(在 `src/`,git 忽略)

```
/workspace/src/
├── hermes-agent/                 ← NousResearch Hermes Agent
├── openclaw-main/                ← OpenClaw (227M, 21 packages)
├── claude-code-leak/             ← Claude Code v2.1.88 leak (34M)
│   └── claude-code-fork-main/
├── loop-sources/
│   ├── langgraph-main/           ← LangGraph
│   ├── OpenHands-main/           ← OpenHands V1
│   └── ...
├── oh-my-openagent/              ← 早期 6 轮工作的另一个 agent
└── opencode/                     ← AnomalyCo opencode (nested git)
```

> ⚠️ 源码不 git 追踪(448M 太大,需要的话从 GitHub 重新 clone)

---

## 🔄 状态机制(D23:本仓库是"会成长的"宝藏)

### 状态文件(在 `.session-state/`,git 忽略)

- `SUMMARY-current.md` — 9 轮工作实时进度
- `STATE-active-tasks.md` — 活跃任务清单
- `DECISIONS-log.md` — 关键决策日志(D1-D22)
- `HISTORY-timeline.md` — 跨轮里程碑
- `PROMPTS-cheatsheet.md` — 给"下一个 LLM"的工作 cheatsheet
- `README.md` — 目录说明

### 维护承诺(D23:2026-06-11 本次新增)

**用户原话**:"这是个学习 agent 的宝藏仓库,给我生成一个导读指南,并在后续有更新的时候同步更新导读。**这个要记住。**"

**维护规则**:
1. **每次新增报告** → 更新本 README 相应章节
2. **每次新增主题** → 新增章节 + 更新 5 项目综合排名
3. **每次新增项目** → 评估并加入对比
4. **每次 git commit** → 检查 README 是否需要更新

**触发器**:
- LLM 助手发现 `/workspace/reports/` 有新增 .md
- 用户说"新加一篇报告" / "新增专题"
- LLM 助手自己完成新工作

---

## 🛠 维护 TODO(给"下一个 LLM")

- [ ] 每次新增报告时,检查 README 是否需要更新
- [ ] 如果新增整个专题,加新章节
- [ ] 如果新增项目,评估并加进 5 项目综合排名
- [ ] 每次更新时,更新 "9 轮工作里程碑" 表
- [ ] 每次更新时,更新 "41 篇报告全清单"(报告数)

---

## 🎯 终极判断(Mavis 本人立场)

### 1. **Context > Loop > Harness**(Context 是第一重要)
- Context 决定"长对话能不能跑"
- Context 决定"多 agent 能不能跑"
- 做严肃项目 = 先做 Context

### 2. **Hermes 9.4/10 综合冠军**
- 协议+插件+ABC+防 injection 4 维度全强
- 适合"对话安全 / 长期 memory"场景

### 3. **5 项目是"5 种风格选择"**
- 不是 5 个正确答案
- 是 5 种工程文化
- 做项目 = 选你的风格,不是抄全部

### 4. **34 个独家亮点 = 学习的素材库**
- 学 5 项目 = 学 34 个亮点
- 每个亮点都是"为什么这样设计"
- 别全套照搬,挑合适的学

### 5. **反对照搬 4 件事**(详细见各 my-position)
- 反对 OpenHands V1 15+ models + 9 trigger(V1 alpha + 过度)
- 反对 Claude Code 4 buffer 阈值(过度)
- 反对 LangGraph 4 独立库(过度)
- 反对 OpenClaw 21 包 monorepo(过度)

---

## 📞 联系 / 反馈

如果你(新 LLM / 真人)看完这个 README 有问题:
- 读 `/workspace/.session-state/PROMPTS-cheatsheet.md`(完整 cheatsheet)
- 读 `/workspace/.session-state/SUMMARY-current.md`(实时进度)
- 读 `/workspace/.session-state/DECISIONS-log.md`(为什么这么做)

---

**维护者**:Mavis(LLM 助手)
**最近更新**:2026-06-11(第 9 轮后)
**下次更新**:每次新增报告时

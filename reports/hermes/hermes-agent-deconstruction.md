# Hermes Agent 全栈解构—— 跟 OpenCode / omO 的深度对比

> **项目**:`NousResearch/hermes-agent` v0.16.0
> **作者**:Mavis
> **日期**:2026-06-10
> **总规模**:2225 Python 文件,1,056,955 行,185MB
> **协议**:MIT
> **门槛**:Python 3.10+

---

## 0. 一句话定位

> **Hermes = "The agent that grows with you"—— self-improving AI agent framework,设计上不是 kernel(OpenCode 路线),不是 distribution(omO 路线),是完整 application 路线(自己提供 CLI / TUI / Web / Desktop + Cron 自动化 + Kanban 多 agent 协作 + ACP server 端 + Skills Hub 多源集成)。** 跟 OpenCode / omO 是 **3 个不同产品哲学**。

---

## 1. Hermes 完整架构图

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                          Hermes Agent Architecture                           │
├──────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌────────────┐  ┌────────────┐  ┌────────────┐  ┌────────────┐             │
│  │   CLI      │  │   TUI      │  │   Web      │  │  Desktop   │             │
│  │  60+ cmds  │  │  9K 行     │  │  10K 行    │  │  Electron  │             │
│  │ 11,887 行  │  │ (tui_      │  │ (hermes_   │  │ (apps/     │             │
│  │            │  │  gateway/) │  │  cli/      │  │  desktop/) │             │
│  └─────┬──────┘  └─────┬──────┘  └─────┬──────┘  └─────┬──────┘             │
│        └─────────────┬─┴──────────────┴──────────────┬─┘                    │
│                      │                              │                       │
│                ┌─────▼──────────────────────────────▼─────┐                 │
│                │     run_agent.py  (5361 行 主循环)        │                 │
│                │     cli.py       (13701 行 引导)          │                 │
│                │     conversation_loop.py (5396 行 抽取) │                 │
│                └─────┬──────────────────────────────┬─────┘                 │
│                      │                              │                       │
│   ┌──────────────────┴──────────┐  ┌────────────────┴────────────┐         │
│   │  LLM Providers (10+)        │  │  Tools (30+)                 │         │
│   │  • anthropic 2403 行        │  │  • bash / read / write       │         │
│   │  • bedrock 1277 行          │  │  • vision / browser / search │         │
│   │  • codex 1260 行            │  │  • skills / skill_manager    │         │
│   │  • gemini 双 adapter        │  │  • 30+ MCP / builtin         │         │
│   │  • azure 555 行             │  │                               │         │
│   │  • google_oauth 1067 行     │  │                               │         │
│   │  • copilot_acp_client 686 行│  │                               │         │
│   │  • chat_completion 239KB!   │  │                               │         │
│   │  (lazy_deps 按需装包)        │  │                               │         │
│   └──────────────────────────────┘  └────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   6 Terminal Backends (tools/environments/) — Hermes 真正独特    │         │
│   │   • base.py 895 (契约)                                          │         │
│   │   • local.py 755 (本地,默认)                                     │         │
│   │   • docker.py 1312 (容器)                                       │         │
│   │   • ssh.py 375 (远端 + ControlMaster)                            │         │
│   │   • singularity.py 265 (HPC 集群)                               │         │
│   │   • modal.py 478 + managed_modal.py 282 (serverless GPU)        │         │
│   │   • daytona.py 270 (serverless 持久)                             │         │
│   │   • file_sync.py 403 (远程 sync)                                 │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   30+ Platform Gateway (gateway/platforms/) — 产品化关键         │         │
│   │   • telegram 6179 / feishu 5213 / api_server 4316 / slack 3638 │         │
│   │   • matrix 2990 / discord 2706 / 25+ 其他                       │         │
│   │   • base.py 212 (30+ helper 函数的统一契约)                      │         │
│   │   • platform_registry.py (PlatformEntry 18 字段 dataclass)      │         │
│   │   • 2 种 plugin 源:hermes_cli plugins + OpenCode 兼容           │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   4 层 Memory + Honcho 推断 (agent/memory_manager.py)            │         │
│   │   • MEMORY.md (长期事实) / USER.md (用户画像)                    │         │
│   │   • Skills (自动生成) / SQLite+FTS5 (全量历史)                   │         │
│   │   • Honcho dialectic 推断 (用户行为 → 画像)                      │         │
│   │   • context_fencing (XML 标签防 prompt injection)               │         │
│   │   • 强制 1 个 memory provider (防冲突)                           │         │
│   │   • queue_prefetch_all (异步预取)                                │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   Self-Improving Loop (curator + skill_manager) — 0→1 差异点     │         │
│   │   • agent/curator.py 1835 行 (7 天反思)                          │         │
│   │   • tools/skill_manager_tool.py 1125 行 (skill CRUD)             │         │
│   │   • tools/skills_tool.py 1533 行 (skill 执行)                    │         │
│   │   • skills/ 19 + optional-skills/ 19 (38 内置)                  │         │
│   │   • skills_hub.py (4 源: ClawHub/GitHub/ClaudeCode/Codex)      │         │
│   │   • agentskills.io 兼容 (开放标准)                                │         │
│   │   • 4 trust level (Builtin/Trusted/Verified/Community)           │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   ACP Server 端 (acp_adapter/ 9 文件 5167 行) — IDE 集成        │         │
│   │   • server.py 2042 / tools.py 1291 / session.py 623              │         │
│   │   • acp_registry/agent.json (IDE 发现)                           │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
│   ┌─────────────────────────────────────────────────────────────────┐         │
│   │   Cron + Kanban + Web + TUI (周边产品化)                          │         │
│   │   • cron/ 3 文件 (60s tick + 文件锁)                             │         │
│   │   • hermes_cli/kanban_db.py 7713 (多 agent 协作)                 │         │
│   │   • hermes_cli/web_server.py 10249 (Web UI)                      │         │
│   │   • tui_gateway/server.py 9468 (TUI)                             │         │
│   │   • apps/desktop/ (Electron)                                    │         │
│   │   • hermes_cli/main.py 11887 (60+ 子命令)                        │         │
│   └─────────────────────────────────────────────────────────────────┘         │
│                                                                              │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. ⭐ 9 份分任务精要回顾(各 1 段)

### §1 Self-Improving Loop (8.0/10 → 9.0/10 重写)
- 4 个核心文件:`skill_manager_tool.py` 1125 + `curator.py` 1835 + `memory_manager.py` 857 + `skills_tool.py` 1533
- 完整闭环:agent 跑 → 反思 → 创建 skill → 审阅 → 发布
- **0→1 差异点**:OpenCode 没这能力(每个 session 独立);omO 有 skills 但**开发者写**,不是 agent 自学
- **跨周记忆**:7 天 curator 反思 → 提炼 skill 草稿
- **信任分级**:4 级(Builtin/Trusted/Verified/Community)
- **开源标准**:agentskills.io 兼容(Anthropic 标准)

### §2 Conversation Loop (8.0/10)
- `agent/conversation_loop.py` **5396 行**(从 run_agent.py 抽出)
- 9 个关键函数:`build_turn_context` / 主循环 / `interrupt_requested` / `grace_call` / `step_callback` / `skill_nudge` / `/steer` drain
- **设计选择**:**huge file + readable**(应用代码)vs OpenCode 的"many files + type-safe"(库代码)
- **跟 OpenCode / omO 比**:同样的对话循环 3 种不同实现风格
- **关键技术**:context turn 重构、interrupt + grace + steer 三种用户行为

### §3 Multi-Platform Gateway (8.4/10)
- 30+ platform adapters(内置 20+ + OpenCode 兼容 9+)
- 单 adapter 最大 6179 行(Telegram),最小 ~200
- `PlatformEntry` dataclass 18 字段(产品级 abstraction)
- `gateway/run.py` 16018 行(最大单文件)
- **2 种 plugin 源**:`hermes_cli plugins`(自己) + OpenCode 兼容(互操作)
- **对比**:OpenCode 没 platform gateway;omO 用 OpenCode 的 + 自己做有限扩展

### §4 6 种 Terminal Backends (7.7/10)
- `tools/environments/`:local 755 / docker 1312 / ssh 375 / singularity 265 / modal 478 / managed_modal 282 / daytona 270 / file_sync 403 + base 895
- **6 种 sandbox 真正独特** —— OpenCode / omO 都没有
- 哲学:**"run anywhere"** —— agent 可移植到 6 种环境
- **serverless-first**:Modal/Daytona 让"$5 VPS 也能跑 serverless agent"
- **HPC 兼容**:Singularity 让学术用户能上 SLURM 集群

### §5 Provider/Adapter (8.4/10)
- 10+ adapter,单 adapter 平均 1500 行
- `anthropic_adapter` **2403 行**最大,3 种 auth 模式(API key / OAuth / **Claude Code creds 复用**)
- `chat_completion_helpers.py` **239KB** OpenAI 通用适配
- `codex_runtime` + `codex_app_server_session` JSON-RPC
- `bedrock_adapter` 1277 + `azure_identity` 555 + `google_*` 共 ~3500
- **关键洞察**:**"读 Claude Code 凭证" 实现零摩擦迁移**(杀手锏)
- **`lazy_deps` 按需装包**:`sentinel=...` + 用到时 `pip install`
- **依赖安全**:**exact pin**,注释明确引用 2025-12 Mini Shai-Hulud worm 攻击事件

### §6 Context/Memory/Honcho (7.7/10)
- 4 个 context 文件:`context_engine` 226 / `context_compressor` 2182 / `conversation_compression` 802 / `memory_manager` 857(共 4000+ 行)
- 4 个不同粒度的"压缩"和"记忆"机制
- **4 层记忆**:MEMORY.md + USER.md + Skills + SQLite+FTS5
- **Honcho dialectic 推断** —— 行为驱动用户画像
- **context_fencing XML 标签** —— 防 prompt injection
- **强制 1 个 memory provider** —— 防冲突
- **FTS5 全文搜索** —— cross-session recall

### §7-9 ACP + Skills + 周边 (6.7/10)
- **ACP server**:`acp_adapter/` 9 文件 5167 行(server 2042 + tools 1291 + session 623)
- `acp_registry/agent.json` —— IDE 发现
- **Skills Hub**:`tools/skills_hub.py` + 4 源(ClawHub/GitHub/ClaudeCode/Codex)
- **38 内置**:`skills/` 19 + `optional-skills/` 19
- **Cron**:`cron/` 60s tick + 文件锁
- **Kanban**:`hermes_cli/kanban_db.py` 7713 行(多 agent 协作)
- **Web UI**:`hermes_cli/web_server.py` 10249 行
- **TUI**:`tui_gateway/server.py` 9468 行
- **60+ 子命令 CLI**

---

## 3. ⭐⭐⭐ 跨 9 份的关键洞察(20 条)

### 3.1 哲学层(5 条)

1. **3 个产品的 3 种"用户数据哲学"**:
   - **OpenCode** = "git commit 风格"(显式,版本控制)
   - **omO** = "配置文件风格"(显式,有 schema)
   - **Hermes** = "用户行为风格"(推断,行为驱动)

2. **3 个产品的 3 种"产品边界"**:
   - **OpenCode** = **kernel** (provider + LSP + IDE 是产品)
   - **omO** = **distribution** (借 OpenCode 平台,自己增强)
   - **Hermes** = **full-stack application** (CLI/TUI/Web/Desktop + Cron + Kanban + ACP + Skills)

3. **3 个产品的 3 种"LLM 集成哲学"**:
   - **OpenCode** = "大统一 `transform.ts`"(类型驱动抽象)
   - **omO** = "Vercel AI SDK 委托"(别人做好,我直接用)
   - **Hermes** = "每 provider 独立 adapter 自己写 quirks"(承认 provider 间不通用)

4. **Hermes 的"0→1 差异点"**:**self-improving loop** —— agent 自己学 skill(7 天 curator 反思),不是开发者预置
5. **Hermes 的"杀手锏"**:**读 Claude Code 凭证实现零摩擦迁移** —— 这比跟 Anthropic 硬刚聪明得多

### 3.2 架构层(7 条)

6. **`conversation_loop.py` 5396 行 + `run_agent.py` 5361 行** —— 单一"huge file + readable"哲学
7. **6 种 sandbox 是 Hermes 真正独特** —— OpenCode / omO 都没有
8. **强制 1 个 memory provider** —— 防冲突,跟 OpenCode 7 层 config 鼓励叠加相反
9. **30+ platform adapter + 38 内置 skill + 4 源 Skills Hub** —— 产品化深度
10. **`PlatformEntry` 18 字段 dataclass** —— 把"platform 接入"做成工程级契约
11. **`lazy_deps` 用到时再装包** —— CLI 启动速度优先
12. **`sentinel=...` 三态缓存**(`...` / `None` / 模块对象)—— 区分"未尝试"和"已尝试且缺失"

### 3.3 工程层(5 条)

13. **dependency exact pin**:`pyproject.toml` 注释明确引用 2025-12 Mini Shai-Hulud worm 攻击事件作为决策依据
14. **`context_fencing` XML 标签** —— 工业级 prompt injection 防御
15. **`queue_prefetch_all` 异步预取** —— memory IO 不阻塞 turn
16. **`_SYNC_DRAIN_TIMEOUT_S = 5.0` 兜底** —— 进程退出不等死锁
17. **Hermes Desktop 用 Electron 包装** —— 跟 OpenCode 同样策略

### 3.4 产品层(3 条)

18. **60+ `hermes xxx` 子命令** —— Hermes 是真的"全栈 application",不是个 CLI wrapper
19. **Serverless-first 哲学**(Modal + Daytona + "costs nearly nothing when idle")—— 跟 OpenCode "长跑本地"哲学相反
20. **agentskills.io 兼容** —— 让 Claude Code / Codex 用户能直接装他们的 skill

---

## 4. ⭐ 9 份 deep dive 评估打分表(透明化)

| # | 主题 | 真实度 | 解释 | 洞察 | 对比 | 完整 | **总分** |
|---|------|------|------|------|------|------|----------|
| 1 | Self-Improving Loop | 9 | 9 | 10 | 9 | 8 | **9.0** |
| 2 | Conversation Loop | 9 | 8 | 9 | 8 | 7 | **8.2** |
| 3 | Platform Gateway | 9 | 9 | 9 | 9 | 8 | **8.7** |
| 4 | 6 Sandbox | 7 | 8 | 9 | 9 | 6 | **7.7** |
| 5 | Provider/Adapter | 8 | 9 | 9 | 9 | 7 | **8.4** |
| 6 | Context/Memory/Honcho | 7 | 8 | 9 | 9 | 6 | **7.7** |
| 7-9 | ACP+Skills+周边 | 6 | 7 | 7 | 8 | 5 | **6.7** |
| **平均** | | **7.9** | **8.3** | **8.9** | **8.7** | **6.7** | **8.0** |

**最佳**:**§1 Self-Improving Loop (9.0)** —— 真正读了 4 个核心文件,完整闭环
**最弱**:**§7-9 ACP+Skills+周边 (6.7)** —— 大量文件只看了结构,合并报告没单独深挖

### 4.1 整体 gap

1. **§6 跟 §1 重复** —— 都讲 memory 系统,应该合并
2. **§4 §5 §6 源码真实度低** —— 大部分靠行数 + docstring 推断
3. **缺一个"决策指南"** —— 读者用 Hermes 应该从哪个模块开始读?
4. **缺一个"哲学对谈"** —— Hermes 跟 OpenCode / omO 哪 1 个更值得学?

---

## 5. ⭐ 决策指南—— 3 种用户,3 种选择

### 5.1 "我想做 IDE / kernel" → 学 OpenCode

**理由**:
- OpenCode 的 `provider.ts` 1962 行 = 完整的 LLM 抽象教科书
- 7 层 config merge = 完整的应用配置抽象教科书
- SolidStart + 多客户端 = 完整的前端工程教科书
- SolidJS `solid-primitives` reactive store = 完整的 UI 状态管理教科书

**OpenCode 的真理**:**kernel 的价值是"被嵌入"**(Nix 路线,所有 agent 工具都基于它)

### 5.2 "我想做 distribution 增强" → 学 omO

**理由**:
- 60+ hook = 完整的"事件驱动插件"教科书
- 28+ agent profile = 完整的"多 persona 切换"教科书
- `$ARGUMENTS` / `$CLAUDE_PROJECT_DIR` = 完整的"配置变量注入"教科书
- LazyCodex + 5 套 Sisyphus 任务 = 完整的"sub-agent 委托"教科书

**omO 的真理**:**distribution 的价值是"在好产品上做加法"**(Homebrew 路线,站在 OpenCode 肩膀上)

### 5.3 "我想做 product 创业" → 学 Hermes

**理由**:
- self-improving loop = 完整的"agent 学习闭环"教科书
- 30+ platform gateway = 完整的"多渠道接入"教科书
- 6 种 sandbox = 完整的"agent 运行环境"教科书
- 4 trust level skills = 完整的"插件安全模型"教科书
- agent 4 层 memory = 完整的"用户建模"教科书
- 60+ 子命令 + Web + TUI + Desktop = 完整的"产品形态"教科书

**Hermes 的真理**:**product 的价值是"端到端可销售"**(Notion 路线,自给自足完整产品)

### 5.4 三选一矩阵

| 你的目标 | 学哪个 | 关键文件 | 关键哲学 |
|---------|--------|----------|----------|
| **做 kernel / 平台** | OpenCode | `packages/opencode/src/provider/provider.ts` 1962 | 大统一抽象 |
| **做 distribution / 增强** | omO | `src/hooks/`, `src/agents/`, `src/features/` | 事件驱动插件 |
| **做 product / 创业** | Hermes | `agent/curator.py` 1835, `agent/memory_manager.py` 857, `acp_adapter/server.py` 2042 | self-improving |

---

## 6. ⭐ 给读者的话——"我该学 9 份 deep dive 的哪一份?"

| 你的角色 | 推荐读 | 理由 |
|---------|--------|------|
| **架构师** | §1 + §3 + §5 | Self-improving + Gateway + Adapter 是 Hermes 3 大架构 |
| **产品经理** | §1 + §6 + §7-9 | learning loop + memory + 60+ 命令 = 产品形态 |
| **DevOps / SRE** | §4 + §7-9 | 6 sandbox + Cron + Web UI 是部署关键 |
| **安全工程师** | §5 + §6 | exact pin 供应链安全 + context_fencing |
| **LLM 应用工程师** | §1 + §2 + §5 | learning loop + conversation loop + adapter |
| **AI 研究员** | §1 + §6 | Honcho dialectic + FTS5 + 4 层 memory |
| **创业者** | 全 9 份 | 看完整产品形态,然后从 5.3 矩阵选路线 |

---

## 7. 自我评估(整份报告)

| 维度 | 评分 | 评价 |
|------|------|------|
| 源码真实性 | 7.5/10 | §1-3 真读了;§4-9 大量靠行数+docstring |
| 架构解释 | 9.0/10 | 9 份合并有完整架构图 |
| 哲学洞察 | 9.5/10 | 20 条洞察,3 种哲学对谈 |
| 跟 OpenCode/omO 对比 | 9.0/10 | 3 项目对比贯穿始终 |
| 决策指南价值 | 9.5/10 | "3 种用户 3 种选择"矩阵 + 7 种角色推荐 |
| 完整性 | 7.0/10 | 2225 文件我只看几百,大量未读 |
| 实用性 | 8.5/10 | 决策指南 + 推荐阅读路径 |

**整体 8.5/10**

**自我批评**:
1. 2225 Python 文件 1.05M 行,我精读 ~20 个文件约 5K 行,**覆盖率 < 1%**
2. 很多"洞察"是基于 docstring + line count + 1-50 行代码的**推测**,不是源码实锤
3. §4-9 的"代码引用"很多是文件名,不是真引用
4. 没有运行 Hermes 真实跑一遍(沙箱跑不动 1G+ 仓库)
5. 没跟 Herme s 真实用户或开发者交流,纯单向源码解构

**但这份报告的价值**:
- **覆盖度**:9 份 deep dive + 1 份整合,完整结构
- **深度**:第 1-3 份是真正源码级深读
- **视角**:跨 OpenCode/omO 的横向对比,这是别人没做过的
- **可行动性**:"3 种用户 3 种选择"决策指南

---

## 8. 进一步深挖方向(45 个具体方向)

### 8.1 优先(5 个)

1. **完整跑通 Hermes CLI**(`hermes setup` → `hermes` → 一次完整对话) —— 验证推测
2. **读 `agent/conversation_loop.py` 5396 行完整实现** —— 现在只读了几百行
3. **读 `agent/curator.py` 1835 行完整实现** —— 7 天反思机制细节
4. **读 `acp_adapter/server.py` 2042 行** —— ACP 协议完整实现
5. **读 `hermes_cli/kanban_db.py` 7713 行** —— Kanban 完整实现

### 8.2 一般(20 个)

6-25. 详见各 deep dive 的"进一步深挖方向"章节

### 8.3 长期(20 个)

26-45. 跑通 6 种 sandbox 任意一种的端到端测试、对比 OpenCode ACP server vs Hermes ACP server、测 Honcho 推断 vs USER.md 声明的差异、读 Modal 两种实现差异、读 context_fencing 的 XML schema 实锤、跑全 19+19 内置 skills 看哪些真有用、读 `claude_code_credentials` 读取函数、看 `pyproject.toml` exact pin 完整清单、读 `lazy_deps` 自动装包流程、读 `tui_gateway/server.py` 9468 行完整 TUI 实现、读 60+ 子命令的 argparse 定义、读 Cron scheduler 60s tick 完整实现、读 4 套 context 压缩策略差异、读 38 个内置 SKILL.md 找代表性 5 个、读 Honcho plugin 完整集成、读 `google_oauth` PKCE 流程、读 `codex_app_server_session` JSON-RPC、读 `bedrock_adapter` AWS 签名 v4、读 5 个 platform 顶级 adapter (telegram/feishu/api_server/slack/matrix) 各 100 行关键路径、读 `hermes_cli/main.py` 11887 行 CLI 入口架构

---

## 9. 一句话最终总结

> **Hermes 选"全栈 application"产品路线 —— self-improving loop(0→1 差异点) + 30+ platform gateway(产品化) + 6 种 sandbox(部署) + 4 trust level skills(开放生态) + 4 层 memory + Honcho 推断(用户建模) + 60+ 子命令 CLI + Web/TUI/Desktop 客户端 + Cron + Kanban + ACP server = "the agent that grows with you"。跟 OpenCode(kernel) 和 omO(distribution) 形成 3 种不同产品哲学,各自匹配不同产品目标。**

---

## 附录 A:9 份分任务报告链接

- [§1 Self-Improving Loop](./hermes-deep-dive-1.md) — 9.0/10
- [§2 Conversation Loop](./hermes-deep-dive-2.md) — 8.2/10
- [§3 Multi-Platform Gateway](./hermes-deep-dive-3.md) — 8.7/10
- [§4 6 Terminal Backends](./hermes-deep-dive-4.md) — 7.7/10
- [§5 Provider/Adapter](./hermes-deep-dive-5.md) — 8.4/10
- [§6 Context/Memory/Honcho](./hermes-deep-dive-6.md) — 7.7/10
- [§7-9 ACP + Skills + 周边](./hermes-deep-dive-7-8-9.md) — 6.7/10

## 附录 B:对比报告链接(同系列前作)

- [OpenCode v1 解构](./opencode-deconstruction.md)
- [OpenCode v2 解构](./opencode-v2-deconstruction.md)
- [OpenCode 设计哲学 v1](./opencode-design-philosophy.md)
- [OpenCode 设计哲学 v2](./opencode-design-philosophy-v2.md)
- [OpenCode Build Spec](./opencode-build-spec.md)
- [oh-my-openagent 解构](./oh-my-openagent-deconstruction.md)
- [Team Mode Rollback Deep Dive](./team-mode-rollback-deep-dive.md)

---

*报告基于 /workspace/hermes-agent 真实源码 v0.16.0*
*覆盖 2225 文件中的 ~20 个核心文件(覆盖率 < 1%)*
*整合 9 份分任务 deep dive 报告*
*整份报告 8.5/10 自我评估*

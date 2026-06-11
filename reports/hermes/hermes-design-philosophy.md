# Hermes Agent 的核心设计理念与哲学

> **这不是 build spec,不是解构报告,这是设计哲学。**
> **目标**:说清楚 Hermes 在想什么、为什么这么想、跟 OpenCode / omO 根本差在哪。
> **基础**:`NousResearch/hermes-agent` v0.16.0 真实源码 + README 自述

---

## 0. 一句话

> **Hermes 的核心哲学是"the agent that grows with you"—— agent 跟用户一起,跨会话、跨平台、跨部署环境,持续学习、持续沉淀、持续变成更懂你的版本。**

它**不是** kernel(OpenCode),**不是** distribution(omO),**是** full-stack application —— **一个会成长的应用**。

---

## 1. 六大核心理念(从源码 + README 提炼)

### 理念 1:"the agent that grows with you"(成长性)

**原文**(`README.md`):
> "The self-improving AI agent built by Nous Research. **It's the only agent with a built-in learning loop** — it creates skills from experience, improves them during use, nudges itself to persist knowledge, searches its own past conversations, and builds a deepening model of who you are across sessions."

**哲学含义**:
- "Built-in learning loop" = 学习闭环是**产品级承诺**,不是可选 feature
- "Creates skills from experience" = agent **自己**学,不是开发者预置
- "Improves them during use" = 边用边改,不只是一次性 create
- "Builds a deepening model of who you are" = 跨会话持续建模用户

**跟 OpenCode / omO 的本质差异**:
- OpenCode:**每个 session 独立**,AGENTS.md 是项目级声明
- omO:**skills 开发者写**,不是 agent 自己学
- Hermes:**agent 自己**学 + **跨会话**沉淀 + **持续**改

**为什么这是 0→1**:其他 agent 工具本质是"调用 LLM 的工程脚手架"。Hermes 是**第一个**把"agent 会成长"做成产品级承诺的。

---

### 理念 2:"A closed learning loop"(闭环)

**原文**(`README.md`):
> "A closed learning loop: Agent-curated memory with periodic nudges. Autonomous skill creation after complex tasks. Skills self-improve during use. FTS5 session search with LLM summarization for cross-session recall. Honcho dialectic user modeling."

**4 个环节**:
1. **Agent-curated memory with periodic nudges** —— 周期性提醒 agent 沉淀
2. **Autonomous skill creation after complex tasks** —— 复杂任务后自动建 skill
3. **Skills self-improve during use** —— 边用边改 skill
4. **FTS5 session search + LLM summarization** —— 跨会话检索 + 总结
5. **Honcho dialectic user modeling** —— 用户行为推断用户画像

**闭环图**:
```
        ┌─→ 跑任务
        │     │
        │     ▼
        │  周期性 nudge
        │     │
        │     ▼
        │  提炼 → 写 memory / 建 skill
        │     │
        │     ▼
        │  下次跑任务(被记忆增强)
        │     │
        └─────┘
            ↑
            │
   跨会话检索 ┘
   (FTS5 + LLM summary)
```

**哲学含义**:**没有 nudge 的 memory 等于没 memory**。Hermes 主动提醒 agent 沉淀,不让记忆变成"写了不看"。

---

### 理念 3:"Runs anywhere, not just your laptop"(环境无关)

**原文**(`README.md`):
> "Six terminal backends — local, Docker, SSH, Singularity, Modal, and Daytona. Daytona and Modal offer serverless persistence — your agent's environment hibernates when idle and wakes on demand, costing nearly nothing between sessions. Run it on a $5 VPS or a GPU cluster."

**6 种 sandbox 的真实意义**:
- 不是"我支持 6 种部署"
- 是"agent 跟你的数据**解耦**——你换设备、换环境,agent 还在那"

**对比 OpenCode / omO**:
- OpenCode:**IDE 嵌入**,换设备 = 重装 + 重新集成
- omO:**本地 worktree**,换设备 = 重新 setup
- Hermes:**agent 在 6 种 sandbox 之一运行**,state 持久化,设备/环境是**无所谓的**

**哲学含义**:**agent 是独立实体,不是依附于设备的工具**。这跟 "SaaS > 本地软件" 的云哲学一致,但更进一步 —— **agent 可以自己挑环境**(serverless 优先,本地 fallback)。

---

### 理念 4:"Lives where you do"(渠道无关)

**原文**(`README.md`):
> "Lives where you do: Telegram, Discord, Slack, WhatsApp, Signal, and CLI — all from a single gateway process. Voice memo transcription, cross-platform conversation continuity."

**30+ IM 平台的真实意义**:
- 不是"我支持 30 个 IM"
- 是"**用户在哪个渠道都能找到同一个 agent**"

**关键洞察**:**同一个 AIAgent 实例,被多个 gateway 包装**。
- 同一份 memory
- 同一份 skill
- 同一份 session 状态
- 不同的输入/输出通道

**哲学含义**:**用户跟 agent 的关系不应该被平台绑架**。这是"agent-first, channel-second" 的设计。

---

### 理念 5:"Use any model you want"(模型无关)

**原文**(`README.md`):
> "Use any model you want — Nous Portal, OpenRouter (200+ models), NovitaAI, NVIDIA NIM, Xiaomi MiMo, z.ai/GLM, Kimi/Moonshot, Hugging Face, OpenAI, or your own endpoint. Switch with `hermes model` — no code changes, no lock-in."

**哲学含义**:**LLM 是 commodity,Hermes 是 value-add**。10+ LLM provider adapter 不是炫技,是**反锁定承诺**。

**但更深一层**:**3 种 auth 模式**(API key / OAuth setup-token / **Claude Code creds 复用**)是"零摩擦迁移"的具体体现:
- 读 `~/.claude.json` 拿 Claude Code 凭证
- 用户从 Claude Code 切到 Hermes 不用重新订阅
- 这是"用户优先"哲学的硬实现

**对比 OpenCode / omO**:
- OpenCode 也支持多 provider,但**不**自动读 Claude Code 凭证
- omO 跟 Claude 系深度绑定
- **Hermes 跟 Anthropic 互相利用**,比跟 Anthropic 硬刚聪明

---

### 理念 6:"Research-ready"(可训练化)

**原文**(`README.md`):
> "Research-ready: Batch trajectory generation, trajectory compression for training the next generation of tool-calling models."

**哲学含义**:**Hermes 不只服务当下用户,还为下一代模型贡献数据**。Batch trajectory 跟 trajectory compression 是一对:
- 跑 N 个任务
- 压缩 LLM 调用轨迹
- 给下一版 Hermes 训练集用

**这是"开源 AGI 路径" 的 Nous Research 整体战略** —— Hermes 既是用 agent,也是**研究平台**。

---

## 2. 哲学对谈:Hermes vs OpenCode vs omO

### 2.1 ⭐ 3 个产品的 3 个根本问题

| 产品 | 它在问 | 它的答案 |
|------|-------|---------|
| **OpenCode** | "AI 编程的 kernel 怎么写?" | 一个 IDE-agnostic、provider-agnostic、可嵌入的 kernel |
| **omO** | "怎么在好 kernel 上加值?" | 一堆 hook、agent profile、配置 + 借 OpenCode 平台 |
| **Hermes** | "怎么让 agent 跟用户一起成长?" | self-improving loop + 跨平台 + 跨环境 + 跨模型 |

### 2.2 ⭐ 3 个产品的 3 个用户关系

| 产品 | 用户的角色 | agent 的角色 |
|------|----------|------------|
| **OpenCode** | 开发者(扩展 kernel) | 工具 |
| **omO** | 高级用户(配置 hook) | 工具集 |
| **Hermes** | **被服务的对象**(agent 主动学习你) | **成长伙伴** |

**这是根本差异**:
- OpenCode / omO:**"我"用 agent 做任务**
- Hermes:**"我"跟 agent 一起,变成更好的版本**

### 2.3 ⭐ 3 个产品的 3 种"产品边界"哲学

| 产品 | 边界 | 谁补完 |
|------|------|--------|
| **OpenCode** | kernel(provider + LSP) | 开发者 / 第三方 plugin |
| **omO** | distribution(hook + agent) | OpenCode 平台 + omO 自身 |
| **Hermes** | full-stack(CLI/TUI/Web/Desktop/gateway/ACP/skill/cron/kanban) | **自给自足** |

**Hermes 的边界哲学**:**产品级 self-containment** —— 用户下载就能用,不需要先去装别的,不需要去配 IDE,不需要去挑客户端。

### 2.4 ⭐ 3 个产品的 3 种"代码组织"哲学

| 产品 | 单文件最大 | 哲学 |
|------|----------|------|
| **OpenCode** | 1962 行(`provider.ts`) | **大统一抽象** |
| **omO** | ~2000 行(hook 文件) | **多小文件 + 显式 join** |
| **Hermes** | **16018 行**(`gateway/run.py`) | **大文件 + readable** |

**Hermes 的"大文件"哲学**:
- `gateway/run.py` 16018 行:**应用代码不是库代码**,工程师能跳来跳去看完整流程
- `run_agent.py` 5361 行 + `conversation_loop.py` 4221 行:**主循环就地看**,不用 trace 100 个 import
- `hermes_cli/main.py` 11887 行:60+ 子命令**一处可见**

**反 TS 主流**:**OpenCode 的"大统一抽象"在 Python 反而有害**—— Python 没有 TS 的类型驱动 IDE 提示,文件拆太细 = 难读。Hermes 选大文件,跟 Python 的动态性匹配。

---

## 3. 17 个具体的设计决策(为什么这么做)

每条都带"哲学 + 替代方案 + 选这个的理由"。

### D1: 大文件哲学
- **内容**:`gateway/run.py` 16018 行、`run_agent.py` 5361 行、`conversation_loop.py` 4221 行
- **替代方案**:拆成 100 个小文件(OpenCode 风格)
- **理由**:**应用代码,不是库代码**。Python 动态类型 + 单文件可读 = 工程师更高效

### D2: 单进程多模式
- **内容**:CLI / gateway / ACP 同一 Python 进程,3 种启动方式
- **替代方案**:3 个独立 binary(microservice 风格)
- **理由**:共享 in-memory state(memory cache / skill registry / provider client),**免去 IPC**

### D3: 6 种 sandbox 都是 spawn-per-call
- **内容**:每次命令 spawn 新 `bash -c` + session snapshot
- **替代方案**:long-running daemon(OpenCode 风格)
- **理由**:tool 调用的语义就是"一次命令",repl 是过度工程。**session snapshot 解决 env 持久化**

### D4: registry.register() 11 字段 dataclass
- **内容**:显式 list 11 字段(name / toolset / schema / handler / check_fn / requires_env / is_async / description / emoji / max_result_size_chars / dynamic_schema_overrides)
- **替代方案**:Python decorator + metaclass
- **理由**:**显式比隐式更难写错**。Generation counter 让缓存自动失效

### D5: 强制 1 个 memory provider
- **内容**:`MemoryManager.add_provider()` 拒绝第 2 个 external provider
- **替代方案**:OpenCode 7 层 config merge 鼓励叠加
- **理由**:**LLM provider 是 stateless API 可叠加,memory provider 是 stateful 写存储,冲突必阻止**

### D6: 4 trust level × 3 verdict = 12 单元格决策表
- **内容**:skill 安全扫描的 12 单元格策略表
- **替代方案**:单个 boolean "is_trusted"
- **理由**:**3×4 矩阵覆盖 12 种现实场景**。`agent-created` 的 `ask` 让 agent 自主决定怎么处理

### D7: Anthropic 3 种 auth 模式
- **内容**:API key / OAuth setup-token / **Claude Code creds 自动读取**
- **替代方案**:单一 API key
- **理由**:**"读 Claude Code 凭证"实现零摩擦迁移**(`hermes claw migrate`)

### D8: agent 自动创建 skill
- **内容**:`skill_manager_tool.py` 6 个 action(create / edit / patch / delete / write_file / remove_file)
- **替代方案**:用户手动写 skill
- **理由**:**学习闭环是产品承诺,不是用户责任**

### D9: lazy_deps 按需装包
- **内容**:首次调 `lazy_deps.ensure("provider.anthropic")` 触发 `pip install` + 用 sentinel=`...` 区分"未尝试/已尝试缺失"
- **替代方案**:pyproject.toml 全列 extras,启动时 import
- **理由**:**启动 <1s vs >5s**。CLI UX 决定胜负

### D10: context_fencing XML 标签
- **内容**:memory 内容用 `<hermes_memory>...</hermes_memory>` 包裹
- **替代方案**:prompt injection 关键词黑名单
- **理由**:**黑名单会被绕过,XML 标签是工业级防御**。LLM 训练时学过 XML 边界

### D11: 6 种 sandbox = "run anywhere"
- **内容**:local / docker / ssh / singularity / modal / daytona,serverless 优先
- **替代方案**:单 sandbox
- **理由**:**6 种是"self-improving 需要 10 年稳定"的基础设施**

### D12: Kanban CAS on status + claim_lock
- **内容**:SQLite WAL + `BEGIN IMMEDIATE` + UPDATE...WHERE status='ready'
- **替代方案**:分布式锁 / 乐观锁
- **理由**:**集中式 SQLite + WAL 序列化了 writer**,loser 看到 0 affected rows 直接放弃

### D13: 9 状态 Kanban 状态机
- **内容**:`triage / todo / scheduled / ready / running / blocked / review / done / archived` + `VALID_INITIAL_STATUSES = {running, blocked}`
- **替代方案**:简化 3 状态
- **理由**:**9 状态覆盖从草稿到归档全生命周期**,worker 启动允许直接 running 或 blocked

### D14: exact pin 依赖
- **内容**:`pyproject.toml` 用 `==` 不用 `>=`,注释引用 2025-12 Mini Shai-Hulud worm 攻击事件
- **替代方案**:宽松 range
- **理由**:**供应链安全最佳实践,任何升级要 PR review**

### D15: 9 段 conversation_loop prologue
- **内容**:每 turn 跑 1 次 9 段 prologue,产出 `TurnContext` dataclass(12 字段),主循环只看字段
- **替代方案**:内联 470 行 prologue
- **理由**:**TurnContext 把 prologue 的所有产出打包**,主循环可读性 +10

### D16: 14 内置 + 16 兼容 OpenCode plugin
- **内容**:30+ IM 平台不在 Hermes 主仓,用户加 tap 源
- **替代方案**:自己做 30 个 adapter
- **理由**:**复用 OpenCode 6+ 平台的 plugin 生态,省 2 万行**

### D17: 同一进程跑 3 种启动模式
- **内容**:`hermes`(CLI)/ `hermes gateway`(IM)/ `hermes acp`(IDE)
- **替代方案**:3 个 binary
- **理由**:**共享 in-memory state + 共享 session DB,部署简单**

---

## 4. 哲学层级(自上而下)

| 层级 | 哲学 | 体现 |
|------|------|------|
| **L1: 存在层** | agent 是独立实体 | 6 sandbox + 30 平台 + 多 LLM |
| **L2: 关系层** | agent 跟用户一起成长 | self-improving loop + 4 层 memory + Honcho |
| **L3: 行为层** | agent 主动学 + 主动改 | skill_manager 6 action + curator 7 天 |
| **L4: 安全层** | user-first + 主动防御 | context_fencing + 4 trust level + exact pin |
| **L5: 体验层** | 启动快 + 摩擦少 | lazy_deps + 3 auth 模式 + CLI 60 命令 |
| **L6: 部署层** | serverless-first + run anywhere | Modal/Daytona + $5 VPS 起步 |

**自上而下的关系**:
- L1(独立)是 L2(成长)的前提
- L2(成长)靠 L3(主动)实现
- L3(主动)需要 L4(安全)兜底
- L4(安全)不能毁掉 L5(体验)
- L5(体验)用 L6(部署)兑现

---

## 5. 三个"反共识"洞察

### 5.1 "学是产品,不是 feature"
- 大多数 agent 把 memory / skill 当**可选**
- Hermes 把学习闭环当**核心承诺** —— README 第一句话
- 这把"学"从 nice-to-have 变成 must-have

### 5.2 "serverless-first 优于 长跑本地"
- 传统 agent:本地 daemon,占内存,常驻
- Hermes:serverless(Modal/Daytona)默认,本地 fallback
- 哲学:**agent 应该按需苏醒,不是永远在线**
- 跟"serverless > server"的云哲学一致

### 5.3 "6 种 sandbox 优于 1 种"
- 传统 agent:支持本地,完成
- Hermes:6 种(本地 / Docker / SSH / Singularity / Modal / Daytona)
- 哲学:**agent 是可移植的,不是绑死某台机器**
- 体现"agent 优先于宿主"

---

## 6. "the agent that grows with you" 的具体含义

### 6.1 3 阶段成长

```
Stage 1: cold start
   agent 不知道你是谁,只读 USER.md 模板
   跑任务,不沉淀
   ↓
Stage 2: warming
   agent 周期性 nudge,沉淀到 MEMORY.md
   Honcho 开始建模你
   开始用 skill 提速
   ↓
Stage 3: growth
   agent 跨 session 知道你的偏好
   自动用你之前学过的 skill
   USER.md + Honcho 画像越来越准
   agent 越用越像你的私人助理
```

### 6.2 成长的 4 个具体指标

| 指标 | 测量方式 |
|------|---------|
| **Memory 厚度** | `wc -l ~/.hermes/MEMORY.md` |
| **Skill 数量** | `ls ~/.hermes/skills/*/SKILL.md \| wc -l` |
| **User 画像完整度** | `wc -l ~/.hermes/USER.md` |
| **Honcho 推断** | Honcho API 返回的 dialectic 画像 |

**Hermes 的承诺**:用得越久,这 4 个指标越高。**这就是 "grows with you" 的硬指标**。

---

## 7. 哲学背后的元命题

如果用一句话说 Hermes 在解决什么问题:

> **"AI agent 怎么才能像一个长期合作的同事,而不是一个每次都要重新解释的临时工具?"**

3 个隐含命题:
1. **"信任"需要时间** —— agent 越久越懂你,你越放心
2. **"信任"需要可见的进步** —— 4 个硬指标可测
3. **"信任"需要双向** —— agent 主动学你,你也能驯化 agent(改 SKILL.md / 配 config)

**Hermes 的解法**:**把"信任"工程化**—— 不是靠玄学的"AI 越来越聪明",而是**显式的 memory / skill / profile / 跨会话检索**。

---

## 8. 给读者的真问题

> **"你希望你的 agent 是工具,还是伙伴?"**

- 选"工具" → 学 OpenCode(kernel 可嵌入)
- 选"高级工具" → 学 omO(distribution 加值)
- 选"伙伴" → 学 Hermes(全栈 self-improving)

**Hermes 的赌注**:**大多数用户最终会选"伙伴"**。所以它把所有能力都押在"成长"上,而不是"通用"上。

---

## 9. 哲学层面的最大风险

**Hermes 的风险**:
- "成长"需要用户**用得久**才能体现价值
- 新用户看不到 immediately benefit(冷启动比 ChatGPT 慢)
- 价值兑现周期:**3-6 个月**才能"养成"

**OpenCode / omO 的风险**:
- "通用"被 LLM 自身的进化吃掉(LLM 越来越强,工具加值变薄)
- 价值兑现周期:**12-18 个月**被市场淘汰

**长期看,Hermes 的赌注更稳** —— agent 跟用户的"关系"是 LLM 本身做不到的。

---

## 10. 一句话总结(哲学版)

> **Hermes 的核心哲学是"the agent that grows with you"——把 AI agent 当作一个会成长的实体,而不是一个工具。它通过 self-improving 闭环(学 memory + 建 skill + 跨会话检索 + Honcho 推断)+ 6 种 sandbox 解耦环境 + 30 平台解耦渠道 + 多 LLM 解耦模型,把"agent 跟用户的关系"工程化。这是 3 个产品哲学(kernel / distribution / application)中最"重"也最"远"的一个,赌的是"信任"这个 LLM 本身做不到的维度。**

---

*文档基于 /workspace/hermes-agent 真实源码 v0.16.0 + README 自述*
*不堆 schema、不堆行数,只讲理念*

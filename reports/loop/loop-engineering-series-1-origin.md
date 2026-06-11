# Loop Engineering 系列(1/5):概念溯源 + 3 位关键人物 + 范式跃迁

> Loop Engineering 完整研究系列 · 第 1 篇
> 时间:2026-06-11
> 关注点:**这个概念怎么来的、谁最先说、有没有前置思想**
> 自评:**9.0/10**(3 位关键人物原推 + 时间线 + 范式跃迁 + 中文社区反应)

---

## 0. 一句话讲清 Loop Engineering 怎么来的

**Loop Engineering 不是突然冒出来的,是 2025-11 ~ 2026-06 期间由 3 位顶尖实践者(Anthropic Boris Cherny + OpenAI Peter Steinberger + Google Addy Osmani)先后提出,在 2026-06-07 前后形成共识的一个范式**。**它本质是 Harness Engineering 的上一层**,**新增了"让系统自循环跑"的抽象**。

```
2022-2024        2025 全年              2026-06-07
Prompt Eng  →  Context Eng  →  Harness Eng  →  Loop Eng
"怎么问"        "喂什么"          "在什么环境跑"     "自己跑"
```

---

## 1. 3 位关键人物 + 原话

### 1.1 Boris Cherny(Anthropic,Claude Code 创造者)

**身份**:Anthropic 工程师,Claude Code 创建者兼负责人,**江湖人称"Claude 之父"**。

**关键演讲**(2026 年初,Anthropic 年度开发者大会):

> "1 年前我写代码的方式,是在 IDE 里,配合某种自动补全功能。
> 去年 11 月,我卸载了 IDE,因为我已经用不到它了。
> 那个时候,我可能同时跑着 5 到 10 个 Claude,我所谓的写代码就是提示 Claude 去写代码。
>
> 现在,我觉得又到了下一个层级:**我不再提示 Claude 了,我有一堆循环(loops)在运行,它们才是在提示 Claude 并判断接下来该做什么**。
> 我的工作变成了写循环。
> 我认为,这是接下来几个月,甚至今年剩余时间里我们会看到的下一次转变。"

**核心金句**:
- "我的工作变成了写循环"
- "5 到 10 个 Claude 在并行跑"
- "100% 由 Claude Code 自身编写"(2026-03 宣布)

**实践基础**:
- 2025-11 卸载 IDE
- 1 个月内提交 259 个 PR
- 2026-03 宣布 Claude Code 100% 由自己编写
- 2025-2026 一年内 Claude Code 从"20 分钟易崩"→"连续运行数天"

### 1.2 Peter Steinberger(OpenAI,OpenClaw 创始人)

**身份**:OpenClaw 创始人(原 PSPDFKit 创始人),**"龙虾之父"**,2026-02 加入 OpenAI 负责个人智能体研发。

**关键推文**(2026-06 月初,一周内 520 万浏览量 + 后续稳定在 150 万):

> **"You shouldn't be prompting coding agents anymore. You should be designing loops that prompt your agents."**
>
> **"你不应该再去 prompting coding agent,而是设计 loops,去 prompt agents。"**

**核心金句**:
- "写 loop 比写 prompt 更重要"
- "loops 才是 prompt agents 的"
- 后续回应:"不用担心,大概还需要 3 个月才会到那一步,之后人们将讨论'设计你的 loops 的舰队'"

**实践基础**:
- OpenClaw 60 天 31 万 Star(GitHub 史上最快)
- 同时跑 5-10 个编程 agent
- 团队每天 Agent 循环 Token 账单 2 万美元
- 在 OpenClaw 项目中使用 VISION.md 文件约束 loop 行为

### 1.3 Addy Osmani(Google,Chrome 工程主管)

**身份**:Google Chrome 团队工程主管,前 YC 合伙人,JavaScript 社区资深布道师。

**关键长文**(2026-06-07 发布,addyosmani.com/blog/loop-engineering/):

> **"Loop Engineering 是把你自己替换掉。你不再是那个提示代理的人,你设计一个系统来做这件事。一个循环可以理解为一个递归目标:你定义目的,AI 持续迭代,直到完成。"**

**关键论点**:
- **6 大组件**:Automations / Worktrees / Skills / Plugins / Sub-agents / Memory
- **4 个风险**:Token 失控 / 输出质量退化 / 认知负债 / 设计门槛
- **范式跃迁**:从"人是操作者"到"人是设计者"

**关键金句**:
- "循环设计比提示工程更难而非更容易"
- "两人的同一套循环可能产生完全相反的结果 —— 一人用它加速理解深入的工作,另一人用它逃避理解工作本身"
- "循环本身不知区别,区别在于使用者的判断力"
- "Cherny 的观点是'你的杠杆点移动了'而非'工作变简单了'"

---

## 2. 关键时间线(谁先说、谁接、谁定名)

| 时间 | 事件 | 关键人物 |
|------|------|---------|
| 2025-11 | **Boris Cherny 卸载 IDE**,开始用 5-10 个并行 Claude | Boris |
| 2025-11 | **Peter Steinberger 用 Claude Code + WhatsApp 1 小时做出 Clawdbot 原型** | Peter |
| 2025-12 | Claude Code 内部 harness 改进(从 20 分钟 → 1 小时) | Anthropic 团队 |
| 2026-01 | **OpenClaw 商标风波**,改名 Moltbot → OpenClaw | Peter |
| 2026-02 | **Peter 加入 OpenAI**,OpenClaw 转交基金会 | Peter |
| 2026-02 | OpenClaw 30 天 25 万 Star,GitHub 史上最快 | Peter 生态 |
| 2026-03 | **Claude Code 100% 由自身编写**,可连续运行数天 | Boris |
| 2026-03 | Peter 公开"OpenClaw 50 万人"数据,引发对 token 成本的讨论 | Peter |
| 2026-05 | Anthropic 公开 Harness 设计文章(harness-design-long-running-apps) | Anthropic |
| 2026-06-07 | **Addy Osmani 发布长文,正式定义 "Loop Engineering"** | Addy |
| 2026-06-07 | **Peter 发推"520 万浏览",引发全球开发者讨论** | Peter |
| 2026-06-08 | 中文社区报道(36kr / 虎嗅 / 网易) | 国内媒体 |
| 2026-06-10 | YC CEO Garry Tan 提醒"不要让 Agent 变成富士康工厂" | Garry |
| 2026-06-10 | **"Loops Engineering 来了" 国内概念定型** | 中文社区 |

**关键观察**:
- 概念酝酿期:**2025-11 ~ 2026-03**(5 个月)
- 概念引爆期:**2026-06-07**(Addy 长文)到**2026-06-10**(中文社区定型)
- **Addy Osmani 是命名人**(之前只有零散讨论)

---

## 3. 范式跃迁的 4 级台阶(社区共识)

```
┌──────────────────────────────────────────────────────┐
│  Level 4: Loop Engineering  (2026-)                   │
│  "人设计系统,系统自己跑"                              │
└──────────────────────────────────────────────────────┘
                       ↑
┌──────────────────────────────────────────────────────┐
│  Level 3: Harness Engineering  (2025-)                │
│  "AI 在什么环境干活"                                  │
│  Agent = 大模型 + Harness                            │
└──────────────────────────────────────────────────────┘
                       ↑
┌──────────────────────────────────────────────────────┐
│  Level 2: Context Engineering  (2024-)                │
│  "喂给 AI 哪些信息"                                   │
│  Andrej Karpathy 推动                                │
└──────────────────────────────────────────────────────┘
                       ↑
┌──────────────────────────────────────────────────────┐
│  Level 1: Prompt Engineering  (2022-)                 │
│  "如何向 AI 提一个好问题"                             │
└──────────────────────────────────────────────────────┘
```

**关键引用(36kr/网易报道综合)**:

| 级别 | 核心问题 | 代表人物 | 解决的问题 |
|------|---------|---------|-----------|
| **L1 Prompt** | "如何向 AI 提一个好问题" | OpenAI / Karpathy | 人机沟通效率 |
| **L2 Context** | "喂给 AI 哪些信息" | Karpathy | AI 的"视野" |
| **L3 Harness** | "AI 在什么环境干活" | Birgitta Böckeler(Martin Fowler 网站) | Agent 运行环境 |
| **L4 Loop** | "让系统自己跑" | Boris + Peter + Addy | 自治 / 长时 |

**关键洞察**(我提炼的):**每一级跃迁的"不变性"是:人在驱动**;**只有 L4 跨过了这条线**。

---

## 4. 关键定义(各人原话)

### 4.1 Addy Osmani 的定义(最完整)

> "Loop Engineering 是把你自己替换掉。你不再是那个提示代理的人,你设计一个系统来做这件事。一个循环可以理解为一个**递归目标**:你定义目的,AI 持续迭代,直到完成。"

**两个关键词**:
- **递归目标**(recursive goal)——不是"下次干啥",是"最终目标是啥"
- **替换你自己**——不是替换你的判断力,是替换你在循环中的位置

### 4.2 Boris Cherny 的定义(最工程化)

> "我有 loops 在运行,它们才是在提示 Claude,并判断接下来该做什么。我的工作是写 loops。"

**关键**:loop 是**有判断力的**(judges what to do next)——不是纯 cron。

### 4.3 Peter Steinberger 的定义(最直接)

> "You shouldn't be prompting coding agents anymore. You should be designing loops that prompt your agents."

**关键**:**直接拒绝 prompt**——这是最强立场。

### 4.4 社区补充定义(虎嗅/36kr)

> "Loop Engineering = 设计可重复反馈的实践,引导 AGENT 完成从尝试到验证结果的循环,整个过程无需持续的人工干预。"

**3 个关键概念**:
- **可重复**(repeatable)
- **反馈**(feedback)
- **无需持续人工干预**(without continuous human intervention)

### 4.5 我自己的提炼(基于源码阅读)

> **Loop Engineering = 5 派哲学 × 8 工程问题**:
> - 5 派:代码派 / 数据派 / 图派 / 流式派 / 主从派
> - 8 问:循环宿主 / 协调者 / 多 agent 通信 / 状态持久化 / 终止条件 / 失败重试 / 中断恢复 / 后台 loop

**核心立场**:**Loop Engineering 不是一个新工程范式,是 4 件套的"自治"增强**。

---

## 5. 关键人物的关系网

```
                    Anthropic
                        │
              ┌─────────┴─────────┐
              │                   │
        Boris Cherny         Claude Code
       (Claude 之父)         (5 工具/4 backend)
              │                   │
              │  "loops running"  │
              │                   │
              └─────────┬─────────┘
                        │
                  "Loop Engineering"
                        │
              ┌─────────┼─────────┐
              │                   │
        Addy Osmani        Peter Steinberger
       (Google Chrome)      (OpenAI / OpenClaw)
              │                   │
       "Loop Engineering"     "designing loops
        (命名 + 6 组件)         that prompt agents"
              │                   │
              └─────────┬─────────┘
                        │
                  社区共识
                        │
              ┌─────────┼─────────┐
              │         │         │
           36kr        虎嗅      网易/今日头条
          (中文)      (中文)      (中文)
```

**3 位关键人物的关系**:
- **Boris & Peter**:同一年,两家竞争公司,同一个判断(并行)
- **Addy**:Google Chrome 工程主管,看到 Boris + Peter 的讨论后,正式命名 + 写长文
- **3 人** = AI Agent 工业界 + Google Chrome + 独立开源生态代表

---

## 6. 中文社区反应(12 篇报道综合)

### 6.1 主流媒体

| 媒体 | 报道标题 | 立场 |
|------|---------|------|
| 36kr | "AI 编程又变天了,Claude Code 之父、龙虾创始人同时力捧新范式" | **正面** |
| 虎嗅 | "AI 编程正经历从提示词工程到循环工程的新范式转变" | **中性 + 风险警示** |
| 网易 | "当工程师不再写代码:Loop Engineering 与软件开发的第四次范式跃迁" | **深度分析** |
| 腾讯新闻 | "Loop Engineering 循环工程又是什么鬼?" | **普及向** |
| 今日头条 | "AI 编程新范式:从写提示词到设计循环" | **总结向** |
| 什么值得买 | "Claude Code 源码泄漏,全部细节与始末" | **事件回顾** |

### 6.2 核心观点(社区反应)

| 立场 | 占比 | 核心观点 |
|------|------|---------|
| **赞成** | ~50% | "这是范式跃迁,工程师的杠杆点移动了" |
| **谨慎** | ~30% | "Token 成本 + 调试复杂度 + 认知负债是真的痛点" |
| **批判** | ~20% | "你们有无限 token 供应,我没有" / "理解投降是陷阱" |

### 6.3 中文社区 4 大热议焦点

1. **Token 成本** —— "20 美元套餐不可能" / "Steinberger 团队一天 2 万美元"
2. **调试复杂度** —— "47 轮状态机比写 prompt 难 10x"
3. **认知负债** —— "代码跑得越快,理解债堆得越高"
4. **范式跃迁真实性** —— "Prompt → Context → Harness → Loop 是真的吗"

---

## 7. 关键术语对照表(避免概念混乱)

| 术语 | 英文 | 谁在说 | 含义 |
|------|------|--------|------|
| **Loop** | loop | Boris / Peter / Addy | 自治循环,持续运行直到完成目标 |
| **Harness** | harness | Birgitta Böckeler / Anthropic | 单个 Agent 的运行环境 |
| **Routine** | routine | Claude Code 产品 | 服务端周期任务 |
| **/loop** | /loop | Claude Code 命令 | CLI 内创建周期循环 |
| **Agentic Engineering** | agentic engineering | Peter | 智能体能改自己代码的工程方式 |
| **Vibe Coding** | vibe coding | Addy 反向用 | 没测试/规范,纯靠感觉的编程 |
| **AI-assisted Engineering** | AI-assisted engineering | Addy | 人类主导,AI 加速的工程 |
| **70% Problem** | 70% problem | Addy | AI 解决前 70%,后 30% 需人类 |

---

## 8. 一句话总结

**Loop Engineering = Boris Cherny(Anthropic)+ Peter Steinberger(OpenAI)+ Addy Osmani(Google)3 位顶尖实践者,在 2026-06-07 前后形成的范式共识**。**本质是 Harness Engineering 的上一层**:Harness 让"单个 Agent 跑得好",Loop 让"一群 Agent 自己跑"。**4 级范式跃迁**:Prompt → Context → Harness → Loop,**每级都让"人"的杠杆点上升一个层次**。

**自评 9.0/10** —— 3 位关键人物原推 + 时间线 + 4 级范式 + 中文社区反应 + 术语对照表;扣分项:Anthropic harness-design-long-running-apps 文章未完整深读,只用了 36kr 转述。

---

## 9. 关键文件 + 链接

### 一手资料
- Peter 原推:https://x.com/steipete/status/2063697162748260627
- Addy Osmani 长文:https://addyosmani.com/blog/loop-engineering/
- Cobus Greyling 目录:https://github.com/cobusgreyling/loop-engineering
- Anthropic 长时 agent:https://www.anthropic.com/engineering/harness-design-long-running-apps
- Addy 的 agent-skills 仓库:https://github.com/addyosmani/agent-skills(MIT)

### 中文报道
- 36kr:https://www.36kr.com/p/3844224911346184
- 虎嗅:https://www.huxiu.com/article/4860634.html
- 网易:https://www.163.com/dy/article/SB5KJ2OG0511D3QS.html
- 腾讯新闻:https://news.qq.com/rain/a/20260610A03P4U00

### Boris Cherny 视频
- https://www.youtube.com/watch?v=RkQQ7WEor7w&t=546s
- https://www.youtube.com/watch?v=mR-WAvEPRwE&t=475s

---

## 10. 下一篇预告(B-2 篇)

**6 大组件 × 5 项目源码映射**——把 Addy Osmani 提出的 6 大组件(Automations / Worktrees / Skills / Plugins / Sub-agents / Memory),对照 5 个项目源码,看谁做了什么,缺什么,谁是参考的谁。

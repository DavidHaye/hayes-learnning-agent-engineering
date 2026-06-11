# AutoGPT 核心循环工程深度分析

> 来源:`/tmp/AutoGPT-master/classic/original_autogpt/`(本地)+ `/tmp/AutoGPT-master/classic/forge/`(本地)
> 关注点:**2023 年就开始做"AI 自循环跑 + 自验证"的鼻祖**,它的主循环和失败保护长什么样

## 1. AutoGPT 经典主循环(2023 原始版)

经典 AutoGPT 用一个**超简 while 循环**驱动整个 agent 生命周期 —— 跑 N 轮,每轮 = LLM 决策 + 执行命令 + 收集结果。

```python
# classic/original_autogpt/autogpt/app/main.py:679
async def run_interaction_loop(agent, ui_provider=None):
    cycle_budget = cycles_remaining = _get_cycle_budget(
        app_config.continuous_mode, app_config.continuous_limit
    )

    consecutive_failures = 0
    stop_reason = None

    while cycles_remaining > 0:        # ★ 主循环
        handle_stop_signal()

        if not (_ep := agent.event_history.current_episode) or _ep.result:
            async with ui_provider.show_spinner("Thinking..."):
                try:
                    action_proposal = await agent.propose_action()    # LLM 决策
                except InvalidAgentResponseError as e:
                    consecutive_failures += 1
                    if consecutive_failures >= 3:                    # ★ 连续 3 次失败退出
                        raise AgentTerminated(...)
                    continue
        else:
            action_proposal = _ep.action

        consecutive_failures = 0
        await ui_provider.display_thoughts(...)                      # 给用户看思考
        # ...等待用户批准 / 自动执行
```

## 2. AutoGPT 循环的关键设计

### 2.1 双重循环结构
- **外层 `while cycles_remaining > 0`**:用户配置的"最大循环次数"(continuous_limit,默认无限)
- **内层**:每轮 = `propose_action` → 用户批准 → 执行命令 → 收集 observation → 进入下一轮

### 2.2 失败计数
```python
consecutive_failures = 0
# 每轮失败 +1
if consecutive_failures >= 3:
    raise AgentTerminated("failed N times in a row. Terminating.")
consecutive_failures = 0   # 成功后重置
```
**鼻祖式的"自循环防护"**:连续 3 次 LLM 解析失败就停。极其简陋,但有效。

### 2.3 SIGINT 双按退出
```python
def graceful_agent_interrupt(signum, frame):
    if stop_reason:                       # ★ 第一次 Ctrl+C 优雅退出
        logger.error("Quitting immediately...")
        sys.exit()
    if cycles_remaining in [0, 1]:
        stop_reason = AgentTerminated(...)
    else:
        cycles_remaining = 1              # 跑完当前轮就停
```

### 2.4 命令队列(commands.py)
AutoGPT 用 `command_registry` 把 LLM 的 JSON 决策路由到具体函数:
```python
@command("google", "Google Search", '"query": "<query>"', True)
def google_search(self, query: str) -> str:
    return google.search(query)
```
LLM 输出 `{"command": {"name": "google", "arguments": {"query": "..."}}}`,AutoGPT 用反射找函数执行。

## 3. Forge 版(2024+ 现代版)改进

`classic/forge/forge/agent_protocol/agent.py` 是更现代的 agent 接口:

```python
# classic/forge/forge/agent_protocol/agent.py
class Agent:
    async def step(self, step_data: StepRequest) -> StepResponse:
        # 1. 构造 LLM 提示
        # 2. 调用 LLM
        # 3. 解析响应
        # 4. 执行 action
        # 5. 返回 observation
        ...
```

**对比经典版改进**:
- 用 `StepRequest/StepResponse` 协议化,不再是裸 JSON
- 多 LLM provider 抽象(OpenAI / Anthropic / Groq)
- **Monorepo** 拆分,protocol / actions / sdk / ui 解耦
- 但 **loop 本身没本质变化**,还是外层 while + 单步 step

## 4. AutoGPT 自循环的局限(为什么 2023 年跑不死)

| 问题 | 原因 |
|---|---|
| 上下文爆炸 | 每轮 append 全部历史,几千轮后 token 爆掉 |
| 无目标进度判断 | LLM 不停产出"再 google 一次",没有"我做完没"判断 |
| 无失败模式识别 | 只有"3 次解析失败"这一个硬规则,不会识别"agent 自言自语" |
| 短视决策 | LLM 只看当前 episode,不反思"过去 10 轮我都在重复" |
| 无 cost 闸门 | 不限制总 token / cost,跑起来就是烧钱 |

**结果**:经典 AutoGPT 跑 1-2 小时基本就卡死,或陷入"重复 google 同一关键词"。

## 5. AutoGPT 自循环 vs OpenClaw Dreaming

| 维度 | AutoGPT 自循环 | OpenClaw Dreaming |
|---|---|---|
| 触发 | 同步(每个 turn 内部) | 异步(cron 定时 offline) |
| 目标 | "完成用户目标" | "整理记忆、提取 pattern" |
| 决策 | LLM 实时 | LLM 批处理 |
| 验证 | 连续 3 次失败 | score >= 0.45 + recallCount >= 2 + minUniqueQueries |
| 持久化 | 命令历史 = context 自身 | MEMORY.md (durable) + DREAMS.md (human-readable) |
| 防卡死 | 3 次解析失败 + cycles_remaining | 完整 stuck detector + state 持久化 + cron 重试 |

**OpenClaw 的进步**:
1. **把"自循环"分成两层**:online(用户对话内循环) + offline(梦游整理记忆)
2. **离线 dreaming 用 cron 触发**,不消耗用户对话 token
3. **多阶段验证**:Light Sleep(临时召回)→ REM Sleep(反思 + 提取真理)→ Deep Sleep(写 MEMORY.md)
4. **持久化状态机**:`recordDreamingPhaseSignals` / `recordRemConsideredPhaseSignals` 记录每个阶段的 signals,可重入可恢复

## 6. 关键文件

- `classic/original_autogpt/autogpt/app/main.py:679` `while cycles_remaining > 0` 主循环
- `classic/original_autogpt/autogpt/agents/agent.py` Agent 抽象 + LLM 决策
- `classic/original_autogpt/autogpt/commands/` 命令注册表 + JSON 解析
- `classic/original_autogpt/autogpt/app/main.py:679-720` SIGINT 处理 + 失败计数
- `classic/forge/forge/agent_protocol/agent.py:StepRequest/StepResponse` 协议化

## 7. 风险与未知

- `autogpt_platform/`(2025+ 新版)未深入,可能有更现代的循环机制
- 早期 AutoGPT 的"自反思"基本没有,只能靠用户 prompt 模板硬塞
- OpenClaw 对比章节为结构性推断

---

**一句话总结**:AutoGPT 用 **`while cycles_remaining > 0` + 连续 3 次失败退出** 实现了 AI agent 自循环的"鼻祖版" —— 简陋但开创性,问题在于没有"自省"机制,跑几小时就重复。

**自评 8/10** —— 经典主循环、consecutive_failures、SIGINT、命令注册表都拿到了源码证据;扣分项:2025+ 新版 platform 未深入、cost 闸门没看到。

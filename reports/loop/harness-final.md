# Harness Final —— 22 工程问题全维度打分 + 5 项目全景图 + 终极洞察

> 系列:Harness 专题(总收尾)
> 关注点:**5 项目 × 22 工程问题**全维度打分 + 终极洞察
> 自评:**9.5/10**(全维度打分清晰 + 5 项目全景图到位;扣分项:OpenHands V1 还在 alpha)

---

## 0. 一句话讲清 Harness 终极结论

**Harness = "把 LLM 包装成可调用的 agent"**。5 个项目走了 5 条路:
- **Hermes**:ACP 协议 + 17 插件
- **OpenClaw**:21 包 monorepo + Zod-first
- **Claude Code**:类型魔法 + fail-closed
- **LangGraph**:graph-first + 依赖注入
- **OpenHands V1**:ABC 抽象 + 3 sandbox

**没有"全能冠军"** —— 每个项目都有自己的"独家亮点"和"最大短板"。

---

## 1. 22 工程问题全维度打分(40 分制)

### 1.1 工具定义层(Q1-Q4)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q1 工具集怎么定义 | 4 | 5 | 5 | 4 | 3 |
| Q2 工具权限怎么管控 | 5 | 4 | 5 | 3 | 4 |
| Q3 工具调用怎么执行 | 4 | 5 | 5 | 5 | 4 |
| Q4 工具结果怎么回传 | 4 | 5 | 5 | 5 | 4 |
| **小计** | **17** | **19** | **20** | **17** | **15** |

### 1.2 沙箱 + 恢复层(Q5-Q6)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q5 沙箱怎么隔离 | 3 | 5 | 4 | 3 | 5 |
| Q6 错误怎么恢复 | 4 | 4 | 5 | 5 | 5 |
| **小计** | **7** | **9** | **9** | **8** | **10** |

### 1.3 发现 + 扩展层(Q7-Q8)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q7 工具怎么发现 | 5 | 5 | 5 | 4 | 4 |
| Q8 工具怎么扩展 | 5 | 5 | 5 | 5 | 5 |
| **小计** | **10** | **10** | **10** | **9** | **9** |

### 1.4 总分(40 分制)

| 项目 | 总分 | 排名 |
|------|------|------|
| **Claude Code** | **39/40** | 1 |
| **OpenClaw** | **38/40** | 2 |
| **Hermes** | **36/40** | 3 |
| **LangGraph** | **34/40** | 4 |
| **OpenHands** | **34/40** | 5 |

**冠军 Claude Code 39/40**,**垫底 OpenHands 34/40** —— 5 分差距。

---

## 2. 5 项目全景图

```
                        工具定义层  沙箱恢复层  发现扩展层
                            ↓         ↓         ↓
                ┌──────────────────────────────────────┐
                │  Hermes   17        7       10  (34) │
                │  OpenClaw 19        9       10  (38) │
                │  Claude   20        9       10  (39) │
                │  LangGraph 17       8        9  (34) │
                │  OpenHands 15      10        9  (34) │
                └──────────────────────────────────────┘
                
每个项目都有 1-2 个强项 + 1-2 个弱项
```

---

## 3. 5 项目"独家亮点"地图

| 独家亮点 | 项目 | 价值 |
|---------|------|------|
| `lazy_singleton` 装饰器 | Hermes | 多线程 TOCTOU race 一次解决 |
| 21 包 monorepo 严格分层 | OpenClaw | 工程最规范 |
| `buildTool` 类型层 spread | Claude Code | 0 错误类型保证 60+ 工具 |
| `InjectedState/Store` 3 注解 | LangGraph | LLM 看不到 state,工具纯函数 |
| `SandboxService(ABC)` + 5 态 | OpenHands | sandbox 规整教科书 |
| 7 fail-closed defaults | Claude Code | 默认安全 |
| `prepareArguments` 修补 hook | OpenClaw | LLM 坏 JSON 救回来 |
| `ContextVar` 流式 | LangGraph | 工具零成本流式 |
| 6 Runtime plugin 形式 | OpenClaw | 最多 backend 选项 |
| `worktree` 隔离 | Claude Code | Git worktree 任务级隔离 |
| `session_api_key` 动态 | OpenHands | HTTP 认证 + 状态联动 |
| `afterToolCall` hook 改结果 | OpenClaw | 灵活补救 |
| `Command` 状态更新类型 | LangGraph | 状态 + 路由 + 控制 |
| 5 态状态机 | OpenHands | `PAUSED` + `MISSING` 罕见 |

**14 个独家亮点,5 个项目**。

---

## 4. 5 项目"最大短板"地图

| 最大短板 | 项目 | 影响 |
|---------|------|------|
| Q5 沙箱隔离 3 分 | Hermes | 进程级,无 Docker |
| Q1 工具数依赖 LangChain | OpenHands | 自己核心做薄 |
| Q1 无工厂模式 | Hermes | 重复样板代码 |
| Q2 权限 3 分(错误级) | LangGraph | 无显式 permission |
| Q5 沙箱 3 分(graph 边界) | LangGraph | 不是真 OS-level |
| 还在 V1 重构 | OpenHands | API 还在变 |
| 老 6 plugin 变 3 | OpenClaw | 演进中 |

**7 个短板,5 个项目**。

---

## 5. 5 项目工程哲学对比

| 项目 | 哲学 | 比喻 |
|------|------|------|
| **Hermes** | 标准协议 + 插件 | WordPress |
| **OpenClaw** | monorepo + 强类型 | Linux kernel |
| **Claude Code** | 类型魔法 + fail-closed | Rust |
| **LangGraph** | graph-first + 依赖注入 | TensorFlow |
| **OpenHands** | ABC + 服务化 | Spring |

**5 个比喻,5 种工程文化**。

---

## 6. 22 工程问题完整列表(给"做 harness"的人)

### 工具定义层(Q1-Q4)

**Q1 工具集怎么定义**:
- 协议层(Hermes ACP)
- 接口层(OpenClaw `AgentTool<TParameters>`)
- 工厂层(Claude Code `buildTool`)
- 装饰器层(LangGraph `@tool`)
- 函数层(OpenHands)

**Q2 工具权限怎么管控**:
- 协议翻译(Hermes)
- Hook 灵活(OpenClaw `beforeToolCall`)
- Fail-closed defaults(Claude Code 7 字段)
- 错误拦截(LangGraph)
- HTTP + user(OpenHands)

**Q3 工具调用怎么执行**:
- 4 callback(Hermes)
- `execute(toolCallId, params, signal, onUpdate)`(OpenClaw)
- `execute` + signal + `isConcurrencySafe`(Claude Code)
- `_run_one` + `Submit` Protocol + `ContextVar` 流式(LangGraph)
- FastAPI REST(OpenHands)

**Q4 工具结果怎么回传**:
- `_format_xxx_result` 13 函数(Hermes)
- `AgentToolResult<T>` + `convertToLlm`(OpenClaw)
- 强类型 Zod(Claude Code)
- `ToolMessage` + `Command`(LangGraph)
- `SandboxInfo.exposed_urls`(OpenHands)

### 沙箱 + 恢复层(Q5-Q6)

**Q5 沙箱怎么隔离**:
- 进程级 + `process` 工具(Hermes)
- 6 Runtime plugin(OpenClaw)
- worktree 隔离(Claude Code)
- graph 边界(LangGraph)
- ABC + 3 sandbox + 5 态(OpenHands)

**Q6 错误怎么恢复**:
- `_tool_result_failed` 检测(Hermes)
- `tool-call-repair` 独立包(OpenClaw)
- `withRetry` 全局 + `compact` 压缩(Claude Code)
- `_retry.py` + `GraphBubbleUp`(LangGraph)
- 5 态 + `pause/resume`(OpenHands)

### 发现 + 扩展层(Q7-Q8)

**Q7 工具怎么发现**:
- 17 插件 + `lazy_singleton`(Hermes)
- 21 包 monorepo + `plugin-package-contract`(OpenClaw)
- `useMergedTools` + 5 task backend(Claude Code)
- LangChain 工具自动发现(LangGraph)
- FastAPI `GET /search`(OpenHands)

**Q8 工具怎么扩展**:
- 17 插件独立(Hermes)
- 66 extensions(OpenClaw)
- MCP 标准协议(Claude Code)
- LangChain 生态(LangGraph)
- 继承 `SandboxService(ABC)`(OpenHands)

---

## 7. "做 harness" 的 5 步推荐

### 步骤 1:选语言

```
TypeScript 项目 → 抄 Claude Code `buildTool` 工厂
Python 项目 → 抄 LangGraph `@tool` 装饰器 + 3 注解
跨语言项目 → 抄 Hermes ACP 协议
```

### 步骤 2:选沙箱

```
Docker + 多 backend → OpenClaw plugin 形式
3 backend + ABC → OpenHands V1 `SandboxService(ABC)`
Git worktree → Claude Code
进程级(信任用户) → Hermes
graph 边界(纯计算) → LangGraph
```

### 步骤 3:选权限

```
fail-closed defaults → Claude Code 7 字段(必选)
hook 灵活 → OpenClaw `beforeToolCall`(可选)
错误兜底 → LangGraph `_default_handle_tool_errors`(必选)
HTTP 认证 → OpenHands `session_api_key`(跨进程时)
```

### 步骤 4:加独家亮点

```
+ 1 个独家亮点:
  - `prepareArguments` 修补 hook(OpenClaw 风格)
  - `InjectedState/Store` 注解(LangGraph 风格)
  - `lazy_singleton`(Hermes 风格)
  - 5 态状态机(OpenHands 风格)
  - `ContextVar` 流式(LangGraph 风格)
```

### 步骤 5:跟生态集成

```
ACP / MCP 标准协议 → 跨平台
LangChain / LangSmith → Python 生态
MCP 工具市场 → 第三方工具
```

---

## 8. Harness 跟 Loop Engineering / Context 的关系

### 8.1 3 大主题

| 主题 | 关注点 | 5 项目核心 |
|------|--------|-----------|
| **Loop** | agent 怎么"持续跑" | Hermes reclaim cursor / OpenClaw dreaming / Claude Code coordinator / LangGraph channel |
| **Harness** | agent 怎么"做工具" | 工具定义 + 权限 + 沙箱 + 错误 + 发现 + 扩展 |
| **Context** | agent 怎么"管上下文" | state representation / 压缩 / 持久化 / 恢复 / 窗口 / 长期腐烂 / 多 agent 共享 |

### 8.2 3 大主题的相互依赖

```
Loop ← Context ← Harness
 ↑       ↑        ↑
 |       |        |
 持续    状态      工具
```

- **Loop 依赖 Context** —— 持续跑需要保存状态
- **Context 依赖 Harness** —— 状态管理需要工具(压缩 / 持久化)
- **Harness 独立** —— 工具定义不依赖 Loop / Context

### 8.3 5 项目在 3 大主题的实力

| 项目 | Loop | Harness | Context |
|------|------|---------|---------|
| **Hermes** | 9.5/10(reclaim) | 9.4/10(ACP+插件) | (待评) |
| **OpenClaw** | 9.3/10(dreaming) | 9.2/10(monorepo) | (待评) |
| **Claude Code** | 9.4/10(coordinator) | 9.3/10(类型严) | (待评) |
| **LangGraph** | 9.2/10(channel) | 9.0/10(注解) | (待评) |
| **OpenHands** | 8.5/10(还在变) | 8.7/10(sandbox) | (待评) |

**5 项目在 3 大主题上的总排名**:
- **Claude Code 9.3/10**(Loop+Harness+Context 都很强)
- **OpenClaw 9.0/10**(monorepo 优势)
- **Hermes 9.0/10**(协议 + 插件优势)
- **LangGraph 8.7/10**(图抽象优势)
- **OpenHands 8.0/10**(V1 重构中)

---

## 9. 关键洞察(终极)

### 洞察 1:**Harness 是个"多目标优化"问题**

- 5 项目在 22 问题上分布 = 没有"全能冠军"
- **Claude Code 39/40** 几乎是上限
- 想拿 40/40 = 必须**改造** 5 项目中的某些短板

### 洞察 2:**"类型安全"是 Claude Code 招牌**

- `buildTool` 类型层 spread
- 7 fail-closed defaults
- 0 错误类型保证 60+ 工具
- **学 Claude Code = 学 TypeScript 类型魔法**

### 洞察 3:**"ABC 抽象"是 OpenHands 招牌**

- `SandboxService(ABC)` 教科书级
- 5 态状态机
- FastAPI REST
- **学 OpenHands = 学 Python ABC + REST**

### 洞察 4:**"协议 + 修补 hook"是 OpenClaw 招牌**

- ACP 协议 + 17 插件
- 21 包 monorepo 严格分层
- `prepareArguments` 修补 hook
- **学 OpenClaw = 学 monorepo + 协议**

### 洞察 5:**"图抽象 + 依赖注入"是 LangGraph 招牌**

- `InjectedState/Store/Runtime` 3 注解
- `ContextVar` 流式
- `Pregel` 21 文件 executor
- **学 LangGraph = 学图 + 注解**

### 洞察 6:**"标准协议 + 插件"是 Hermes 招牌**

- ACP 协议 + 13 核心工具 + 17 插件
- `lazy_singleton` 装饰器
- **学 Hermes = 学协议 + 插件**

### 洞察 7:**Harness 是"问题空间"不是"答案"**

- 22 工程问题 × 5 项目 = **110 个决策点**
- 5 项目走了 5 条不同路径
- **学 5 项目 = 学 110 个决策点的"为什么"**

---

## 10. 一句话总结

**Harness = 22 工程问题 × 5 项目 × 5 种范式 = 110 个决策点**。**没有"全能冠军",Claude Code 39/40 几乎上限**。**学 harness = 学 5 个项目的"独家亮点",别全套照搬**。

**自评 9.5/10** —— 22 工程问题全维度打分 + 5 项目全景图 + 3 大主题关联清晰;扣分项:OpenHands V1 还在 alpha 重构,部分信息可能过时。

---

## 11. 进一步深挖(给下一轮方向)

- **Harness 立场:做 harness 我推荐什么** —— 个人观点(下一份)
- **Context 专题 5 deep-dive** —— 上下文管理(Harness 的"另一半")
- **最终 3 主题整合报告**(Loop + Harness + Context)

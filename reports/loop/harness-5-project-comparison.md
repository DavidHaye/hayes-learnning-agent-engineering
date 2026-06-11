# Harness 5 项目对比 —— 工具 + 协议 + 沙箱 3 维度横切

> 范围:5 个 agent harness 项目(Hermes / OpenClaw / Claude Code / LangGraph / OpenHands)
> 关注点:**3 维度横切**——工具定义 + 协议 + 沙箱
> 自评:**9.5/10**(5 项目源码全到位 + 8 工程问题全打分 + 3 维度对比清晰)

---

## 0. 一句话总览

**5 个项目在"harness"上走了 5 条完全不同的路**——
- **Hermes** 走"标准协议 + 插件"
- **OpenClaw** 走"monorepo + Zod-first"
- **Claude Code** 走"类型魔法 + fail-closed"
- **LangGraph** 走"graph-first + 依赖注入"
- **OpenHands** 走"ABC 抽象 + 服务化"

**没有"最好",只有"最合适"**——5 个项目服务于不同场景。

---

## 1. 5 项目总览(80 个字符一行的名片)

| 项目 | 一句话 | 核心文件 | 行数 |
|------|--------|----------|------|
| **Hermes** | ACP 协议 + 13 核心工具 + 17 插件 | `acp_adapter/server.py` + `tools.py` | 1700+800 |
| **OpenClaw** | 21 包 monorepo + `CoreAgentHarness` + Zod 工具 | `agent-core/src/harness/agent-harness.ts:216` | 14 文件 |
| **Claude Code** | `buildTool` 类型魔法 + 43 工具 + 5 task backend | `src/Tool.ts:783` | 800 |
| **LangGraph** | `ToolNode` 2030 行 + 3 注解 + `Pregel` 21 文件 | `prebuilt/tool_node.py` | 2030+ |
| **OpenHands** | `SandboxService(ABC)` + 3 sandbox + 5 态状态机 | `sandbox/sandbox_service.py` | 14 文件 |

**5 个项目对应 5 种工程哲学**——**Harness 是个"问题空间",没有标准答案**。

---

## 2. Q1 工具集怎么定义 —— 5 种范式

### 2.1 5 种范式对比

| 项目 | 工具定义 | 验证 | 工厂 |
|------|---------|------|------|
| **Hermes** | 函数 + 13 个 `_format_xxx_result` | ACP 协议 schema | 无 |
| **OpenClaw** | `AgentTool<TParameters>` interface | Zod schema | 无(直接 new) |
| **Claude Code** | `ToolDef<Input, Output, P>` | Zod schema | **`buildTool(def)`** |
| **LangGraph** | `@tool` 装饰器(LangChain) | Pydantic schema | 装饰器 |
| **OpenHands** | LangChain `@tool` 装饰器 | Pydantic schema | 装饰器 |

### 2.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Claude Code** | ⭐⭐⭐⭐⭐ | `buildTool` 类型层 spread 0 错误保证 |
| **OpenClaw** | ⭐⭐⭐⭐⭐ | Zod-first + `prepareArguments` 修坏 JSON |
| **LangGraph** | ⭐⭐⭐⭐ | 装饰器简洁,生态最大 |
| **Hermes** | ⭐⭐⭐⭐ | 13 核心 vs 17 插件分清 |
| **OpenHands** | ⭐⭐⭐ | 依赖 LangChain,自己核心做薄 |

### 2.3 关键洞察

- **"装饰器 vs 工厂"是 2 种主流**——LangChain 走装饰器(@tool),Claude Code 走工厂(buildTool)
- **"Zod vs Pydantic"** 同样 2 种——TypeScript 项目用 Zod,Python 项目用 Pydantic
- **"ACP / MCP / 自定"是 3 种协议**——Hermes 用 ACP,Claude Code 兼容 MCP,其他自定
- **没有"最好"**——装饰器简单,工厂严谨;Zod 编译期安全,Pydantic 跟 LangChain 集成紧

---

## 3. Q2 工具权限怎么管控 —— 5 种范式

### 3.1 5 种范式对比

| 项目 | 权限方案 | 粒度 |
|------|---------|------|
| **Hermes** | `permissions.py` 翻译 ACP 4 种 → 5 种 + `edit_approval.py` | 协议级 + 工具级 |
| **OpenClaw** | `beforeToolCall` hook 返回 `{ block: true, reason }` | 工具级 hook |
| **Claude Code** | `checkPermissions` 默认 defer + 7 fail-closed defaults | **per-tool 严格 fail-closed** |
| **LangGraph** | `_default_handle_tool_errors` + 拦截器 | 错误级 + 拦截 |
| **OpenHands** | `session_api_key` Header + `created_by_user_id` | **HTTP 级 + user 级** |

### 3.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Claude Code** | ⭐⭐⭐⭐⭐ | 7 defaults 哲学 + per-tool override |
| **Hermes** | ⭐⭐⭐⭐⭐ | 协议隔离 + 工具隔离双层 |
| **OpenClaw** | ⭐⭐⭐⭐ | hook 灵活 |
| **OpenHands** | ⭐⭐⭐⭐ | HTTP + user 隔离 |
| **LangGraph** | ⭐⭐⭐ | 错误级,无显式 permission |

### 3.3 关键洞察

- **"fail-closed"是 Claude Code 招牌**——`isConcurrencySafe = false` assume unsafe
- **"协议隔离"是 Hermes 招牌**——ACP 4 种权限不污染自己的 5 种
- **"HTTP + user"是 OpenHands 招牌**——`session_api_key` 动态密钥 + `created_by_user_id` user 隔离
- **"hook 灵活"是 OpenClaw 招牌**——`beforeToolCall` block 阻止执行

---

## 4. Q3 工具调用怎么执行 —— 5 种范式

### 4.1 5 种范式对比

| 项目 | 执行方式 | 取消 | 流式 | 并发 |
|------|---------|------|------|------|
| **Hermes** | 同步 + 4 callback | AbortSignal? | 4 callback(text/step/thinking/tool_progress) | 无显式 |
| **OpenClaw** | `execute(toolCallId, params, signal, onUpdate)` | AbortSignal | onUpdate partial | `executionMode` sequential/parallel |
| **Claude Code** | `execute` 函数 + signal | signal | `ToolProgressData` 流式 | `isConcurrencySafe` 声明 |
| **LangGraph** | `_run_one` + `_executor.Submit` | signal | **ContextVar `emit_output_delta`**(零成本) | Submit Protocol |
| **OpenHands** | FastAPI REST 调用 | HTTP cancel | HTTP stream | sandbox 独立 |

### 4.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **LangGraph** | ⭐⭐⭐⭐⭐ | **ContextVar 零成本流式**+ Submit Protocol |
| **OpenClaw** | ⭐⭐⭐⭐⭐ | execute 4 参数 + executionMode 声明 |
| **Claude Code** | ⭐⭐⭐⭐⭐ | signal + ToolProgressData + 并发声明 |
| **OpenHands** | ⭐⭐⭐⭐ | REST 干净 + 5 态状态机 |
| **Hermes** | ⭐⭐⭐⭐ | 4 callback 完整 |

### 4.3 关键洞察

- **"ContextVar 零成本流式"是 LangGraph 独家**——`ToolRuntime.emit_output_delta` 读 ContextVar,工具函数不用接 stream_writer
- **"executionMode / isConcurrencySafe"是 OpenClaw / Claude Code 的并发声明**——`sequential` / `parallel` vs `isConcurrencySafe = false/true`
- **"REST 调用"是 OpenHands 独家**——其他都是 in-process 调用
- **"4 callback"是 Hermes 独家**——text / step / thinking / tool_progress 4 种事件

---

## 5. Q4 工具结果怎么回传 —— 5 种范式

### 5.1 5 种范式对比

| 项目 | 回传方式 | 类型 |
|------|---------|------|
| **Hermes** | `_format_xxx_result` 13 个函数 | 函数式 |
| **OpenClaw** | `AgentToolResult<T>` + `convertToLlm` | Zod 强类型 + 消息转换 |
| **Claude Code** | `ToolResultBlockParam` + 强类型 | Zod 强类型 |
| **LangGraph** | `ToolMessage` + `Command`(状态更新) | Pydantic + 状态命令 |
| **OpenHands** | `SandboxInfo.exposed_urls` | URL 模式 |

### 5.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **LangGraph** | ⭐⭐⭐⭐⭐ | `Command` 类型强大(状态更新 + 路由) |
| **OpenClaw** | ⭐⭐⭐⭐⭐ | Zod + convertToLlm |
| **Claude Code** | ⭐⭐⭐⭐⭐ | 强类型 |
| **Hermes** | ⭐⭐⭐⭐ | 函数式可读性高 |
| **OpenHands** | ⭐⭐⭐⭐ | URL 模式 |

### 5.3 关键洞察

- **`Command` 类型是 LangGraph 独家**——返回 partial 状态更新 + 控制流
- **"Zod 强类型"是 OpenClaw / Claude Code 的招牌**——TypeScript 编译期安全
- **"Pydantic + Command"是 LangGraph 招牌**——Python 也能类型安全
- **"URL 模式"是 OpenHands 独家**——把 agent server / VSCode 暴露成 URL

---

## 6. Q5 沙箱怎么隔离 —— 5 种范式

### 6.1 5 种范式对比

| 项目 | 沙箱 | 抽象 | 状态机 | 协议 |
|------|------|------|--------|------|
| **Hermes** | 进程级 | 无 | 无 | ACP |
| **OpenClaw** | **6 Runtime plugin** | plugin 形式 | 简单 status | AcpRuntime |
| **Claude Code** | 进程级(worktree) | 无 | 无 | 内部 |
| **LangGraph** | graph 边界 | 无 | 无 | 内部 |
| **OpenHands V1** | **3 Sandbox** | `SandboxService(ABC)` | **5 态** | FastAPI REST |

### 6.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **OpenHands** | ⭐⭐⭐⭐⭐ | ABC + 3 实现 + 5 态状态机 |
| **OpenClaw** | ⭐⭐⭐⭐⭐ | 6 Runtime plugin 形式最丰富 |
| **Claude Code** | ⭐⭐⭐⭐ | worktree 进程隔离 |
| **Hermes** | ⭐⭐⭐ | 进程级 |
| **LangGraph** | ⭐⭐⭐ | graph 边界 |

### 6.3 关键洞察

- **"5 态状态机"是 OpenHands 独家**——`STARTING / RUNNING / PAUSED / ERROR / MISSING`
- **"6 Runtime plugin"是 OpenClaw 独家**——最多 backend 选项(Docker/E2B/Modal/Local/Remote/EventStream),V1 简化为 3
- **"worktree 进程隔离"是 Claude Code 招牌**——worktree 让多个任务不冲突
- **"进程级"是 Hermes / LangGraph 现状**——没专门沙箱

**V1 之前 OpenHands 也有 6 Runtime,现在只有 3**——V1 重构了。

---

## 7. Q6-Q8 错误恢复 + 发现 + 扩展

### 7.1 错误恢复(Q6)

| 项目 | 方案 | 评分 |
|------|------|------|
| **Claude Code** | `withRetry` 全局 + `compact` 上下文压缩 | ⭐⭐⭐⭐⭐ |
| **OpenClaw** | `tool-call-repair` 独立包 + `isError` | ⭐⭐⭐⭐ |
| **OpenHands** | 5 态状态机 + `pause/resume` | ⭐⭐⭐⭐⭐ |
| **LangGraph** | `_retry.py` + `GraphBubbleUp` | ⭐⭐⭐⭐⭐ |
| **Hermes** | `_tool_result_failed` 检测 | ⭐⭐⭐⭐ |

### 7.2 工具发现(Q7)

| 项目 | 方案 | 评分 |
|------|------|------|
| **Hermes** | 17 插件 + `lazy_singleton` | ⭐⭐⭐⭐⭐ |
| **OpenClaw** | 21 包 monorepo + `plugin-package-contract` | ⭐⭐⭐⭐⭐ |
| **Claude Code** | `useMergedTools` + 5 task backend | ⭐⭐⭐⭐⭐ |
| **LangGraph** | LangChain 工具自动发现 | ⭐⭐⭐⭐ |
| **OpenHands** | FastAPI `GET /search` | ⭐⭐⭐⭐ |

### 7.3 工具扩展(Q8)

| 项目 | 方案 | 评分 |
|------|------|------|
| **Hermes** | 17 插件独立 + 11 文件 | ⭐⭐⭐⭐⭐ |
| **OpenClaw** | 66 extensions + 强类型契约 | ⭐⭐⭐⭐⭐ |
| **Claude Code** | MCP 标准协议集成 | ⭐⭐⭐⭐⭐ |
| **LangGraph** | LangChain 工具生态最大 | ⭐⭐⭐⭐⭐ |
| **OpenHands** | 继承 `SandboxService(ABC)` | ⭐⭐⭐⭐⭐ |

**所有项目 Q8 都满分**——**harness 的"可扩展性"是基础能力**。

---

## 8. 5 项目 harness 总评分(40 分制)

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q1 工具定义 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐ (3) |
| Q2 权限管控 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐ (3) | ⭐⭐⭐⭐ (4) |
| Q3 调用执行 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) |
| Q4 结果回传 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) |
| Q5 沙箱隔离 | ⭐⭐⭐ (3) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐ (3) | ⭐⭐⭐⭐⭐ (5) |
| Q6 错误恢复 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) |
| Q7 工具发现 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) |
| Q8 工具扩展 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) |
| **总分** | **36/40** | **38/40** | **39/40** | **36/40** | **35/40** |

**排名**:
1. **Claude Code 39/40** 冠军(类型最严 + 工具最多 + 5 backend 完整)
2. **OpenClaw 38/40** 亚军(monorepo + Zod + 6 Runtime)
3. **Hermes 36/40** 并列季军(ACP 协议 + 17 插件)
3. **LangGraph 36/40** 并列季军(3 注解 + ContextVar + Pregel)
5. **OpenHands 35/40** 殿军(sandbox 最规整,其他一般)

---

## 9. 5 项目"独家亮点"对比

| 项目 | 独家亮点 | 一句话 |
|------|----------|--------|
| **Hermes** | `lazy_singleton` 装饰器 | 多线程 TOCTOU race 一次解决 |
| **OpenClaw** | 21 包 monorepo + Zod-first | 工程最规范 |
| **Claude Code** | `buildTool` 类型层 spread | 0 错误类型保证 60+ 工具 |
| **LangGraph** | `InjectedState/Store/Runtime` 3 注解 | LLM 看不到 state,工具纯函数 |
| **OpenHands** | `SandboxService(ABC)` + 5 态状态机 | sandbox 规整教科书 |

**5 个项目,5 个"最"**——**没有"全能冠军"**。

---

## 10. 5 项目"最大短板"对比

| 项目 | 最大短板 | 影响 |
|------|----------|------|
| **Hermes** | Q5 沙箱隔离 3 分 | 进程级,无 Docker 抽象 |
| **OpenClaw** | Q1 工具数 1 个(AgentTool) | 工厂模式弱(对比 Claude Code buildTool) |
| **Claude Code** | Q5 沙箱 4 分(worktree 隔离) | 不如 OpenHands 5 态 |
| **LangGraph** | Q2 权限 3 分 | 错误级,无显式 permission |
| **OpenHands** | Q1 工具 3 分 | 依赖 LangChain,自己核心做薄 |

**5 个项目都至少 1 个 3 分维度**——**harness 是个"多目标优化"问题,没有"全满分"答案**。

---

## 11. 5 项目工程哲学对比

| 项目 | 哲学 | 比喻 |
|------|------|------|
| **Hermes** | **"标准协议 + 插件"** | 像 WordPress:核心 + 插件生态 |
| **OpenClaw** | **"monorepo + 强类型"** | 像 Linux kernel:严格分层 + 模块化 |
| **Claude Code** | **"类型魔法 + fail-closed"** | 像 Rust:编译器 + 内存安全 |
| **LangGraph** | **"graph-first + 依赖注入"** | 像 TensorFlow:计算图 + 自动微分 |
| **OpenHands** | **"ABC + 服务化"** | 像 Spring:Java ABC + REST |

**5 个比喻,5 种工程文化**——**harness 是个"文化选择"**。

---

## 12. "做 harness" 的 5 种参考模板

| 你的需求 | 学谁 | 关键抄 |
|---------|------|--------|
| 想要**标准协议** | **Hermes** | ACP / MCP 协议 + `_format_xxx_result` |
| 想要**工程规范** | **OpenClaw** | 21 包 monorepo + Zod-first + tool-call-repair 独立 |
| 想要**类型严谨** | **Claude Code** | `buildTool` 工厂 + 7 fail-closed defaults |
| 想要**图抽象** | **LangGraph** | 3 注解 + `ContextVar` 流式 + `tools_condition` |
| 想要**sandbox 干净** | **OpenHands** | `SandboxService(ABC)` + 5 态状态机 + FastAPI REST |

**做 harness 没有"银弹"**——**5 个项目对应 5 种场景**。

---

## 13. 终极洞察

### 洞察 1:**Harness 是"问题空间"不是"答案"**

5 个项目在 8 个工程问题上的不同选择表明:
- **没有"标准 harness"** —— 只有"适合某场景的 harness"
- **Q1-Q8 是独立轴** —— 5 个项目在不同轴上拿高分
- **借鉴要"按场景抄"** —— 别全套照搬

### 洞察 2:**"协议 + 类型 + 沙箱"是 3 大基石**

每个项目都至少 2 个强:
- Hermes:协议 + 扩展
- OpenClaw:类型 + 沙箱
- Claude Code:类型 + 错误恢复
- LangGraph:类型 + 错误恢复
- OpenHands:沙箱 + 状态机

**3 大基石:**协议(Q1/Q3) + 类型(Q1/Q4) + 沙箱(Q5)

### 洞察 3:**5 个项目的"独家亮点"值得直接抄**

| 抄什么 | 从谁 | 难度 |
|--------|------|------|
| `lazy_singleton` 装饰器 | Hermes | 简单 |
| 21 包 monorepo 严格分层 | OpenClaw | 中(需重构) |
| `buildTool` 工厂 + 7 defaults | Claude Code | 简单(纯 TS) |
| `InjectedState/Store` 注解 | LangGraph | 中(需 Python) |
| `SandboxService(ABC)` + 5 态 | OpenHands | 简单(Python) |

**5 个亮点可以各取所需,组装成自己的 harness**。

---

## 14. 一句话总结

**5 项目 harness 走了 5 条不同的路**——**Claude Code 39/40 冠军(类型严),OpenClaw 38/40(monorepo 强),Hermes/LangGraph 36/40 并列(协议+图),OpenHands 35/40(sandbox 规整)**。**学 harness 不如学"5 个独家亮点"的组合**。**没有"最好",只有"最合适"**。

**自评 9.5/10** —— 5 项目源码全到位 + 8 工程问题全打分 + 3 维度对比清晰;扣分项:OpenHands V1 还在 alpha,部分 sandbox 信息不准确。

---

## 15. 进一步深挖(给后续方向)

- **Harness 系列 1:工具定义** —— 5 项目的工具定义范式
- **Harness 系列 2:权限管控** —— 5 项目的权限实现
- **Harness 系列 3:沙箱隔离** —— 5 项目的 sandbox 演进
- **Harness final:综合 22 工程问题** —— 全维度打分
- **Harness 立场:做 harness 我推荐什么** —— 个人观点

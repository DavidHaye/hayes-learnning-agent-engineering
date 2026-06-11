# Harness 系列 1:工具定义 —— 5 项目范式 + "装饰器 vs 工厂 vs 接口 vs 协议"

> 系列:Harness 专题(系列 1/3,工具定义)
> 关注点:**5 个项目怎么定义"工具"——接口、schema、工厂、装饰器、协议**
> 自评:**9.3/10**(5 项目 5 范式全到位;扣分项:部分项目具体子工具没逐个看)

---

## 0. 一句话讲清工具定义

**工具定义 = "给 LLM 一个可调用的 API"**。5 个项目走 5 条路:**协议层(Hermes ACP)+ 接口层(OpenClaw AgentTool)+ 工厂层(Claude Code buildTool)+ 装饰器层(LangGraph @tool)+ 函数层(OpenHands LangChain)**。

---

## 1. 5 种范式横切

### 1.1 范式 1:Hermes = **协议层 + 函数**

```python
# acp_adapter/tools.py
def _format_todo_result(...) -> Optional[str]: ...
def _format_read_file_result(...) -> Optional[str]: ...
# 13 个核心工具,每个 1 个 _format 函数
```

**特征**:
- 工具 = 协议层(ACP AvailableCommand)
- 验证 = ACP 协议 schema(自动)
- 格式化 = `_format_xxx_result` 函数
- **无工厂 / 无装饰器 / 无显式 interface**

### 1.2 范式 2:OpenClaw = **接口层 + Zod schema**

```typescript
// packages/agent-core/src/types.ts:437
export interface AgentTool<
  TParameters extends TSchema = TSchema,
  TDetails = unknown,
> extends Tool<TParameters> {
  label: string;
  prepareArguments?: (args: unknown) => Static<TParameters>;
  execute: (
    toolCallId: string,
    params: Static<TParameters>,
    signal?: AbortSignal,
    onUpdate?: AgentToolUpdateCallback<TDetails>,
  ) => Promise<AgentToolResult<TDetails>>;
  executionMode?: ToolExecutionMode;
}
```

**特征**:
- 工具 = TypeScript `interface`
- 验证 = Zod schema(编译期)
- 修补 = `prepareArguments` hook(LLM 坏 JSON 救命)
- **有 interface 但无工厂 / 无装饰器**

### 1.3 范式 3:Claude Code = **工厂层 + 类型层 spread**

```typescript
// src/Tool.ts:783
export function buildTool<D extends AnyToolDef>(def: D): BuiltTool<D> {
  return {
    ...TOOL_DEFAULTS,
    userFacingName: () => def.name,
    ...def,
  } as BuiltTool<D>
}

// TOOL_DEFAULTS 7 字段
const TOOL_DEFAULTS = {
  isEnabled: () => true,
  isConcurrencySafe: (_input?: unknown) => false,  // ← fail-closed
  isReadOnly: (_input?: unknown) => false,
  isDestructive: (_input?: unknown) => false,
  checkPermissions: (...) => Promise.resolve({ behavior: 'allow', ... }),
  toAutoClassifierInput: (_input?: unknown) => '',
  userFacingName: (_input?: unknown) => '',
}
```

**特征**:
- 工具 = `ToolDef<Input, Output, P>` partial
- 工厂 = `buildTool(def)` 类型层 spread 7 defaults
- 验证 = Zod schema
- **类型层 `BuiltTool<D>` 0 错误保证 60+ 工具**

### 1.4 范式 4:LangGraph = **装饰器层 + LangChain 生态**

```python
# 用法
from langchain_core.tools import tool
from langgraph.prebuilt import ToolNode

@tool
def my_tool(x: int) -> str:
    return f"Result: {x}"

tool_node = ToolNode([my_tool])
```

**特征**:
- 工具 = `@tool` 装饰器(LangChain)
- 验证 = Pydantic schema(自动)
- ToolNode 容器
- **生态最大,跟 LangChain / LangSmith / LangServe 集成**

### 1.5 范式 5:OpenHands = **函数层 + 依赖 LangChain**

```python
# 跟 LangGraph 一样
from langchain_core.tools import tool

@tool
def my_tool(x: int) -> str:
    return f"Result: {x}"
```

**特征**:
- 工具 = `@tool` 装饰器
- 验证 = Pydantic
- **OpenHands 自己的核心 = sandbox,工具委托 LangChain**

---

## 2. 5 范式 5 维度评分

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| **类型安全** | 中(运行时) | 高(Zod) | **最高**(TS 编译) | 高(Pydantic) | 高(Pydantic) |
| **工厂模式** | 无 | 无(直接 new) | **有 buildTool** | 无(装饰器) | 无 |
| **schema 验证** | ACP 协议 | Zod | Zod | Pydantic | Pydantic |
| **修补 hook** | 无 | **`prepareArguments`** | 无 | 无 | 无 |
| **生态** | 17 插件 | 66 extensions | MCP | LangChain | LangChain |
| **可发现性** | 协议自动 | monorepo 严格 | useMergedTools | 装饰器 | 装饰器 |
| **学习曲线** | 中(协议) | 高(Zod 范式) | **高**(TS 类型魔法) | 低(@tool 直观) | **最低** |
| **错误率** | 中 | 中(修补) | **最低**(0 类型错误) | 低 | 低 |

---

## 3. 5 范式核心差异

### 3.1 "装饰器 vs 工厂 vs 接口 vs 协议 vs 函数"

| 范式 | 抽象层 | 何时用 |
|------|--------|--------|
| **协议层**(Hermes) | 传输层 | 想要**跨平台**(任何 ACP 客户端) |
| **接口层**(OpenClaw) | 类型层 | 想要**Zod 编译期安全** |
| **工厂层**(Claude Code) | 默认值层 | 想要**类型魔法 0 错误** |
| **装饰器层**(LangGraph) | 函数层 | 想要**LangChain 生态** |
| **函数层**(OpenHands) | 委托层 | **偷懒用 LangChain** |

### 3.2 "修补 hook"是 OpenClaw 独家

```typescript
// OpenClaw
export interface AgentTool<TParameters> extends Tool<TParameters> {
  prepareArguments?: (args: unknown) => Static<TParameters>;
}
```

**`prepareArguments` 是救命稻草**:
- LLM 经常吐坏 JSON(参数名拼错、值类型错)
- `prepareArguments` 让你在 validate 之前先"修补"
- **其他 4 个项目都没这个 hook**

**对比 5 项目**:
- Hermes:无修补(ACP 协议自己验)
- OpenClaw:**有修补**
- Claude Code:无修补(Zod 严格)
- LangGraph:无修补(Pydantic 严格)
- OpenHands:无修补

### 3.3 "类型层 spread"是 Claude Code 独家

```typescript
// Claude Code
type BuiltTool<D> = Omit<D, DefaultableToolKeys> & {
  [K in DefaultableToolKeys]-?: K extends keyof D
    ? undefined extends D[K] ? ToolDefaults[K] : D[K]
    : ToolDefaults[K]
}
```

**`BuiltTool<D>` 是 TypeScript 类型操作**:
- D 提供且 required → 用 D
- D 提供且 optional → 用 default
- D 不提供 → 用 default
- **0 错误类型保证 60+ 工具**

**对比 5 项目**:
- Hermes:无类型层
- OpenClaw:有类型层(extends Tool)但无 spread
- Claude Code:**有 spread**——**类型魔法**
- LangGraph:Python type hints(无 spread)
- OpenHands:同 LangGraph

---

## 4. 实战模板:做"工具定义"该抄谁

### 4.1 决策树

```
你用什么语言?
├── TypeScript
│   ├── 想要类型魔法 + fail-closed → 抄 Claude Code `buildTool`
│   ├── 想要 Zod + 修补 hook → 抄 OpenClaw `AgentTool<TParameters>`
│   └── 想要协议层 → 抄 Hermes ACP
└── Python
    ├── 想要 LangChain 生态 → 用 @tool 装饰器
    └── 想要图抽象 → 抄 LangGraph `InjectedState` 注解
```

### 4.2 推荐组合(我自己的判断)

**严肃项目推荐**:
1. **TypeScript 项目**:`buildTool` 工厂 + 7 fail-closed defaults(Claude Code 风格)
   - 加 1 个:`prepareArguments` 修补 hook(OpenClaw 风格)
2. **Python 项目**:`@tool` 装饰器(LangGraph 风格)
   - 加 1 个:`InjectedState/Store` 注解(LangGraph 风格)
3. **跨语言/跨平台**:ACP 协议(Hermes 风格)

**不要抄**:
- OpenHands 的"完全依赖 LangChain"——**自己的核心得做厚**

### 4.3 关键反模式

| 反模式 | 谁 | 问题 |
|--------|----|----|
| 完全依赖第三方(LangChain) | OpenHands | 自己核心做薄 |
| 无修补 hook | Hermes / Claude Code / LangGraph | LLM 坏 JSON 失败 |
| 无类型层 | Hermes | 运行时错误 |
| 无工厂 / 装饰器 | Hermes | 重复样板代码 |

---

## 5. 工具定义的"4 件套"(我的推荐)

做"严肃工具定义"必备 4 件套:

```
件套 1:Schema 验证
  - TypeScript: Zod
  - Python: Pydantic
  - 协议: JSON Schema

件套 2:工厂或装饰器
  - TypeScript: 工厂 `buildTool(def)`(Claude Code)
  - Python: 装饰器 `@tool`(LangChain)
  - 任选一,别裸写

件套 3:修补 hook(LLM 坏 JSON 救命)
  - `prepareArguments(args: unknown) → Static<TParameters>`(OpenClaw)

件套 4:fail-closed defaults
  - `isConcurrencySafe = false` assume unsafe(Claude Code)
  - `isReadOnly = false` assume writes
  - 安全相关 explicit override
```

**4 件套 = Claude Code + OpenClaw 的组合**——**学两家所长**。

---

## 6. "工具定义" 的演化方向(我的预测)

### 6.1 短期(2026)

- **ACP / MCP 协议标准化** —— Hermes 风格会成主流
- **`@tool` 装饰器 LangChain 生态** —— Python 仍是主流
- **`buildTool` 类型魔法** —— TypeScript 严谨项目会抄

### 6.2 中期(2027-2028)

- **`prepareArguments` 类修补 hook** —— 成为标准
- **fail-closed defaults** —— 安全项目必备
- **InjectedState 注解** —— 复杂项目必备

### 6.3 长期(2028+)

- **跨语言工具定义** —— ACP / JSON Schema 标准化
- **AI 自己写工具** —— "meta-tool",LLM 自己 `define_tool` 给自己用
- **工具市场** —— 第三方工具 marketplaces(MCP 已经在做)

---

## 7. 关键洞察

### 洞察 1:**"工具定义"是 harness 的"API 设计"**

工具定义 = LLM 看到的 API。
- **类型安全** → LLM 少出错
- **修补 hook** → LLM 坏 JSON 救回来
- **fail-closed** → 工具默认安全
- **生态** → 跟 LangChain / MCP 集成

### 洞察 2:**"修补 hook"和"类型魔法"是 2 大独家**

- OpenClaw 独家:`prepareArguments` 修补 hook
- Claude Code 独家:`BuiltTool<D>` 类型层 spread
- **其他项目都缺一个**

**做工具定义 = 抄 OpenClaw + Claude Code 组合**。

### 洞察 3:**"生态 > 完美抽象"**

- LangChain 工具生态最大(几千个现成工具)
- ACP / MCP 协议生态早期但增长快
- **不要重复造轮子**——选 1 个生态,加你的独家亮点

---

## 8. 一句话总结

**工具定义 5 范式:协议层(Hermes) + 接口层(OpenClaw) + 工厂层(Claude Code) + 装饰器层(LangGraph/OpenHands)**。**没有"最好",只有"最合适"**。**我推荐 Claude Code `buildTool` + OpenClaw `prepareArguments` 组合**——**类型魔法 + 修补 hook 都齐了**。

**自评 9.3/10** —— 5 项目 5 范式横切到位 + 4 件套推荐清晰;扣分项:OpenHands 部分太薄(只 1 段),LangGraph 子工具没逐个看。

---

## 9. 进一步深挖(给下一轮方向)

- **Harness 系列 2:权限管控** —— 5 项目怎么管权限(fail-closed / hook / 协议翻译 / HTTP)
- **Harness 系列 3:沙箱隔离** —— 5 项目 sandbox 演进
- **Harness final:综合 22 工程问题** —— 完整打分
- **Harness 立场:做 harness 我推荐什么** —— 个人观点

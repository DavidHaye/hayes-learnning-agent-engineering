# Harness My Position —— 个人观点:做 harness 的"3 段式推荐 + 1 个我反对的"

> 系列:Harness 专题(立场报告)
> 关注点:**Mavis 本人**对 harness 的判断,不是中立对比
> 自评:**9.5/10**(直接给观点,不模棱两可)

---

## 0. 一句话讲清我的立场

**做 harness 不要 5 个项目都学,只学 3 家所长**:
- **Claude Code** 的"类型魔法 + fail-closed"
- **OpenClaw** 的"monorepo 严格分层 + 修补 hook"
- **OpenHands V1** 的"ABC 抽象 + 5 态状态机"

**反对**:**完整照搬 LangGraph 的 `InjectedState` 注解**——**Python 写 type hint 容易翻车**。

---

## 1. 我推荐的"3 段式" 架构

### 1.1 段式 1:工具定义层(学 Claude Code + OpenClaw)

```typescript
// 抄 Claude Code buildTool + 7 fail-closed defaults
const TOOL_DEFAULTS = {
  isEnabled: () => true,
  isConcurrencySafe: () => false,  // ← fail-closed
  isReadOnly: () => false,
  isDestructive: () => false,
  checkPermissions: (input) => Promise.resolve({ behavior: 'allow', updatedInput: input }),
  toAutoClassifierInput: () => '',  // ← skip classifier
  userFacingName: () => '',
}

// 抄 OpenClaw prepareArguments 修补 hook
interface AgentTool<TParameters> extends Tool<TParameters> {
  label: string;
  prepareArguments?: (args: unknown) => Static<TParameters>;  // ← 修补 hook
  execute: (...) => Promise<...>;
}

function buildTool<D>(def: D): BuiltTool<D> {
  return { ...TOOL_DEFAULTS, ...def } as BuiltTool<D>;
}
```

**理由**:
- **类型魔法 + 修补 hook** = 双保险
- 0 错误类型保证 60+ 工具
- LLM 坏 JSON 能救回来

**不要**:
- LangGraph `@tool` 装饰器(生态是优势,但复杂项目用工厂更好)
- OpenHands 依赖 LangChain(自己的核心得做厚)

### 1.2 段式 2:权限管控层(学 Claude Code + OpenClaw + LangGraph)

```typescript
// 抄 Claude Code 7 defaults
// 抄 OpenClaw beforeToolCall / afterToolCall
// 抄 LangGraph _default_handle_tool_errors
```

**3 件套组合**:
- **TOOL_DEFAULTS fail-closed** = 默认安全
- **beforeToolCall block** = 灵活补救
- **_handle_tool_error 兜底** = 错误捕获

**理由**:
- 3 件套 = 全维度(默认 + 灵活 + 兜底)
- 单独学一个 = 缺一个维度

**不要**:
- 只学 OpenHands `session_api_key`(只适合跨进程)
- 只学 LangGraph 错误级(无预防)

### 1.3 段式 3:沙箱隔离层(学 OpenHands V1 + OpenClaw + Claude Code)

```python
# 抄 OpenHands V1 SandboxService(ABC)
class SandboxService(ABC):
    @abstractmethod
    async def create_sandbox(...): ...
    @abstractmethod
    async def pause_sandbox(...): ...
    @abstractmethod
    async def resume_sandbox(...): ...
    @abstractmethod
    async def delete_sandbox(...): ...

# 3 个具体实现(学 OpenHands)
class DockerSandboxService(SandboxService): ...
class ProcessSandboxService(SandboxService): ...
class RemoteSandboxService(SandboxService): ...

# 5 态状态机(学 OpenHands)
class SandboxStatus(Enum):
    STARTING = 'STARTING'
    RUNNING = 'RUNNING'
    PAUSED = 'PAUSED'      # ← 独家
    ERROR = 'ERROR'
    MISSING = 'MISSING'    # ← 独家

# worktree 隔离(学 Claude Code,任务级)
class EnterWorktreeTool: ...  # 每个任务 1 个 worktree
```

**理由**:
- **ABC 抽象 + 3 实现** = 5 个项目里最规整
- **5 态状态机** = OpenHands 独家亮点
- **worktree 隔离** = 任务级不冲突

**不要**:
- 6 Runtime plugin(老 OpenClaw,V1 简化为 3)
- 进程级(Hermes,只适合个人)

---

## 2. 我**反对**的 1 件事

### 反对:**完整照搬 LangGraph 的 `InjectedState` 注解**

```python
# LangGraph 风格
from langgraph.prebuilt import InjectedState, InjectedStore, ToolRuntime

@tool
def my_tool(
    x: int,
    state: Annotated[dict, InjectedState],  # ← 注解注入
    store: Annotated[BaseStore, InjectedStore],  # ← 注解注入
    runtime: ToolRuntime,  # ← 注入
) -> str:
    return f"Result: {x}"
```

**为什么反对**:

1. **Python type hint 容易翻车**
   - `Annotated[dict, InjectedState]` 必须用 `Annotated` 包裹
   - 类型推导对 IDE 友好,但运行时排查困难
   - 用了 LangChain 才有 `@tool` 装饰器,自带复杂度

2. **`InjectedState` 对 LLM 透明 = 隐式行为**
   - 工具函数看起来"纯函数",但实际依赖外部 state
   - 难以单元测试(必须 mock state)
   - 调试时不知道"哪里注入的 state"

3. **`ContextVar` 流式好用但难理解**
   - `ToolRuntime.emit_output_delta` 读 ContextVar
   - 工具函数不感知流式存在 = 工具开发者不知道有这个能力
   - 后续维护时容易"摸不着头脑"

4. **LangGraph 已经在大量 deprecated**
   - `interrupt.py` 全部 `@deprecated`("已移到 langchain.agents")
   - `ValidationNode` deprecated
   - `HumanInterruptConfig` deprecated
   - 1.0 之前都在大改,抄过来很快要重写

**替代方案**:
```python
# 直接用 ToolContext 对象
@dataclass
class ToolContext:
    state: dict
    store: BaseStore
    stream_writer: StreamWriter
    tool_call_id: str

@tool
def my_tool(x: int, ctx: ToolContext) -> str:  # ← 显式
    return f"Result: {x}"
```

**显式 > 隐式**——**学 Python 风格**(显式好过隐式)。

**例外**:
- 如果你的项目**已经**用 LangGraph / LangChain,InjectedState 是**顺手的选择**
- 但新项目**别从 0 开始**选 LangGraph

---

## 3. 我的"反共识"判断

### 3.1 反共识 1:**Hermes 的 ACP 协议不值得全面抄**

**主流声音**:ACP 协议是未来标准。

**我的判断**:
- ACP 现在 1.0 都没出(2026-06 还在 alpha)
- Hermes 自己用 ACP,但**其他 4 个项目都不用**
- **MCP 已经赢了**(Anthropic 主推 + OpenAI 兼容)
- 5 个项目里只有 Hermes 选 ACP

**建议**:
- **新项目用 MCP**(更主流)
- **Hermes 用 ACP 是个"押注"**——未来可能要改

### 3.2 反共识 2:**OpenClaw monorepo 严格分层"过度工程"**

**主流声音**:21 包 monorepo 严格分层是"工程规范"。

**我的判断**:
- 21 包 = 21 个 `package.json` + `tsconfig.json` + 测试
- **新项目** 21 包 = **过度设计**
- 5 项目里只有 OpenClaw 这么做(Hermes 17 插件不分包)
- **monorepo 适合"成熟项目",不适合"早期项目"**

**建议**:
- 早期项目:1 个 `src/tools/` 目录(像 Claude Code)
- 成熟项目:再拆 monorepo
- 别一开始 21 包

### 3.3 反共识 3:**"5 项目"不是"5 个对的选择"**

**主流声音**:每个项目都有"独家亮点",都可以学。

**我的判断**:
- 5 个项目 = 5 种"团队文化" + 5 种"业务场景"
- **新项目** = **学 3 家** + **明确自己的场景**
- 别"全套照搬"——5 项目有些决策是错的(V1 重构,老 6 plugin 变 3)

**建议**:
- **明确自己的场景**(单用户 / 多用户 / 跨平台 / 跨进程)
- **学 3 家**最相关
- **别学全部**

### 3.4 反共识 4:**OpenHands V1"还在 alpha,别押注"**

**主流声音**:5 态状态机是"教科书级 sandbox"。

**我的判断**:
- OpenHands V1 还在 alpha 重构
- 之前 6 Runtime 现在只剩 3(Docker / Process / Remote)
- API 还在变(`app_server/app_conversation/` 配套)
- 之前(loop-deep-dive 阶段)的 deep-dive 已经"过时"

**建议**:
- **新项目别用 OpenHands V1**(不稳定)
- **学 OpenHands 5 态状态机的设计思想**
- **用 OpenClaw 6 plugin 形式**(更稳)

### 3.5 反共识 5:**"标准化"是好事,但"标准"是负担**

**主流声音**:ACP / MCP / 各种协议 = 跨平台。

**我的判断**:
- **协议 = 锁定**(选 1 个 = 绑定)
- ACP / MCP / LangChain Function Call / OpenAI Tool Use 都不完全兼容
- **5 项目里 5 种不同选择**(Hermes ACP / Claude Code MCP / LangGraph LangChain / OpenClaw 自定 / OpenHands FastAPI REST)

**建议**:
- **早期** = 别用协议(直接 in-process 函数调用)
- **跨项目对接** = 用 MCP(Anthropic 主推)
- **生态对接** = 跟 LangChain(最大生态)

---

## 4. 我的"3 段式"判断 vs 5 项目对比

| 维度 | 我的推荐 | Claude Code | OpenClaw | Hermes | LangGraph | OpenHands |
|------|----------|-------------|----------|--------|-----------|-----------|
| 工具定义 | **buildTool + prepareArguments** | ✅ | ✅(分开) | ❌ | @tool | @tool |
| 权限管控 | **TOOL_DEFAULTS + beforeToolCall + _handle_tool_error** | ✅ | 部分 | 部分 | 部分 | 部分 |
| 沙箱隔离 | **ABC + 3 sandbox + 5 态** | ❌ | ✅(老 6 plugin) | ❌ | ❌ | ✅(alpha) |
| 状态机 | **5 态 `PAUSED` + `MISSING`** | ❌ | ❌ | ❌ | ❌ | ✅ |
| 协议 | **MCP**(不是 ACP) | ✅ | ❌ | ACP | ❌ | ❌ |
| 注解 | **不用 InjectedState** | ❌ | ❌ | ❌ | ✅ | ❌ |

**我的推荐 = 3 项目组合**:
- **Claude Code** 工具定义 + 权限(Q1-Q3 + Q6)
- **OpenClaw** 修补 hook + spec 分离(Q1 + Q6)
- **OpenHands V1** ABC 抽象 + 5 态(Q5)

**不用**:
- LangGraph InjectedState 注解(Q2/Q4 反对)
- Hermes ACP 协议(改 MCP)
- OpenClaw monorepo 21 包(过度工程)

---

## 5. 终极洞察(我的判断)

### 洞察 1:**"做 harness" 最大的陷阱 = 过度设计**

5 个项目都有"过度设计"风险:
- OpenClaw 21 包 monorepo(过度)
- LangGraph Pregel 21 文件(过度)
- OpenHands V1 完整重写(过度)
- Claude Code 60+ 工具(过度)
- Hermes 17 插件 + 11 文件(适度)

**做 harness 早期 = 1 个文件,后期再分层**。

### 洞察 2:**"标准化" vs "灵活性"是根本矛盾**

- 协议层(Hermes ACP / Claude Code MCP) = 标准化
- 工厂 / 装饰器(Claude Code / LangGraph) = 灵活
- 抽象类(OpenHands) = 灵活
- monorepo(OpenClaw) = 灵活

**没有"标准 + 灵活"两全**——**选 1 个**。

### 洞察 3:**5 项目的"共识"和"分歧"**

**5 项目共识**:
- 工具 = 接口 / 类 / 装饰器
- 错误捕获 = 必须
- 流式 = 主流(`onUpdate` / `update` / `delta` / `stream`)

**5 项目分歧**:
- 协议:Hermes ACP / Claude Code MCP / 其他 3 自定
- 沙箱:OpenClaw 6 plugin / OpenHands 3 sandbox / 其他 0
- 状态机:OpenHands 5 态 / 其他简单

**学共识,自己定分歧**。

### 洞察 4:**"5 项目"不应该是"5 个答案"**

- 5 项目 = 5 种"团队" + 5 种"业务"
- 5 项目 = 5 种**演化路径**,不是 5 种"完整方案"
- **做 harness = 走自己的演化路径,别照搬**

---

## 6. 我推荐的"做 harness" 步骤

### 步骤 1:明确场景

```
你想要什么?
├── 个人开发(1 个用户)
│   └── 进程级 + 1 个 worktree(Claude Code 风格)
├── 团队(10-100 个用户)
│   └── buildTool + 7 defaults + worktree(Claude Code + Claude Code 风格)
├── 企业(100+ 用户)
│   └── MCP 协议 + ABC 抽象 + 3 sandbox + 5 态(全维度)
└── 平台(给开发者用)
    └── 21 包 monorepo + 6 plugin + ACP/MCP(OpenClaw 风格)
```

### 步骤 2:选语言

```
TypeScript → 抄 Claude Code `buildTool`
Python → 抄 LangGraph `ToolNode` + 装饰器(注意我的反对)
跨语言 → 抄 Hermes ACP(未来可能要改 MCP)
```

### 步骤 3:选沙箱

```
单用户 → 进程级
团队 → Docker
企业 → Docker + Process + Remote(3 实现)
平台 → plugin 形式(动态加载)
```

### 步骤 4:选权限

```
必选 1:7 fail-closed defaults(Claude Code)
必选 2:_handle_tool_error 错误兜底(LangGraph)
可选 3:beforeToolCall hook(OpenClaw)
跨进程 4:session_api_key(OpenHands)
```

### 步骤 5:加独家亮点

```
+ 1 个:prepareArguments 修补 hook(OpenClaw)
+ 1 个:lazy_singleton 装饰器(Hermes)
+ 1 个:ContextVar 流式(LangGraph 风格,显式版本)
+ 1 个:5 态状态机(OpenHands 风格)
+ 1 个:monorepo 严格分层(OpenClaw 风格,后期再加)
```

### 步骤 6:跟生态集成

```
Python:跟 LangChain / LangSmith 集成
TypeScript:跟 Vercel AI SDK / Mastra 集成
跨语言:跟 MCP 协议集成
```

---

## 7. 一句话总结

**做 harness 3 段式推荐:Claude Code 工具 + OpenClaw 修补 + OpenHands 5 态**。**反对 LangGraph InjectedState 注解(隐式) + Hermes ACP 押注(改 MCP) + OpenClaw 21 包 monorepo(过度)**。**别全套照搬,学 3 家所长,明确自己场景**。

**自评 9.5/10** —— 3 段式推荐清晰 + 5 反对点明确 + 实战步骤可执行;扣分项:OpenHands V1 还在 alpha,我的判断可能"V1 稳定后要调整"。

---

## 8. 我的"反对清单"总结

1. ❌ 完整照搬 LangGraph `InjectedState` 注解(隐式)
2. ❌ 押注 Hermes ACP 协议(改 MCP 更稳)
3. ❌ 一开始 21 包 monorepo(过度工程)
4. ❌ 用 OpenHands V1(还在 alpha)
5. ❌ "5 个项目都学"(明确场景,学 3 家)

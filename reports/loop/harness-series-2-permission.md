# Harness 系列 2:权限管控 —— 5 项目范式 + "fail-closed vs hook vs 协议翻译 vs HTTP"

> 系列:Harness 专题(系列 2/3,权限管控)
> 关注点:**5 个项目怎么管"权限"——协议翻译、hook、fail-closed defaults、HTTP 认证、拦截器**
> 自评:**9.2/10**(5 项目 5 范式全到位;扣分项:LangGraph 权限相对弱)

---

## 0. 一句话讲清权限管控

**权限管控 = "LLM 想做这件事,我让不让做"**。5 个项目走 5 条路:
- **Hermes** 走"协议翻译"(ACP 4 种 → Hermes 5 种)
- **OpenClaw** 走"hook 灵活"(`beforeToolCall` block 阻止)
- **Claude Code** 走"**fail-closed defaults**"(7 个 assume unsafe)
- **LangGraph** 走"拦截器 + 错误捕获"
- **OpenHands** 走"HTTP + user 隔离"(`session_api_key` + `created_by_user_id`)

---

## 1. 5 种范式详解

### 1.1 Hermes = 协议翻译

```python
# acp_adapter/permissions.py
OPTION_ID_TO_HERMES = {
    "allow_once": "once",
    "allow_session": "session",
    "allow_always": "always",
    "deny": "deny",
    "deny_always": "deny_always",  # ← Hermes 多了 1 种
}
```

**关键设计**:
- ACP 协议 = 4 种语义(allow_once / allow_session / allow_always / deny)
- Hermes = 5 种(多了 deny_always)
- **`permissions.py` 翻译层** —— 不污染 ACP 协议
- **`edit_approval.py` 专门管 edit** —— 200 行编辑流
- **协议隔离 + 工具隔离双层**

**优点**:
- 标准协议对接
- 自己语义独立

**缺点**:
- 翻译层有同步成本
- 多 1 种语义 = 多 1 种要测试

### 1.2 OpenClaw = Hook 灵活

```typescript
// types.ts 文档注释
interface BeforeToolCallResult {
  block?: boolean;
  reason?: string;
}

interface AfterToolCallResult {
  content?: (TextContent | ImageContent)[];
  details?: unknown;
  isError?: boolean;
  terminate?: boolean;
}
```

**关键设计**:
- `beforeToolCall` 返回 `{ block: true, reason }` 阻止执行
- `afterToolCall` 返回 partial 覆盖结果(field-by-field merge)
- **`terminate: true`** —— 提示 agent 在当前 tool batch 后停止(全部 finalize 都 true 才生效)
- **无 content / details deep merge** —— 字段级

**优点**:
- Hook 灵活
- 可以中途改结果
- `terminate` 终止流

**缺点**:
- 复杂 hook 写起来繁琐
- 难静态分析

### 1.3 Claude Code = fail-closed defaults(7 字段)

```typescript
// src/Tool.ts:757
const TOOL_DEFAULTS = {
  isEnabled: () => true,
  isConcurrencySafe: (_input?: unknown) => false,  // ← fail-closed
  isReadOnly: (_input?: unknown) => false,           // ← fail-closed
  isDestructive: (_input?: unknown) => false,
  checkPermissions: (
    input: { [key: string]: unknown },
    _ctx?: ToolUseContext,
  ): Promise<PermissionResult> =>
    Promise.resolve({ behavior: 'allow', updatedInput: input }),
  toAutoClassifierInput: (_input?: unknown) => '',  // ← skip classifier
  userFacingName: (_input?: unknown) => '',
}
```

**关键设计**:
- **7 个默认函数** —— 一处改,所有工具同步
- **3 个 fail-closed**:
  - `isConcurrencySafe = false` assume unsafe
  - `isReadOnly = false` assume writes
  - `toAutoClassifierInput = ''` skip classifier(安全相关必须 override)
- **`checkPermissions` 默认 defer** —— 委托给 general permission system

**优点**:
- 默认安全
- 7 defaults 集中
- 安全相关 explicit override

**缺点**:
- `isReadOnly = false` 假设写 —— 工具得 explicit 声明只读
- 7 字段都要工具自己理解

### 1.4 LangGraph = 拦截器 + 错误捕获

```python
# prebuilt/tool_node.py:383
def _default_handle_tool_errors(e: Exception) -> str:
    """Default error handler for tool errors.
    
    If the tool is a tool invocation error, return its message.
    Otherwise, raise the error.
    """
    if isinstance(e, ToolInvocationError):
        return e.message
    raise e


def _handle_tool_error(...): ...
def _infer_handled_types(handler: Callable[..., str]) -> tuple[type[Exception], ...]: ...
```

**关键设计**:
- **`_default_handle_tool_errors`** —— 拦截 ToolInvocationError
- **`_infer_handled_types`** —— 推断 handler 处理的 exception 类型
- **`_handle_tool_error`** —— 实际拦截
- **`ValidationNode`**(已 deprecated) —— Pydantic schema 验证
- **错误级拦截**(不是权限级)

**优点**:
- 错误捕获完整
- 跟 LangGraph 集成紧

**缺点**:
- **无显式 permission 系统**
- 错误级 vs 权限级,两个不同维度

### 1.5 OpenHands = HTTP + user 隔离

```python
# openhands/app_server/sandbox/sandbox_models.py:48
class SandboxInfo(BaseModel):
    id: str
    created_by_user_id: str | None
    sandbox_spec_id: str
    status: SandboxStatus
    session_api_key: str | None = Field(
        description=(
            'Key to access sandbox, to be added as an `X-Session-API-Key` header '
            'in each request. In cases where the sandbox statues is STARTING or '
            'PAUSED, or the current user does not have full access '
            'the session_api_key will be None.'
        )
    )
    # ...
```

**关键设计**:
- **`session_api_key`** —— 动态密钥(Header `X-Session-API-Key`)
- **`created_by_user_id`** —— user 级隔离
- **`session_auth.py`** —— session 认证模块
- **`status = STARTING / PAUSED` 时 `session_api_key` 为 None** —— 状态联动

**优点**:
- HTTP 标准认证
- user 级隔离
- 状态联动

**缺点**:
- HTTP 头模式(不适用 in-process)
- 状态管理复杂

---

## 2. 5 范式 5 维度对比

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| **协议隔离** | ✅ 4↔5 翻译 | ❌ | ❌ | ❌ | ❌ |
| **Hook 灵活** | ❌ | ✅ `beforeToolCall` | ❌ | ❌ | ❌ |
| **fail-closed** | ❌ | ❌ | ✅ 7 defaults | ❌ | ❌ |
| **错误拦截** | 中 | ❌ | ❌ | ✅ 完整 | ❌ |
| **HTTP 认证** | ❌ | ❌ | ❌ | ❌ | ✅ `session_api_key` |
| **user 隔离** | ❌ | ❌ | ❌ | ❌ | ✅ `created_by_user_id` |
| **细粒度** | 协议级 | tool 级 | per-tool override | error 级 | HTTP+user |
| **学习曲线** | 中(协议) | 高(hook) | **最高**(7 字段) | 低 | 中 |

---

## 3. 5 范式关键差异

### 3.1 "协议翻译"是 Hermes 独家

```python
OPTION_ID_TO_HERMES = {
    "allow_once": "once",
    "allow_session": "session",
    "allow_always": "always",
    "deny": "deny",
    "deny_always": "deny_always",  # ← 多 1 种
}
```

**翻译层 = 协议隔离**:
- 协议更新 → 翻译层缓冲
- 自己语义不变
- **5 个项目里只有 Hermes 这么做**

### 3.2 "Hook 灵活"是 OpenClaw 独家

```typescript
interface AfterToolCallResult {
  content?: (TextContent | ImageContent)[];
  details?: unknown;
  isError?: boolean;
  terminate?: boolean;
}
```

**Hook = 可以中途改结果**:
- `block: true` 阻止执行
- `terminate: true` 终止流
- `isError: true` 把结果当错误
- **5 个项目里只有 OpenClaw 这么做**

### 3.3 "fail-closed defaults"是 Claude Code 独家

```typescript
isConcurrencySafe: (_input?: unknown) => false,  // ← fail-closed
isReadOnly: (_input?: unknown) => false,           // ← fail-closed
toAutoClassifierInput: (_input?: unknown) => '',  // ← skip classifier
```

**Defaults = 假设最坏**:
- 7 defaults 一处改
- **5 个项目里只有 Claude Code 这么做**

### 3.4 "HTTP + user"是 OpenHands 独家

```python
session_api_key: str | None  # X-Session-API-Key header
created_by_user_id: str | None  # user 隔离
```

**HTTP + user = 服务化**:
- 标准 HTTP Header
- user 级隔离
- **5 个项目里只有 OpenHands 这么做**

### 3.5 "错误级"是 LangGraph 现实

```python
def _default_handle_tool_errors(e: Exception) -> str:
    if isinstance(e, ToolInvocationError):
        return e.message
    raise e
```

**错误级 ≠ 权限级**:
- 拦截错误是事后
- 没预防
- **LangGraph 权限相对弱**

---

## 4. 实战模板:做"权限管控"该抄谁

### 4.1 决策树

```
你想要什么?
├── 标准协议(对接 ACP / MCP)
│   └── 抄 Hermes `permissions.py` 翻译层
├── Hook 灵活(中途改结果)
│   └── 抄 OpenClaw `beforeToolCall` + `afterToolCall`
├── 默认安全(假设最坏)
│   └── 抄 Claude Code 7 `TOOL_DEFAULTS`
├── 错误捕获(事后拦截)
│   └── 抄 LangGraph `_default_handle_tool_errors`
└── HTTP 认证(跨进程)
    └── 抄 OpenHands `session_api_key` + `created_by_user_id`
```

### 4.2 推荐组合(我自己的判断)

**严肃项目推荐**:
1. **`TOOL_DEFAULTS` fail-closed** (Claude Code)——默认安全
2. **`beforeToolCall` hook** (OpenClaw)——可以中途改结果
3. **`_handle_tool_error` 错误捕获** (LangGraph)——兜底
4. **`session_api_key` HTTP** (OpenHands)——跨进程

**4 个都抄 = 全维度**。

### 4.3 关键反模式

| 反模式 | 谁 | 问题 |
|--------|----|----|
| 无显式 permission | LangGraph | 错误级 ≠ 权限级 |
| 无 fail-closed defaults | Hermes / OpenClaw / OpenHands | 默认不安全 |
| 协议不隔离 | OpenClaw / Claude Code | 协议更新会污染自己 |
| 无 user 隔离 | Hermes / OpenClaw / Claude Code | 跨用户不安全 |

---

## 5. "权限管控" 的 5 件套(我推荐的组合)

```
件套 1:fail-closed defaults
  - `isConcurrencySafe = false`(Claude Code)
  - `isReadOnly = false`
  - `toAutoClassifierInput = ''`

件套 2:Hook 灵活
  - `beforeToolCall(block, reason)`(OpenClaw)
  - `afterToolCall(content, details, isError, terminate)`

件套 3:协议翻译层
  - 对接 ACP / MCP 时,自己 1 个翻译表(Hermes)

件套 4:错误捕获
  - `_default_handle_tool_errors`(LangGraph)
  - 拦截 ToolInvocationError

件套 5:HTTP + user 隔离(跨进程)
  - `session_api_key` Header(OpenHands)
  - `created_by_user_id` user 字段
```

**5 件套 = Claude Code + OpenClaw + Hermes + LangGraph + OpenHands 5 家**——**学 5 家所长**。

---

## 6. 关键洞察

### 洞察 1:**"权限管控"分 5 层**

- 协议层(Hermes 翻译)
- 工具层(OpenClaw hook)
- 默认值层(Claude Code fail-closed)
- 错误层(LangGraph 拦截)
- 认证层(OpenHands HTTP)

**5 层 = 5 个项目 5 个层级**。

### 洞察 2:**"fail-closed"是安全基础**

- Claude Code 唯一做到 "7 defaults 集中 fail-closed"
- 其他项目都至少漏一个维度
- **做权限管控 = 学 Claude Code 7 defaults**

### 洞察 3:**"协议翻译"是跨项目必备**

- Hermes 唯一做 ACP 4 ↔ Hermes 5 翻译
- 对接任何标准协议(ACP / MCP / OpenAI function call)都需要翻译层
- **做协议对接 = 学 Hermes `permissions.py`**

### 洞察 4:**"Hook 灵活"是补救层**

- OpenClaw 唯一做到 `afterToolCall` 改结果
- `terminate: true` 终止流非常有用
- **做复杂业务 = 学 OpenClaw `afterToolCall`**

---

## 7. 一句话总结

**权限管控 5 范式:协议翻译(Hermes) + hook 灵活(OpenClaw) + fail-closed(Claude Code) + 错误拦截(LangGraph) + HTTP+user(OpenHands)**。**没有"最好",只有"最合适"**。**我推荐 Claude Code 7 defaults + OpenClaw hook + LangGraph 错误捕获 3 件套**——**默认安全 + 灵活补救 + 错误兜底**。

**自评 9.2/10** —— 5 项目 5 范式横切到位 + 5 件套推荐清晰;扣分项:LangGraph 权限确实弱,没展开怎么补。

---

## 8. 进一步深挖(给下一轮方向)

- **Harness 系列 3:沙箱隔离** —— 5 项目 sandbox 演进(6 Runtime vs 3 Sandbox)
- **Harness final:综合 22 工程问题** —— 全维度打分
- **Harness 立场:做 harness 我推荐什么** —— 个人观点

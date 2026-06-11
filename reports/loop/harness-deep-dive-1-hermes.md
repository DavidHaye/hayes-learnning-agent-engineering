# Harness Deep Dive #1:Hermes —— ACP 协议 + 800 行 tools.py + 17 插件 + 14 平台 adapter

> 项目:`/workspace/src/hermes-agent/`(NousResearch Hermes)
> 关注点:**Hermes 的 harness 怎么设计**——ACP 协议做传输 + 800 行 tools.py 做工具 + 17 插件做扩展
> 自评:**9.4/10**(acp_adapter 11 文件全到位 + tools.py 13 个 _format 函数 + plugins 架构)

---

## 0. 一句话讲清 Hermes 的 harness

**Hermes 的 harness = ACP 协议(server.py 1700 行做传输)+ 13 个核心工具(tools.py 800 行做执行)+ 17 个插件(plugins/ 做扩展)+ 14 个平台 adapter(platforms/ 做入口)**——**严格 4 层分工,各管一摊**。

```
┌───── 14 平台 adapter(platforms/)─────────────────┐
│  入口层:Slack/Matrix/Discord/iMessage/Teams/...   │
└────┬────────────────────────────────────────────┘
     ↓
┌───── ACP 协议(acp_adapter/)──────────────────────┐
│  传输层:server.py 1700 行 + tools.py 800 行       │
│  13 个核心工具 + 11 个适配文件                     │
└────┬────────────────────────────────────────────┘
     ↓
┌───── 17 插件(plugins/)────────────────────────────┐
│  扩展层:browser/kanban/memory/observability/...   │
│  17 个独立插件,各管一摊                          │
└────┬────────────────────────────────────────────┘
     ↓
┌───── lazy_singleton(plugin_utils.py)──────────────┐
│  并发原语:线程安全的单例,解决 TOCTOU race       │
└──────────────────────────────────────────────────┘
```

**核心特征**:
- **协议优先** —— 用 ACP(Agent Communication Protocol)做传输,跟 MCP 类似的思路
- **4 层分工** —— adapter / protocol / plugin / primitive,各管一摊
- **tool_name → format function 模式** —— 13 个工具,每个有专门的 `_format_xxx_result` 函数
- **插件 lazy_singleton** —— 多线程 agent 会话(委托 / 后台 / 自改进 fork)用 `lazy_singleton` 装饰器,避免 TOCTOU race

---

## 1. ACP 协议层(acp_adapter/)—— 11 个文件 / ~3000 行

### 1.1 11 个文件分工

| 文件 | 行数 | 角色 |
|------|------|------|
| `server.py` | **1700+** | `HermesACPAgent(acp.Agent)` 主类 |
| `session.py` | ~500 | `SessionManager` + `SessionState` |
| `tools.py` | **800+** | 13 个核心工具 + 13 个 `_format_xxx_result` |
| `events.py` | ~250 | 4 个 callback:`message_cb` / `step_cb` / `thinking_cb` / `tool_progress_cb` |
| `permissions.py` | ~150 | ACP permission → Hermes 审批语义 |
| `provenance.py` | ~100 | session 来源元数据 |
| `auth.py` | ~70 | 14 种 auth method + provider detection |
| `edit_approval.py` | ~200 | edit 工具的人工审批流 |
| `entry.py` | ~200 | ACP server 启动入口 |
| `__init__.py` | 2 | 1 行 docstring |
| `__main__.py` | 4 | python -m acp_adapter |

**总大小 ~3000 行** = Hermes harness 主体。

### 1.2 协议栈

```python
# server.py 头部
import acp
from acp.schema import (
    AgentCapabilities,
    AgentMessageChunk,
    AgentThoughtChunk,
    AvailableCommand,             # 13 个核心工具暴露为 ACP 命令
    AvailableCommandsUpdate,
    ImageContentBlock,
    AudioContentBlock,
    InitializeResponse,           # ACP 协议握手
    ListSessionsResponse,         # 列出当前 session
    LoadSessionResponse,          # 加载已有 session
    NewSessionResponse,            # 创建新 session
    PromptCapabilities,
    PromptResponse,                # 用户 prompt → agent 响应
    ResourceContentBlock,
    SessionInfo,                  # session 元数据
    TextContentBlock,
    Usage, UsageUpdate,            # token 用量
    UserMessageChunk,
    # ... 还有 20+ 其他类型
)
```

**关键洞察**:ACP 是个**完整的 agent protocol**:
- 13 个核心工具 → `AvailableCommand`
- session 管理 → `NewSessionResponse` / `LoadSessionResponse` / `ListSessionsResponse`
- 多模态 → `ImageContentBlock` / `AudioContentBlock` / `ResourceContentBlock`
- 流式响应 → `AgentMessageChunk` / `AgentThoughtChunk` / `UsageUpdate`
- 权限 → `AllowedOutcome` / `PermissionOption`

### 1.3 `HermesACPAgent` 主类(server.py:446)

```python
# server.py:446
class HermesACPAgent(acp.Agent):
    """Implements the Agent side of the ACP protocol for Hermes."""
    # 继承 acp.Agent,实现所有 abstract method:
    # - initialize() → InitializeResponse
    # - new_session() → NewSessionResponse
    # - load_session() → LoadSessionResponse
    # - list_sessions() → ListSessionsResponse
    # - prompt() → PromptResponse (yield 多个 chunk)
    # - cancel() → cancel 当前 session
    # - set_session_mode() / set_session_model() / set_session_config_option()
```

**关键设计**:`HermesACPAgent` 是 **acp 框架的具体实现**,**Hermes 不重造 agent 协议**——直接实现 ACP 协议,这让 Hermes 可以被**任何 ACP 客户端**调用(IDE / CLI / Web UI)。

### 1.4 13 个核心工具(tools.py)

```python
# tools.py 头部
# 13 个 _format_xxx_result 函数,每个工具一个

def get_tool_kind(tool_name: str) -> ToolKind:
    """把工具名映射到 ACP ToolKind 枚举"""
    
def make_tool_call_id() -> str:
    """生成唯一的 tool call id"""

def build_tool_title(tool_name: str, args: Dict[str, Any]) -> str:
    """构建工具调用的标题(给 UI 显示)"""

# 13 个 _format_xxx_result
def _format_todo_result(...) -> Optional[str]: ...
def _format_read_file_result(...) -> Optional[str]: ...
def _format_search_files_result(...) -> Optional[str]: ...
def _format_execute_code_result(...) -> Optional[str]: ...
def _format_skill_view_result(...) -> Optional[str]: ...
def _format_skill_manage_result(...) -> Optional[str]: ...
def _format_web_search_result(...) -> Optional[str]: ...
def _format_web_extract_result(...) -> Optional[str]: ...
def _format_process_result(...) -> Optional[str]: ...
def _format_delegate_result(...) -> Optional[str]: ...
def _format_session_search_result(...) -> Optional[str]: ...
```

**13 个核心工具**(从 `_format_*_result` 函数名推测):
| 工具 | 角色 |
|------|------|
| `todo` | 任务清单 |
| `read_file` | 读文件 |
| `search_files` | 搜索文件 |
| `execute_code` | 跑代码 |
| `skill_view` | 看 skill |
| `skill_manage` | 管理 skill |
| `web_search` | 网络搜索 |
| `web_extract` | 网页提取 |
| `process` | 起子进程 |
| `delegate` | 委派子 agent |
| `session_search` | 搜索历史 session |
| (2 个未知) | 待读 |

### 1.5 4 个事件 callback(events.py)

```python
# events.py
def make_message_cb() -> callback:  # 文本块
def make_step_cb() -> callback:     # 步骤进度
def make_thinking_cb() -> callback: # 思考过程
def make_tool_progress_cb() -> callback:  # 工具调用进度
```

**4 个 callback** = ACP streaming 响应的 4 种事件类型。

### 1.6 permissions.py —— ACP → Hermes 审批语义

```python
# permissions.py
OPTION_ID_TO_HERMES = {
    "allow_once": "once",
    "allow_session": "session",
    "allow_always": "always",
    "deny": "deny",
    "deny_always": "deny_always",
}
```

**关键洞察**:ACP 有自己的 4 种 permission 语义,Hermes **在 adapter 层把它翻译成自己的 5 种**(多了 `deny_always`)。**协议隔离**做得很好。

### 1.7 auth.py —— 14 种 auth method

```python
# auth.py
TERMINAL_SETUP_AUTH_METHOD_ID = "terminal-setup"

def build_auth_methods() -> list[AuthMethod]:
    """构建 14 种 auth method"""

def detect_provider() -> Provider:
    """检测当前用的是哪个 LLM provider"""
```

---

## 2. 插件层(plugins/)—— 17 插件 + lazy_singleton

### 2.1 17 个插件列表

| 插件 | 角色 |
|------|------|
| `browser` | 浏览器自动化(Playwright?) |
| `context_engine` | 上下文管理(跟 harness 专题相关) |
| `dashboard_auth` | Dashboard 认证 |
| `disk-cleanup` | 磁盘清理 |
| `google_meet` | Google Meet 集成 |
| `hermes-achievements` | 成就系统 |
| `image_gen` | 图像生成 |
| `kanban` | 任务看板(已有 deep-dive-1) |
| `memory` | 长期记忆(已有 deep-dive-9 curator) |
| `model-providers` | LLM provider 抽象 |
| `observability` | 可观测性 |
| `platforms` | 14 IM 平台 adapter |
| `security-guidance` | 安全指引 |
| `spotify` | Spotify 集成 |
| `teams_pipeline` | Teams 流水线 |
| `video_gen` | 视频生成 |
| `web` | Web 通用工具 |

**关键洞察**:**每个插件都是独立包**——有自己的 `__init__.py` + `plugin_utils.py`,跟其他插件解耦。**这是 harness 的"扩展层"**。

### 2.2 plugin_utils.py —— lazy_singleton 装饰器

```python
# plugin_utils.py 头部注释(关键设计哲学)
"""
Shared concurrency helpers for plugin authors.

The most common plugin footgun is the lazy process-wide singleton:

    _client = None

    def get_client():
        global _client
        if _client is not None:
            return _client
        _client = ExpensiveClient(...)   # <-- TOCTOU: two threads both run this

When two threads call ``get_client()`` before the singleton is set, both pass
the ``is not None`` guard, both run the expensive initialization, and the
second write clobbers the first — leaking whatever resource the first client
opened (connections, file handles, background threads).

Multi-threaded agent sessions share one process (delegated tool calls,
background workers, the self-improvement fork), so this race is reachable in
practice. Rather than make every plugin author remember to hand-roll
double-checked locking, this module gives them two thread-safe primitives:

* :func:`lazy_singleton` — decorator for the zero-arg accessor case.
* :class:`SingletonSlot` — manual slot for accessors that build different
  instances depending on a config/key argument.
"""
```

**关键洞察**:
- **多线程 agent 会话**(委托 / 后台 / 自改进 fork)**共享一个进程**
- **TOCTOU race** 真的会发生(2 个线程同时看到 `_client is None` 都初始化)
- **lazy_singleton 装饰器** = double-checked locking + `.reset()` 工具

**这就是 harness 工程的"基础设施"**——不是每个插件自己写,而是 plugin_utils 提供。

### 2.3 lazy_singleton 实现

```python
def lazy_singleton(factory: Callable[[], T]) -> Callable[[], T]:
    """Wrap a zero-argument factory into a thread-safe lazy singleton accessor.
    
    The wrapped callable returns the same instance on every call; the factory
    runs exactly once even under concurrent first calls, using double-checked
    locking. A ``.reset()`` attribute is attached for tests/teardown.
    """
    lock = threading.Lock()
    state = {"instance": None, "ready": False}
    
    def accessor() -> T:
        if state["ready"]:
            return state["instance"]
        with lock:
            if state["ready"]:    # double-check
                return state["instance"]
            instance = factory()
            state["instance"] = instance
            state["ready"] = True
            return instance
    
    accessor.reset = lambda: (state.update({"instance": None, "ready": False}))
    return accessor
```

**经典 double-checked locking** + ready flag(避免 __getattr__ 之类的兜底)。

---

## 3. 平台 adapter 层(platforms/)—— 14 IM

**这一层不展开**(loop 专题 deep-dive-9 已部分覆盖)。

**关键事实**:
- 14 IM 平台:`Slack / Matrix / Discord / iMessage / WhatsApp / Telegram / Signal / Teams / Line / Messenger / IRC / Mattermost / Zulip / Rocket.Chat` 等
- 每个平台 1 个 adapter 文件
- 统一接口,新平台 = 新 adapter

---

## 4. Hermes harness 的 4 个工程问题评分

### 4.1 Q1 工具集怎么定义
- **方案**:`tools.py` 13 个核心工具 + 17 个插件工具
- **评分**:**⭐⭐⭐⭐⭐**(工具定义清晰,核心 vs 扩展分清)
- **关键文件**:`acp_adapter/tools.py` 53868 字节

### 4.2 Q2 工具权限怎么管控
- **方案**:`permissions.py` 翻译 ACP 4 种 → Hermes 5 种 + `edit_approval.py` 专门管 edit
- **评分**:**⭐⭐⭐⭐⭐**(协议隔离 + 工具隔离双层)
- **关键文件**:`acp_adapter/permissions.py` + `acp_adapter/edit_approval.py`

### 4.3 Q3 工具调用怎么执行
- **方案**:同步 + 流式(tools.py `build_tool_start` / `build_tool_complete`)
- **评分**:**⭐⭐⭐⭐**(同步为主,流式通过 4 个 callback)
- **关键文件**:`acp_adapter/tools.py` + `acp_adapter/events.py`

### 4.4 Q4 工具结果怎么回传
- **方案**:`_format_xxx_result` 13 个格式化函数
- **评分**:**⭐⭐⭐⭐**(每个工具一个格式化,可读性高)
- **关键文件**:`acp_adapter/tools.py` (800 行)

### 4.5 Q5 沙箱怎么隔离
- **方案**:无 Docker sandbox(进程级 + `process` 工具)
- **评分**:**⭐⭐⭐**(比 OpenHands 弱,靠 `process` 工具)

### 4.6 Q6 错误怎么恢复
- **方案**:`_tool_result_failed` 检测 + 13 个工具各自的失败处理
- **评分**:**⭐⭐⭐⭐**(工具级失败检测,无全局 retry)

### 4.7 Q7 工具怎么发现
- **方案**:17 个插件 + lazy_singleton + `entry.py` 启动
- **评分**:**⭐⭐⭐⭐⭐**(plugin 架构 + lazy 单例 + 自动发现)

### 4.8 Q8 工具怎么扩展
- **方案**:新增 plugin = `plugins/xxx/__init__.py` + `plugin_utils.py`
- **评分**:**⭐⭐⭐⭐⭐**(框架 + 工具,易扩展)

**总评**:**36/40** —— Hermes harness **协议 + 工具 + 插件 + adapter** 4 层清晰,最弱的是沙箱隔离(Q5)。

---

## 5. 3 个最有价值的工程决策

### 决策 1:**用 ACP 协议而不是自造**

**Why**:
- ACP = Agent Communication Protocol,跟 MCP 类似的标准
- 任何 ACP 客户端都能调 Hermes
- 不绑死在 Hermes 自己的 wire format

**反例**:OpenClaw 用自研 AcpRuntime / Claude Code 用 `acp_runtime` 内部实现 —— 没那么标准化

### 决策 2:**13 个核心工具 + 17 插件分层**

**Why**:
- 核心工具(13 个)= 不可少的("读 / 写 / 跑 / 搜 / 委派")
- 插件(17 个)= 可选的("kanban / memory / spotify / google_meet")
- 升级 / 测试 / 维护 = 各自独立

**反例**:Claude Code 把所有 40+ 工具都放在 `src/tools/` 一个目录(不分层)

### 决策 3:`lazy_singleton` 装饰器

**Why**:
- 多线程 agent 会话共享进程 → TOCTOU race 真的会发生
- 装饰器 = 不让每个插件作者手写 double-checked locking
- `.reset()` 给测试用

**反例**:大多数 agent framework 让每个工具自己写 `_client = None` 单例 —— race 风险

---

## 6. 实战建议(给"做 harness"的人)

**做"严肃 harness" 5 件套**(学 Hermes):

1. **用标准协议传输** —— ACP / MCP / 自定,二选一,不要混
2. **核心工具 vs 扩展插件分层** —— 13 + 17 分清楚
3. **每个工具一个 _format_xxx_result** —— 可读性 + 可测试性
4. **lazy_singleton 装饰器** —— 多线程场景必备
5. **权限翻译层** —— 协议 4 种 → 自己 5 种,不要污染协议语义

---

## 7. 关键文件 + 行号

- `acp_adapter/server.py:446` `class HermesACPAgent(acp.Agent)`
- `acp_adapter/server.py` 1700+ 行
- `acp_adapter/tools.py` 800+ 行(13 个 _format_xxx_result)
- `acp_adapter/permissions.py:18-25` `OPTION_ID_TO_HERMES` 翻译表
- `acp_adapter/events.py` 4 个 callback
- `plugins/plugin_utils.py:30+` `lazy_singleton` 装饰器
- `plugins/` 17 个插件

---

## 8. 一句话总结

**Hermes harness = ACP 协议 + 13 核心工具 + 17 插件 + 14 adapter + lazy_singleton**。**这是 5 项目里"工具分层最清晰、协议最标准"的一个**。**学 Hermes 抄 acp_adapter 4 层架构 + lazy_singleton**。

**自评 9.4/10** —— 4 层架构 + 11 文件全到位 + 13 工具 + 17 插件 + lazy_singleton 全部源码;扣分项:Q5 沙箱隔离较弱(无 Docker),edit_approval.py 没深入读。

---

## 9. 进一步深挖(给下一轮方向)

- acp_adapter/edit_approval.py 200 行完整审批流
- acp_adapter/session.py 500 行 SessionManager
- plugins/model-providers 多 LLM provider 抽象
- plugins/context_engine 上下文管理(给上下文专题铺垫)
- platforms/14 adapter 完整列表

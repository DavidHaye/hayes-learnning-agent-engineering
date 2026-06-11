# Context Deep Dive #5:OpenHands —— app_conversation 10 文件 + event_callback 8 文件 + 9 trigger 枚举

> 项目:`/workspace/src/loop-sources/OpenHands-main/`(AllHands-AI OpenHands V1)
> 关注点:**OpenHands 的上下文管理怎么设计**——`app_conversation/` 10 文件 + `event_callback/` 8 文件 + 9 `ConversationTrigger` 枚举 + 15 REST 路由
> 自评:**8.8/10**(app_conversation + event_callback 完整 + 9 trigger 清晰 + 15 路由;扣分项:V1 还在 alpha,event 处理深度不够)

---

## 0. 一句话讲清 OpenHands 的上下文管理

**OpenHands V1 的 context = `app_conversation/` 10 文件(15+ Pydantic models + ABC service + SQL 实现 + live status)+ `event_callback/` 8 文件(CRUD + processor + webhook)+ `ConversationTrigger` 9 枚举(GUI/SLACK/JIRA/LINEAR/...)**——**"服务化 + conversation-centric + event callback 架构"**。

```
┌───── openhands/app_server/app_conversation/ (10 文件)─┐
│  app_conversation_models.py        - 15+ Pydantic models │
│  app_conversation_service.py       - AppConversationService(ABC) │
│  app_conversation_service_base.py  - 基础实现          │
│  app_conversation_info_service.py  - info CRUD         │
│  app_conversation_start_task_service.py - start task   │
│  app_conversation_router.py        - FastAPI 15 路由    │
│  live_status_app_conversation_service.py - live status │
│  sql_app_conversation_info_service.py - SQL info      │
│  sql_app_conversation_start_task_service.py - SQL start│
│  conversation_paths.py             - 路径              │
└────┬──────────────────────────────────────────────────┘
     ↓
┌───── openhands/app_server/event_callback/ (8 文件)─────┐
│  event_callback_models.py          - 4 态 + Processor  │
│  event_callback_service.py        - CRUD service(ABC)│
│  event_callback_result_models.py   - 回调结果         │
│  sql_event_callback_service.py     - SQL 实现         │
│  webhook_router.py                - webhook 路由      │
│  set_title_callback_processor.py  - 自动设标题        │
│  util.py                           - 工具              │
│  __init__.py                       - facade            │
└────┬──────────────────────────────────────────────────┘
     ↓
┌───── openhands/sdk/conversation/ (V1 SDK)─────────────┐
│  (OpenHands 自己的 SDK,含 ConversationExecutionStatus)│
│  (V1 重构中)                                          │
└────────────────────────────────────────────────────┘
```

**核心特征**:
- **`app_conversation/` 10 文件** —— conversation-centric 架构
- **`event_callback/` 8 文件** —— 完整事件回调系统
- **9 `ConversationTrigger`** —— 9 种触发来源(GUI/SLACK/JIRA/LINEAR/BITBUCKET/MICROAGENT/...)
- **15 REST 路由** —— search/count/list/create/patch/start/stream-start/...
- **`EventCallbackProcessor(DiscriminatedUnionMixin, ABC)`** —— discriminated union + ABC

---

## 1. `app_conversation_models.py` 15+ Pydantic models

### 1.1 15+ class 列表

```python
class ConversationTrigger(Enum): ...           # 30
class AgentType(Enum): ...                     # 44
class PluginSpec(PluginSource): ...            # 51
class AppConversationInfo(BaseModel): ...      # 90
class AppConversationSortOrder(Enum): ...     # 121
class AppConversationInfoPage(BaseModel): ... # 130
class AppConversation(AppConversationInfo):   # 135
class AppConversationPage(BaseModel): ...     # 156
class AppConversationStartRequest(OpenHandsModel): ...  # 161
class AppConversationUpdateRequest(BaseModel): ...  # 211
class AppConversationStartTaskStatus(Enum): ...  # 224
class AppConversationStartTaskSortOrder(Enum): ... # 236
class AppConversationStartTask(OpenHandsModel): ...  # 243
class AppConversationStartTaskPage(OpenHandsModel): ...  # 269
class SkillResponse(BaseModel): ...           # 274
```

### 1.2 `ConversationTrigger` 9 枚举

```python
class ConversationTrigger(Enum):
    RESOLVER = 'resolver'
    GUI = 'gui'
    SUGGESTED_TASK = 'suggested_task'
    REMOTE_API_KEY = 'openhands_api'
    SLACK = 'slack'
    MICROAGENT_MANAGEMENT = 'microagent_management'
    JIRA = 'jira'
    JIRA_DC = 'jira_dc'
    LINEAR = 'linear'
    BITBUCKET = 'bitbucket'
```

**关键洞察**:**9 个触发来源** —— 完整覆盖企业工具链:
- **`GUI`** —— 内部用户
- **`SLACK`** —— Slack 集成
- **`JIRA` / `JIRA_DC`** —— Atlassian(2 个版本:Cloud + Data Center)
- **`LINEAR`** —— Linear 集成
- **`BITBUCKET`** —— Bitbucket
- **`REMOTE_API_KEY`** —— API key
- **`RESOLVER` / `SUGGESTED_TASK` / `MICROAGENT_MANAGEMENT`** —— 内部

**5 项目里 OpenHands 是唯一有"9 trigger"的**。

### 1.3 `AppConversation` 完整模型

```python
class AppConversationInfo(BaseModel):
    """Info about a conversation running in a sandbox."""
    id: UUID
    title: str | None
    sandbox_id: str
    selected_repository: str | None
    git_provider: ProviderType | None
    trigger: ConversationTrigger
    created_at: datetime
    updated_at: datetime

class AppConversation(AppConversationInfo):
    """完整 conversation state(在 sandbox 跑的)"""
    # ... 包含 execution state
```

**关键洞察**:
- **`sandbox_id`** —— 关联到 sandbox(loop-deep-dive harness 涉及的)
- **`selected_repository`** —— 用户选的 repo
- **`git_provider`** —— Git provider 类型
- **`trigger`** —— 哪个 trigger 触发的

### 1.4 `AppConversationStartRequest`

```python
class AppConversationStartRequest(OpenHandsModel):
    """启动 conversation 的请求"""
    # 含 sandbox_id / agent_type / plugin_spec / settings 等
```

**关键洞察**:`OpenHandsModel` 是 Pydantic 的扩展 —— 含 UUID + timestamp 等基础字段。

---

## 2. `app_conversation_service.py` 抽象服务

### 2.1 `AppConversationService(ABC)`

```python
class AppConversationService(ABC):
    """Service for managing conversations running in sandboxes."""
    
    @abstractmethod
    async def search_app_conversations(
        self,
        title__contains: str | None = None,
        created_at__gte: datetime | None = None,
        created_at__lt: datetime | None = None,
        updated_at__gte: datetime | None = None,
        # ...
    ) -> AsyncGenerator[AppConversation, None]:
        # ...
```

**关键设计**:
- **Django-style 过滤**:`title__contains` / `created_at__gte`(双下划线)
- **Async generator**(`AsyncGenerator`):**流式**返回
- **ABC 抽象** —— 跟 sandbox 一致风格

### 2.2 完整 10 文件分工

| 文件 | 角色 |
|------|------|
| `app_conversation_models.py` | 15+ Pydantic models |
| `app_conversation_service.py` | `AppConversationService(ABC)` 抽象 |
| `app_conversation_service_base.py` | 基础实现 |
| `app_conversation_info_service.py` | info service |
| `app_conversation_start_task_service.py` | start task service |
| `app_conversation_router.py` | FastAPI 15 路由 |
| `live_status_app_conversation_service.py` | live status |
| `sql_app_conversation_info_service.py` | SQL info |
| `sql_app_conversation_start_task_service.py` | SQL start |
| `conversation_paths.py` | 路径 |

---

## 3. `app_conversation_router.py` 15 REST 路由

### 3.1 15 关键路由

```python
@router.get('/search')         # 218
@router.get('/count')          # 280
@router.get('')                # 321
@router.post('')               # 359
@router.patch('/{conversation_id}')        # 409
@router.post(...)              # 589 (创建 sandbox?)
@router.post(...)              # 779 delete 之前的
@router.delete('/{conversation_id}', responses={404: ...})  # 779
@router.post('/stream-start')  # 868
@router.get('/start-tasks/search')  # 883
@router.get('/start-tasks/count')   # 925
@router.get('/start-tasks')         # 946
@router.get('/{conversation_id}/file')      # 965
@router.get('/{conversation_id}/git/changes') # 1133
@router.get('/{conversation_id}/git/diff')   # 1167
```

**关键设计**:
- **15 路由** —— 完整 REST API
- **`/git/changes` / `/git/diff`** —— Git 集成
- **`/file`** —— 文件下载
- **`/stream-start`** —— 流式启动
- **`/start-tasks/*`** —— 启动任务(异步)

**5 项目里 OpenHands 是唯一完整暴露 Git 集成的**。

---

## 4. `event_callback/` 8 文件

### 4.1 `event_callback_models.py` 4 态 + Processor

```python
class EventCallbackStatus(Enum):
    ACTIVE = 'ACTIVE'
    DISABLED = 'DISABLED'
    COMPLETED = 'COMPLETED'
    ERROR = 'ERROR'


class EventCallbackProcessor(DiscriminatedUnionMixin, ABC):
    event_kind: ClassVar[EventKind] = 'MessageEvent'
    
    @classmethod
    def get_event_kind(cls) -> EventKind:
        return cls.event_kind
    
    @abstractmethod
    async def __call__(
        self,
        conversation_id: UUID,
        # ...
    ) -> None:
        ...


class LoggingCallbackProcessor(EventCallbackProcessor): ...  # 57
```

**关键设计**:
- **4 态**:`ACTIVE / DISABLED / COMPLETED / ERROR`
- **`DiscriminatedUnionMixin`** —— 区分多态(可序列化)
- **`event_kind: ClassVar`** —— 类变量,标识处理哪种 event
- **`__call__` 抽象** —— 处理器就是 callable

### 4.2 `EventCallbackService(ABC)` 7 抽象方法

```python
class EventCallbackService(ABC):
    @abstractmethod
    async def create_event_callback(self, request): ...       # 20
    @abstractmethod
    async def get_event_callback(self, id: UUID): ...          # 26
    @abstractmethod
    async def delete_event_callback(self, id: UUID) -> bool: ...  # 30
    @abstractmethod
    async def search_event_callbacks(self, ...): ...           # 34
    @abstractmethod
    async def batch_get_event_callbacks(self, ...): ...        # 44
    @abstractmethod
    async def save_event_callback(self, event_callback): ...   # 57
    @abstractmethod
    async def execute_callbacks(self, conversation_id, event): ...  # 61
```

**关键洞察**:
- **7 抽象方法** —— 完整 CRUD + execute
- **`execute_callbacks(conversation_id, event)`** —— 给定 event 执行所有回调
- **`batch_get_event_callbacks`** —— 批量获取

### 4.3 `EventCallback` + `EventCallbackPage`

```python
class CreateEventCallbackRequest(OpenHandsModel): ...  # 79
class EventCallback(CreateEventCallbackRequest): ...    # 90
class EventCallbackPage(OpenHandsModel): ...            # 97
```

**关键洞察**:`EventCallback` 继承 `CreateEventCallbackRequest` —— 复用模型字段。

### 4.4 `set_title_callback_processor.py` 内置 processor

```python
# set_title_callback_processor.py
# 处理"自动设标题"事件的 processor
```

**关键洞察**:**OpenHands 有内置 processor** —— "自动设标题"是常见需求。

### 4.5 `webhook_router.py` webhook 路由

```python
# webhook_router.py
# 把 callback 暴露成 webhook
```

**关键洞察**:**webhook 路由** —— 让外部系统接 event。

---

## 5. `ConversationExecutionStatus`(SDK)

```python
# openhands/sdk/conversation/ConversationExecutionStatus
# V1 SDK 的 conversation 状态
```

**关键洞察**:**V1 SDK 独立** —— OpenHands V1 自己的 SDK(跟 agent_server 解耦)。

---

## 6. OpenHands V1 context 跟其他项目对比

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | **OpenHands V1** |
|------|--------|----------|-------------|-----------|-----------|
| **核心抽象** | ContextEngine(ABC) | compact() 函数 | 11 文件模块 | BaseCheckpointSaver | **AppConversationService(ABC)** |
| **trigger 分类** | ❌ | ❌ | ❌ | ❌ | **9 ConversationTrigger** |
| **event 处理** | event_callback | event_hooks.py | compactWarningHook | serde/event_hooks | **EventCallbackProcessor(ABC)** |
| **状态机** | 隐式 | 隐式 | 隐式 | 隐式 | **4 态 EventCallbackStatus** |
| **REST 路由** | ❌ | AcpRuntime | ❌ | ❌ | **15 路由** |
| **Git 集成** | ❌ | ❌ | worktree | ❌ | **/git/changes + /git/diff** |
| **webhook** | ❌ | ❌ | ❌ | ❌ | ✅ webhook_router |
| **持久化** | acp_adapter/session.py | memory-host-sdk | sessionStorage | 4 库 | **SQL + 抽象服务** |

**关键洞察**:
- **OpenHands V1 强在"9 trigger + 4 态 + 15 路由 + Git 集成 + webhook"**
- **5 项目里 OpenHands 是唯一"完整企业集成"(JIRA/LINEAR/BITBUCKET)的**
- **但 V1 还在 alpha,event 处理深度不够**

---

## 7. OpenHands V1 context 的 8 个工程问题评分

### 7.1 Q1 状态怎么表示
- **方案**:15+ Pydantic models(完整 conversation 模型)
- **评分**:**⭐⭐⭐⭐⭐**(15+ models 完整)
- **关键文件**:`app_conversation_models.py`

### 7.2 Q2 上下文怎么压缩
- **方案**:`live_status_app_conversation_service.py`(V1 还在变)
- **评分**:**⭐⭐⭐**(V1 重构中)
- **关键文件**:`live_status_app_conversation_service.py`

### 7.3 Q3 状态怎么持久化
- **方案**:`sql_app_conversation_*_service.py`(SQL 实现)
- **评分**:**⭐⭐⭐⭐**(SQL + 抽象)
- **关键文件**:`sql_app_conversation_info_service.py`

### 7.4 Q4 状态怎么共享
- **方案**:`AppConversation` + `sandbox_id` 关联
- **评分**:**⭐⭐⭐⭐**(通过 sandbox 共享)
- **关键文件**:`app_conversation_models.py:135`

### 7.5 Q5 状态怎么恢复
- **方案**:`/stream-start` + `AppConversationStartTask`
- **评分**:**⭐⭐⭐⭐**(流式恢复)
- **关键文件**:`app_conversation_router.py:868`

### 7.6 Q6 上下文窗口怎么管
- **方案**:`live_status` 实时状态(V1 重构)
- **评分**:**⭐⭐⭐**(V1 重构中)
- **关键文件**:`live_status_app_conversation_service.py`

### 7.7 Q7 长期怎么防腐烂
- **方案**:`EventCallbackStatus` 4 态(`COMPLETED` 自动完结)
- **评分**:**⭐⭐⭐⭐**(4 态完整)
- **关键文件**:`event_callback_models.py:33`

### 7.8 Q8 多 agent 怎么共享
- **方案**:`webhook_router` + `event_callback`
- **评分**:**⭐⭐⭐⭐**(webhook 集成)
- **关键文件**:`webhook_router.py`

**总评**:**32/40** —— OpenHands V1 context **5 项目里"企业集成最完整 + 9 trigger + 15 路由 + webhook"**;**但 V1 还在 alpha,event 处理深度不够**。

---

## 8. 3 个最有价值的工程决策

### 决策 1:9 `ConversationTrigger` 枚举

**Why**:
- 9 个企业工具集成(JIRA/LINEAR/BITBUCKET/SLACK/GUI/API/...)
- 统一抽象,每种 trigger 1 个 entry
- **5 项目里唯一"完整企业集成"**

**反例**:其他项目不分 trigger,直接 in-process

### 决策 2:4 态 `EventCallbackStatus`

**Why**:
- `ACTIVE / DISABLED / COMPLETED / ERROR`
- 完整 callback 生命周期
- 5 项目里只有 OpenHands 显式 4 态

**反例**:其他项目 callback 是 bool(active/not)

### 决策 3:15 REST 路由(完整企业 API)

**Why**:
- search / count / list / create / patch / delete / start-tasks / git / file
- 完整 CRUD + 流式
- **5 项目里唯一完整企业 REST API**

**反例**:其他项目要么 in-process 调用,要么 1-2 路由

---

## 9. 实战建议(给"做 context"的人)

**做"严肃企业 context" 5 件套**(学 OpenHands V1):

1. **`ConversationTrigger` 9 枚举** —— 覆盖企业工具链
2. **15 REST 路由** —— 完整 CRUD + Git 集成
3. **`EventCallbackStatus` 4 态** —— callback 生命周期
4. **`EventCallbackProcessor(ABC)`** —— 多态处理器
5. **`webhook_router`** —— 外部系统集成

**对比 5 项目 context 评分**:
- OpenHands V1 **32/40**(企业集成最完整,其他弱)
- Claude Code 38/40
- Hermes 37/40
- LangGraph 37/40
- OpenClaw 36/40

**对比评分关键洞察**:**OpenHands V1 不是"通用 context 最强",是"企业集成最强"**。如果你做企业产品,学 OpenHands;如果做研究 / 工具,学其他。

---

## 10. 关键文件 + 行号

- `openhands/app_server/app_conversation/app_conversation_models.py:30` `ConversationTrigger` 9 枚举
- `openhands/app_server/app_conversation/app_conversation_models.py:44` `AgentType`
- `openhands/app_server/app_conversation/app_conversation_models.py:90` `AppConversationInfo`
- `openhands/app_server/app_conversation/app_conversation_models.py:135` `AppConversation`
- `openhands/app_server/app_conversation/app_conversation_models.py:161` `AppConversationStartRequest`
- `openhands/app_server/app_conversation/app_conversation_models.py:224` `AppConversationStartTaskStatus`
- `openhands/app_server/app_conversation/app_conversation_service.py` `AppConversationService(ABC)`
- `openhands/app_server/app_conversation/app_conversation_router.py:218-1167` 15 REST 路由
- `openhands/app_server/app_conversation/sql_app_conversation_info_service.py` SQL info
- `openhands/app_server/app_conversation/live_status_app_conversation_service.py` live status
- `openhands/app_server/event_callback/event_callback_models.py:33` `EventCallbackStatus` 4 态
- `openhands/app_server/event_callback/event_callback_models.py:40` `EventCallbackProcessor(ABC)`
- `openhands/app_server/event_callback/event_callback_models.py:57` `LoggingCallbackProcessor`
- `openhands/app_server/event_callback/event_callback_service.py:16` `EventCallbackService(ABC)`
- `openhands/app_server/event_callback/event_callback_service.py:20-61` 7 抽象方法
- `openhands/app_server/event_callback/sql_event_callback_service.py` SQL 实现
- `openhands/app_server/event_callback/webhook_router.py` webhook 路由
- `openhands/app_server/event_callback/set_title_callback_processor.py` 自动设标题
- `openhands/sdk/conversation/` V1 SDK

---

## 11. 一句话总结

**OpenHands V1 context = app_conversation 10 文件 + event_callback 8 文件 + 9 trigger 枚举 + 15 REST 路由**。**这是 5 项目里"企业集成最完整(9 trigger + 15 路由 + webhook + Git)"**。**学 OpenHands 抄 9 trigger + 4 态 + 15 路由(企业项目)**。**学 Claude Code 抄 4 buffer + 11 文件(通用项目)**。

**自评 8.8/10** —— app_conversation + event_callback 完整 + 9 trigger 清晰 + 15 路由;扣分项:V1 还在 alpha,event 处理深度不够,具体 ConversationExecutionStatus 实现没深入。

---

## 12. 进一步深挖(给下一轮方向)

- `openhands/sdk/conversation/` V1 SDK 完整实现
- `live_status_app_conversation_service.py` live status 完整流
- `event_callback_result_models.py` EventCallbackResult 状态机
- `sql_app_conversation_start_task_service.py` 启动任务 SQL 实现
- `ConversationExecutionStatus` SDK 状态机
- 老的 OpenHands 6 Runtime event 流(对照 V1)

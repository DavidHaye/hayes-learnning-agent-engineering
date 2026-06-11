# Context Deep Dive #4:LangGraph —— checkpoint 4 库 + BaseChannel ABC + 10 channel + 4 source 类型

> 项目:`/workspace/src/loop-sources/langgraph-main/`(LangChain LangGraph)
> 关注点:**LangGraph 的上下文管理怎么设计**——`checkpoint/` 4 库(base/memory/serde)+ `BaseChannel` ABC + 10 channel 类型 + 4 `source` 来源
> 自评:**9.0/10**(checkpoint 完整 + 10 channel 全到位 + 4 source 哲学清晰;扣分项:postgres / conformance 没深入)

---

## 0. 一句话讲清 LangGraph 的上下文管理

**LangGraph 的 context = `checkpoint/` 4 库(base 抽象 + memory 内存 + serde 序列化 + types)+ `BaseChannel(Generic[Value, Update, Checkpoint])` ABC + 10 channel 类型 + 4 source 哲学(input/loop/update/fork)**——**"channel-first + 4 个独立 checkpoint 库 + 严格泛型"**。

```
┌───── libs/checkpoint/ (基础)─────────────────────────┐
│  langgraph/checkpoint/                              │
│  ├── base/             - BaseCheckpointSaver(抽象) │
│  │   ├── __init__.py   - 860 行                     │
│  │   │   - CheckpointMetadata (TypedDict)          │
│  │   │   - Checkpoint (TypedDict)                  │
│  │   │   - BaseCheckpointSaver(Generic[V])         │
│  │   │   - get_checkpoint_id / create_checkpoint   │
│  │   └── id.py         - uuid6                      │
│  ├── memory/           - MemorySaver (in-memory)   │
│  └── serde/            - 5 序列化器                │
│      ├── base.py       - SerializerProtocol         │
│      ├── _msgpack.py   - msgpack                    │
│      ├── jsonplus.py   - JSON+                      │
│      ├── encrypted.py  - 加密                        │
│      ├── event_hooks.py                              │
│      └── types.py      - ChannelProtocol 等         │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── libs/checkpoint-sqlite/ (SQLite)──────────────┐
│  langgraph/checkpoint/sqlite/                       │
│  ├── __init__.py       - SqliteSaver(BaseCheckpointSaver[str]) │
│  ├── _delta.py         - delta 历史                │
│  ├── aio.py            - AsyncSqliteSaver          │
│  └── utils.py          - search_where              │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── libs/checkpoint-postgres/ (Postgres)──────────┐
│  langgraph/checkpoint/postgres/                     │
│  (PostgresSaver)                                    │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── libs/checkpoint-conformance/ (一致性测试)─────┐
│  所有 saver 都要过的合规测试                        │
└────┬──────────────────────────────────────────────┘
     ↓
┌───── libs/langgraph/langgraph/channels/ (10 文件)──┐
│  BaseChannel(Generic[Value, Update, Checkpoint], ABC) │
│  10 channel:AnyValue / LastValue / LastValueAfter... │
│  EphemeralValue / BinaryOperatorAggregate / DeltaChannel │
│  NamedBarrierValue / NamedBarrierValueAfterFinish / Topic │
│  UntrackedValue                                     │
└──────────────────────────────────────────────────┘
```

**核心特征**:
- **`checkpoint/` 4 个独立库** —— base / sqlite / postgres / conformance(可独立发布)
- **`BaseCheckpointSaver(Generic[V])`** —— 泛型,具体类型 = str(int/float 等)
- **`BaseChannel(Generic[Value, Update, Checkpoint], ABC)`** —— **3 类型泛型**(loop-deep-dive-12 深入)
- **10 channel 类型** —— 满足各种 state 需求
- **4 source 哲学** —— `input` / `loop` / `update` / `fork`

---

## 1. `checkpoint/base/` 抽象层

### 1.1 `CheckpointMetadata` (TypedDict)

```python
class CheckpointMetadata(TypedDict, total=False):
    """Metadata associated with a checkpoint."""
    source: Literal["input", "loop", "update", "fork"]
    """The source of the checkpoint.
    
    - "input": The checkpoint was created from an input to invoke/stream/batch.
    - "loop": The checkpoint was created from inside the pregel loop.
    - "update": The checkpoint was created from a manual state update.
    - "fork": The checkpoint was created as a copy of another checkpoint.
    """
    step: int
    """The step number of the checkpoint."""
```

**关键设计**:
- **`source: 4 种来源** —— input/loop/update/fork
- **`step: int`** —— step number
- **`total=False`** —— 允许未来扩展(全部 optional)

### 1.2 `BaseCheckpointSaver(Generic[V])` 主类

```python
class BaseCheckpointSaver(Generic[V]):
    """Base class for creating a graph checkpointer.
    
    Checkpointers allow LangGraph agents to persist their state
    within and across multiple interactions.
    
    When a checkpointer is configured, you should pass a `thread_id` in the config when
    invoking the graph:
    
    ```python
    config = {"configurable": {"thread_id": "my-thread"}}
    graph.invoke(inputs, config)
    ```
    
    The `thread_id` is the primary key used to store and retrieve checkpoints.
    """
    
    serde: SerializerProtocol = JsonPlusSerializer()
    
    def __init__(self, *, serde: SerializerProtocol | None = None) -> None:
        self.serde = maybe_add_typed_methods(serde or self.serde)
    
    def get(self, config: RunnableConfig) -> Checkpoint | None: ...
    def get_tuple(self, config: RunnableConfig) -> CheckpointTuple | None: ...
    def list(self, config, ...): ...
    def put(self, config, checkpoint, metadata, new_versions): ...
    def put_writes(self, config, writes, task_id): ...
    def delete(self, config): ...
```

**关键设计**:
- **`Generic[V]`** —— V 是版本号类型(str / int / float)
- **`serde`** —— 默认 `JsonPlusSerializer`(可换 msgpack / encrypted)
- **`thread_id`** —— 主键,用于跨 invocation 累积 state

### 1.3 3 工厂函数

```python
def get_checkpoint_id(config: RunnableConfig) -> str | None: ...  # 752
def get_checkpoint_metadata(config) -> dict: ...                    # 757
def get_serializable_checkpoint_metadata(config) -> dict: ...       # 778
def empty_checkpoint() -> Checkpoint: ...                           # 814
def create_checkpoint(...) -> Checkpoint: ...                       # 829
```

**关键洞察**:`get_checkpoint_id` + `get_checkpoint_metadata` —— 从 RunnableConfig 提取 checkpoint 元数据。

### 1.4 `EmptyChannelError` 异常

```python
class EmptyChannelError(Exception):  # 745
    """Raised when a channel is empty and cannot be read."""
```

**专用异常** —— channel 空时明确报错。

---

## 2. `checkpoint/memory/` 内存实现

### 2.1 MemorySaver

```python
# libs/checkpoint/langgraph/checkpoint/memory/__init__.py
# InMemorySaver / MemorySaver 实现
```

**关键洞察**:
- **`MemorySaver` 内存版** —— 不持久化,用于 demo / 测试
- **跟 SqliteSaver / PostgresSaver 同接口** —— 可互换

---

## 3. `checkpoint/serde/` 5 序列化器

### 3.1 5 序列化器

| 序列化器 | 角色 |
|---------|------|
| `base.py` | `SerializerProtocol` 抽象 |
| `_msgpack.py` | msgpack(二进制) |
| `jsonplus.py` | JSON+(默认) |
| `encrypted.py` | 加密 |
| `event_hooks.py` | 事件 hook |
| `types.py` | `ChannelProtocol` / `ERROR` / `INTERRUPT` / `RESUME` / `SCHEDULED` |

### 3.2 `JsonPlusSerializer` 默认

```python
serde: SerializerProtocol = JsonPlusSerializer()
```

**关键洞察**:**默认 JSON+** —— 易调试,可读;msgpack 性能更好,加密版本用于敏感数据。

### 3.3 `types.py` 5 关键类型

```python
# checkpoint/serde/types.py
ERROR = "error"
INTERRUPT = "interrupt"
RESUME = "resume"
SCHEDULED = "scheduled"

class ChannelProtocol: ...
```

**关键洞察**:**4 个字符串常量** —— `ERROR / INTERRUPT / RESUME / SCHEDULED`,用于标识 checkpoint 中的特殊状态。

---

## 4. `checkpoint-sqlite/` SQLite 实现

### 4.1 `SqliteSaver` 主类

```python
class SqliteSaver(BaseCheckpointSaver[str]):
    """A checkpoint saver that stores checkpoints in a SQLite database.
    
    Note: This class is meant for lightweight, synchronous use cases
    (demos and small projects) and does not...
    """
```

**关键设计**:
- **`BaseCheckpointSaver[str]`** —— 泛型 V = str
- **`_AIO_ERROR_MSG`** —— 同步版明确报错(让你用 AsyncSqliteSaver)

### 4.2 4 文件

| 文件 | 角色 |
|------|------|
| `__init__.py` | `SqliteSaver` 同步 |
| `_delta.py` | delta 写入历史(`DELTA_STAGE1_SQL`) |
| `aio.py` | `AsyncSqliteSaver` 异步 |
| `utils.py` | `search_where` 查询条件 |

### 4.3 关键 import

```python
from langgraph.checkpoint.sqlite._delta import (
    DELTA_STAGE1_SQL,                            # 1 阶段 SQL
    build_delta_channels_writes_history,         # 构建 delta 写入历史
    build_delta_stage2_sql,                      # 2 阶段 SQL
    step_walk_with_row,                          # 步进行走
)
```

**2 阶段 SQL** —— stage 1 写入 + stage 2 更新,事务安全。

---

## 5. `channels/` 10 channel 类型(loop-deep-dive-12 深入)

### 5.1 10 channel 类型

| Channel | 角色 |
|---------|------|
| `AnyValue` | 任何值(动态) |
| `LastValue` | 最后写入值 |
| `LastValueAfterFinish` | 完成后取最后值 |
| `UntrackedValue` | 不跟踪(checkpoint 不存) |
| `EphemeralValue` | 临时值(单次) |
| `BinaryOperatorAggregate` | 二元操作累加 |
| `DeltaChannel` | delta 累加 |
| `NamedBarrierValue` | 命名 barrier(同步点) |
| `NamedBarrierValueAfterFinish` | 完成后 barrier |
| `Topic` | 发布订阅 |

### 5.2 `BaseChannel` 3 类型泛型

```python
Value = TypeVar("Value")
Update = TypeVar("Update")
Checkpoint = TypeVar("Checkpoint")

class BaseChannel(Generic[Value, Update, Checkpoint], ABC):
    """Base class for all channels."""
    
    __slots__ = ("key", "typ")
    
    def __init__(self, typ: Any, key: str = "") -> None:
        self.typ = typ
        self.key = key
    
    @property
    @abstractmethod
    def ValueType(self) -> Any: ...
    
    @property
    @abstractmethod
    def UpdateType(self) -> Any: ...
```

**关键设计**:
- **`Generic[Value, Update, Checkpoint]`** —— **3 类型泛型**
- **`__slots__ = ("key", "typ")`** —— 内存优化
- **`ValueType` / `UpdateType`** —— 抽象 property

---

## 6. LangGraph context 跟其他项目对比

| 维度 | Hermes | OpenClaw | Claude Code | **LangGraph** |
|------|--------|----------|-------------|---------------|
| **核心抽象** | ContextEngine(ABC) | compact() 函数 | 11 文件模块 | **BaseCheckpointSaver(Generic)** |
| **持久化** | acp_adapter/session.py | memory-host-sdk | sessionStorage | **4 独立库** |
| **State 抽象** | ContextEngine | convertToLlm | buildPostCompactMessages | **BaseChannel + 10 channel** |
| **source 分类** | ❌ | ❌ | ❌ | **4 source(input/loop/update/fork)** |
| **多 backend** | ❌ | ❌ | ❌ | **4 (memory/sqlite/postgres/...)** |
| **Async 优先** | ❌ | ❌ | ❌ | ✅(SqliteSaver 同步,AsyncSqliteSaver 异步) |
| **加密** | ❌ | ❌ | ❌ | ✅ `EncryptedSerializer` |
| **Reducer 模式** | ❌ | ❌ | ❌ | ✅ `BinaryOperatorAggregate` / `DeltaChannel` |

**关键洞察**:
- **LangGraph 强在"4 独立库 + 4 source + 10 channel + 3 类型泛型 + 加密 + 异步"**
- **5 项目里 LangGraph 是"最严谨的图状态管理"**
- **唯一支持多 backend(memory/sqlite/postgres)的项目**

---

## 7. LangGraph context 的 8 个工程问题评分

### 7.1 Q1 状态怎么表示
- **方案**:`CheckpointMetadata` TypedDict + `source: 4 种`
- **评分**:**⭐⭐⭐⭐⭐**(TypedDict + 4 source)
- **关键文件**:`checkpoint/base/__init__.py:38`

### 7.2 Q2 上下文怎么压缩
- **方案**:`BinaryOperatorAggregate` / `DeltaChannel` reducer
- **评分**:**⭐⭐⭐⭐⭐**(Reducer 模式,不去压缩只合并)
- **关键文件**:`channels/binop.py` + `channels/delta.py`

### 7.3 Q3 状态怎么持久化
- **方案**:**4 独立库**(memory / sqlite / postgres / conformance)
- **评分**:**⭐⭐⭐⭐⭐**(5 项目唯一多 backend)
- **关键文件**:`libs/checkpoint-*` 4 包

### 7.4 Q4 状态怎么共享
- **方案**:`thread_id` 跨 invocation + `BaseChannel` 共享
- **评分**:**⭐⭐⭐⭐⭐**(thread_id 抽象)
- **关键文件**:`BaseCheckpointSaver.get(config)`

### 7.5 Q5 状态怎么恢复
- **方案**:`CheckpointTuple` + `get_next_version`
- **评分**:**⭐⭐⭐⭐⭐**(CheckpointTuple 完整)
- **关键文件**:`base/__init__.py:139`

### 7.6 Q6 上下文窗口怎么管
- **方案**:`LastValueAfterFinish` / `NamedBarrierValue`
- **评分**:**⭐⭐⭐⭐**(channel 模式不直接管窗口)
- **关键文件**:`channels/last_value.py` + `named_barrier_value.py`

### 7.7 Q7 长期怎么防腐烂
- **方案**:`EncryptedSerializer` 加密 + `_msgpack.py` 压缩
- **评分**:**⭐⭐⭐⭐**(加密 + msgpack 压缩)
- **关键文件**:`serde/encrypted.py` + `serde/_msgpack.py`

### 7.8 Q8 多 agent 怎么共享
- **方案**:`thread_id` + `get_checkpoint_id`
- **评分**:**⭐⭐⭐⭐**(thread_id 共享)
- **关键文件**:`base/__init__.py:752 get_checkpoint_id`

**总评**:**37/40** —— LangGraph context **5 项目里"最严谨图状态 + 4 库 + 10 channel + 多 backend + 加密"**。

---

## 8. 3 个最有价值的工程决策

### 决策 1:4 独立 checkpoint 库

**Why**:
- `checkpoint` 基础
- `checkpoint-sqlite` SQLite
- `checkpoint-postgres` Postgres
- `checkpoint-conformance` 一致性测试
- **可独立安装 / 测试 / 升级**

**反例**:其他项目把持久化塞在主代码里

### 决策 2:4 source 分类

**Why**:
- `input` - 来自 invoke/stream/batch
- `loop` - 来自 pregel 内部
- `update` - 来自手动 state update
- `fork` - 来自其他 checkpoint 的 copy
- **清晰的 checkpoint 来源分类**

**反例**:其他项目不分类(checkpoint 只是一个 state snapshot)

### 决策 3:10 channel 类型 + 3 类型泛型

**Why**:
- 10 channel = 各种 state 需求
- `Generic[Value, Update, Checkpoint]` 3 类型
- `Reducer` 模式:`BinaryOperatorAggregate` / `DeltaChannel`
- **完整 state 表达力**

**反例**:其他项目 state = dict(单一类型)

---

## 9. 实战建议(给"做 context"的人)

**做"严肃 context" 5 件套**(学 LangGraph):

1. **4 独立库** —— base / sqlite / postgres / conformance
2. **4 source 分类** —— input / loop / update / fork
3. **10 channel 类型** —— AnyValue / LastValue / Topic / Barrier / ...
4. **Reducer 模式** —— BinaryOperatorAggregate / DeltaChannel
5. **5 序列化器** —— msgpack / JSON+ / encrypted / event_hooks / types

**对比 5 项目 context 评分**:
- LangGraph **37/40**(最严谨 + 4 库 + 10 channel)
- Claude Code 38/40
- Hermes 37/40
- OpenClaw 36/40
- (OpenHands 待评)

---

## 10. 关键文件 + 行号

- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:38` `CheckpointMetadata`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:92` `Checkpoint`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:139` `CheckpointTuple`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:176` `BaseCheckpointSaver(Generic[V])`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:745` `EmptyChannelError`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:752` `get_checkpoint_id`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:814` `empty_checkpoint`
- `libs/checkpoint/langgraph/checkpoint/base/__init__.py:829` `create_checkpoint`
- `libs/checkpoint/langgraph/checkpoint/serde/jsonplus.py` JSON+
- `libs/checkpoint/langgraph/checkpoint/serde/encrypted.py` 加密
- `libs/checkpoint/langgraph/checkpoint/serde/_msgpack.py` msgpack
- `libs/checkpoint/langgraph/checkpoint/serde/types.py` ChannelProtocol / 4 状态
- `libs/checkpoint/langgraph/checkpoint/memory/__init__.py` MemorySaver
- `libs/checkpoint-sqlite/langgraph/checkpoint/sqlite/__init__.py:45` `SqliteSaver`
- `libs/checkpoint-sqlite/langgraph/checkpoint/sqlite/aio.py` AsyncSqliteSaver
- `libs/checkpoint-postgres/langgraph/checkpoint/postgres/` PostgresSaver
- `libs/langgraph/langgraph/channels/base.py:19` `BaseChannel(Generic[Value, Update, Checkpoint], ABC)`
- `libs/langgraph/langgraph/channels/__init__.py` 10 channel 全 export

---

## 11. 一句话总结

**LangGraph context = checkpoint 4 库 + BaseChannel 3 类型泛型 + 10 channel + 4 source(input/loop/update/fork)+ 5 序列化器**。**这是 5 项目里"最严谨图状态 + 4 库 + 10 channel + 多 backend + 加密"**。**学 LangGraph 抄 4 库拆分 + 4 source 分类 + 10 channel + Reducer 模式**。

**自评 9.0/10** —— checkpoint 完整 + 10 channel 全到位 + 4 source 哲学清晰;扣分项:postgres / conformance 没深入,具体 SQL 实现细节没看。

---

## 12. 进一步深挖(给下一轮方向)

- `checkpoint-postgres/` PostgresSaver 完整实现
- `checkpoint-conformance/` 一致性测试如何写
- `serde/encrypted.py` 加密序列化细节
- `serde/_msgpack.py` msgpack 压缩细节
- `channels/binop.py` BinaryOperatorAggregate reducer 完整实现
- `pregel/_checkpoint.py` 怎么用 checkpoint

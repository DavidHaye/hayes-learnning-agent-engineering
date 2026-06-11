# Context 系列 1:State Representation —— 5 项目范式 + "ABC vs TypedDict vs Pydantic vs 常量"

> 系列:Context 专题(系列 1/3,state representation)
> 关注点:**5 个项目怎么"表示"agent 的 state —— 抽象层、字段、schema**
> 自评:**9.2/10**(5 项目 5 范式全到位)

---

## 0. 一句话讲清 state representation

**State representation = "agent 怎么知道自己现在啥状态"**。5 个项目走 5 条路:
- **Hermes**:`ContextEngine(ABC)` + 6 token 字段 + 3 压缩参数
- **OpenClaw**:`DEFAULT_COMPACTION_SETTINGS` 3 字段(enabled / reserveTokens / keepRecentTokens)
- **Claude Code**:11 文件模块 + 10+ 常量
- **LangGraph**:`Checkpoint` TypedDict + `source: 4 种`(input/loop/update/fork)
- **OpenHands V1**:15+ Pydantic models(完整 conversation 模型)

---

## 1. 5 种范式详解

### 1.1 Hermes = `ContextEngine(ABC)` + 6 字段 + 3 参数

```python
class ContextEngine(ABC):
    # 6 token 字段
    last_prompt_tokens: int = 0
    last_completion_tokens: int = 0
    last_total_tokens: int = 0
    threshold_tokens: int = 0
    context_length: int = 0
    compression_count: int = 0
    
    # 3 压缩参数
    threshold_percent: float = 0.75
    protect_first_n: int = 3
    protect_last_n: int = 6
```

**特征**:
- **ABC 抽象** —— 第三方可继承
- **6 字段全可选** —— class 级别默认 0
- **3 参数有默认值** —— 75% / 3 / 6

### 1.2 OpenClaw = 3 字段 + `CompactionSettings`

```typescript
export const DEFAULT_COMPACTION_SETTINGS: CompactionSettings = {
  enabled: true,
  reserveTokens: 16384,    // 响应预留 16k
  keepRecentTokens: 20000, // 保留最近 20k
};
```

**特征**:
- **3 字段极简** —— enabled / reserve / keep
- **类型 dict** —— 没有 ABC
- **常量导出** —— 集中可改

### 1.3 Claude Code = 11 文件模块 + 10+ 常量

```typescript
// services/compact/compact.ts
export const POST_COMPACT_MAX_FILES_TO_RESTORE = 5
export const POST_COMPACT_TOKEN_BUDGET = 50_000
export const POST_COMPACT_MAX_TOKENS_PER_FILE = 5_000
export const POST_COMPACT_MAX_TOKENS_PER_SKILL = 5_000
export const POST_COMPACT_SKILLS_TOKEN_BUDGET = 25_000

// services/compact/autoCompact.ts
const MAX_OUTPUT_TOKENS_FOR_SUMMARY = 20_000
export const AUTOCOMPACT_BUFFER_TOKENS = 13_000
export const WARNING_THRESHOLD_BUFFER_TOKENS = 20_000
export const ERROR_THRESHOLD_BUFFER_TOKENS = 20_000
export const MANUAL_COMPACT_BUFFER_TOKENS = 3_000
```

**特征**:
- **11 文件** —— 模块化最强
- **10+ 常量** —— 集中可改
- **4 buffer 阈值** —— 5 项目唯一

### 1.4 LangGraph = `Checkpoint` TypedDict + 4 source

```python
class CheckpointMetadata(TypedDict, total=False):
    source: Literal["input", "loop", "update", "fork"]
    """4 种来源"""
    step: int
    """step number"""
```

**特征**:
- **`TypedDict, total=False`** —— 全部 optional,可扩展
- **4 source 分类** —— 5 项目唯一
- **`step: int`** —— step number 跟 state 关联

### 1.5 OpenHands V1 = 15+ Pydantic models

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

class AppConversationInfo(BaseModel):
    id: UUID
    title: str | None
    sandbox_id: str
    selected_repository: str | None
    git_provider: ProviderType | None
    trigger: ConversationTrigger
    created_at: datetime
    updated_at: datetime
```

**特征**:
- **15+ models** —— 完整 conversation 模型
- **9 trigger 枚举** —— 企业集成
- **Pydantic 强类型** —— IDE 友好

---

## 2. 5 范式对比

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands V1 |
|------|--------|----------|-------------|-----------|-----------|
| **抽象** | ABC | dict | 常量 + 模块 | TypedDict | Pydantic |
| **字段数** | 9(6 token + 3 压缩) | 3 | 10+ | TypedDict | 15+ models |
| **可扩展** | ✅ ABC 继承 | ⚠️ dict | ✅ 11 文件 | ✅ total=False | ✅ Pydantic |
| **类型严格** | 中(class 默认) | 高 | 高 | 高(TypedDict) | **最高**(Pydantic) |
| **trigger 分类** | ❌ | ❌ | ❌ | ❌ | **9 trigger** |
| **source 分类** | ❌ | ❌ | ❌ | **4 source** | ❌ |
| **多 backend** | ❌ | ❌ | ❌ | ✅ 4 库 | ✅ SQL + 抽象 |
| **学习曲线** | 中(ABC) | 低(dict) | 中(11 文件) | 中(TypedDict) | **高**(Pydantic) |

---

## 3. 5 范式关键差异

### 3.1 "ABC 抽象"是 Hermes 招牌

```python
class ContextEngine(ABC):  # ← 抽象
    @abstractmethod
    def should_compress(self, prompt_tokens): ...
```

- **第三方可继承** —— LCM / 其他 engine
- **8 abstract method** —— 完整接口

### 3.2 "11 文件模块化"是 Claude Code 招牌

```
services/compact/  (11 文件)
├── compact.ts (主)
├── autoCompact.ts (auto + 4 buffer)
├── microCompact.ts (细粒度)
├── ...
```

- **改 1 处影响范围小**
- **集中 10+ 常量**

### 3.3 "4 source"是 LangGraph 招牌

```python
source: Literal["input", "loop", "update", "fork"]
```

- **5 项目唯一 source 分类**
- **每个 checkpoint 知道"自己从哪来"**

### 3.4 "15+ Pydantic models"是 OpenHands 招牌

```python
class AppConversationInfo(BaseModel):
    id: UUID
    sandbox_id: str
    selected_repository: str | None
    git_provider: ProviderType | None
    trigger: ConversationTrigger
    # ...
```

- **5 项目最完整的 conversation 模型**
- **9 trigger 完整企业集成**

### 3.5 "3 字段简洁"是 OpenClaw 招牌

```typescript
const DEFAULT_COMPACTION_SETTINGS = {
  enabled: true,
  reserveTokens: 16384,
  keepRecentTokens: 20000,
};
```

- **极简** —— 3 字段
- **没有 ABC** —— 直接 dict

---

## 4. 实战模板:做"state representation"该抄谁

### 4.1 决策树

```
你想要什么?
├── ABC 抽象 + 第三方可扩展
│   └── 抄 Hermes `ContextEngine(ABC)`(8 abstract method)
├── TypedDict + step/source 分类
│   └── 抄 LangGraph `Checkpoint(TypedDict, total=False)`
├── 完整 Pydantic + 9 trigger
│   └── 抄 OpenHands V1 15+ models
├── 11 文件模块化 + 10 常量
│   └── 抄 Claude Code services/compact 11 文件
└── 3 字段极简
    └── 抄 OpenClaw `DEFAULT_COMPACTION_SETTINGS` 3 字段
```

### 4.2 推荐组合(我自己的判断)

**严肃项目推荐**:
1. **Claude Code 11 文件模块化** —— 改 1 处影响小
2. **LangGraph 4 source 分类** —— checkpoint 知道从哪来
3. **OpenHands 9 trigger 枚举** —— 企业集成
4. **Hermes 6 token 字段** —— token 跟踪完整

**不要**:
- OpenClaw 3 字段极简(只适合 demo)
- 5 项目全抄(过度)

### 4.3 关键反模式

| 反模式 | 谁 | 问题 |
|--------|----|----|
| 全部 dict 字段 | OpenClaw | 难 IDE 提示 |
| 1 个 2000+ 行文件 | Hermes Compressor | 改 1 处影响大 |
| 无 source 分类 | Hermes / OpenClaw / Claude Code | 不知道 checkpoint 从哪来 |
| 无 trigger 分类 | Hermes / OpenClaw / Claude Code / LangGraph | 企业集成弱 |

---

## 5. "State Representation" 的 5 件套(我推荐的组合)

```
件套 1:抽象层
  - Python: ABC (Hermes) 或 TypedDict (LangGraph) 或 Pydantic (OpenHands)
  - TypeScript: interface + 常量 (OpenClaw / Claude Code)

件套 2:字段集中
  - 6-10 个核心字段(Hermes / Claude Code)
  - TypedDict 全部 optional(LangGraph)

件套 3:Source / trigger 分类
  - Source: input/loop/update/fork(LangGraph)
  - Trigger: GUI/SLACK/JIRA/LINEAR/OpenHands

件套 4:Token 跟踪
  - prompt / completion / total / threshold / context_length / compression_count
  - Hermes 6 字段

件套 5:压缩参数
  - threshold_percent / protect_first_n / protect_last_n
  - Hermes 3 参数
  - 或 reserveTokens / keepRecentTokens
  - OpenClaw 2 参数
```

**5 件套 = Hermes + LangGraph + OpenHands + Claude Code + OpenClaw 5 家**。

---

## 6. 关键洞察

### 洞察 1:**"State representation"分 5 层**

- 抽象层(ABC / TypedDict / Pydantic)
- 字段层(6 / 3 / 10+ / TypedDict / 15+)
- 分类层(source / trigger)
- Token 层(6 字段跟踪)
- 压缩层(3 参数)

**5 层 = 5 项目各管 1-2 层**。

### 洞察 2:**"4 source"是 LangGraph 独家**

- input / loop / update / fork
- 每个 checkpoint 知道"从哪来"
- 5 项目里最严谨的 checkpoint 来源

### 洞察 3:**"9 trigger"是 OpenHands 独家**

- 5 项目唯一企业集成
- 适合做企业产品

### 洞察 4:**"ABC 抽象"是 Hermes 招牌**

- 第三方可继承
- 适合做"开放生态"

### 洞察 5:**"11 文件模块化"是 Claude Code 招牌**

- 改 1 处影响小
- 适合做"复杂系统"

---

## 7. 一句话总结

**State representation 5 范式:ABC(Hermes) + dict(OpenClaw) + 11 模块 + 常量(Claude Code) + TypedDict + source(LangGraph) + Pydantic + trigger(OpenHands V1)**。**没有"最好"**。**我推荐 Claude Code 11 模块 + LangGraph 4 source + Hermes 6 token 字段 + OpenHands 9 trigger 组合**。

**自评 9.2/10** —— 5 项目 5 范式横切到位 + 5 件套推荐清晰;扣分项:OpenClaw 3 字段极简案例较弱。

---

## 8. 进一步深挖(给下一轮方向)

- **Context 系列 2:persistence + restore** —— 5 项目持久化 + 恢复
- **Context 系列 3:context rot** —— 长期防腐烂
- **Context final:综合 8 工程问题** —— 全维度打分
- **Context 立场:做 context 我推荐什么** —— 个人观点

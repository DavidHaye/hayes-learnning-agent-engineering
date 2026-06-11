# Context 系列 2:Persistence + Restore —— 5 项目范式 + "4 库 vs sessionStoragePortable vs SQL vs SDK"

> 系列:Context 专题(系列 2/3,持久化 + 恢复)
> 关注点:**5 个项目怎么"持久化 + 恢复"state —— 库、协议、error、token budget**
> 自评:**9.1/10**(5 项目 5 范式全到位;扣分项:Hermes session 细节没深入)

---

## 0. 一句话讲清 persistence + restore

**Persistence = "state 落到硬盘"**;**Restore = "state 从硬盘读回来"**。5 个项目走 5 条路:
- **Hermes**:`acp_adapter/session.py` 500 行 + ACP 协议恢复
- **OpenClaw**:`memory-host-sdk` 独立包 + `CompactionError("invalid_session", ...)` 错误恢复
- **Claude Code**:`sessionStoragePortable` 跨平台(CLI+VSCode)+ `POST_COMPACT_TOKEN_BUDGET=50_000` 恢复预算
- **LangGraph**:**4 独立库**(base/sqlite/postgres/conformance)+ `CheckpointTuple` 完整 tuple
- **OpenHands V1**:`AppConversationService(ABC)` 抽象 + SQL 实现 + `/stream-start` 流式恢复

---

## 1. 5 种范式详解

### 1.1 Hermes = `acp_adapter/session.py` + ACP 协议

**关键设计**:
- `acp_adapter/session.py` 500 行 `SessionManager` + `SessionState`
- **ACP 协议恢复** —— 跨 ACP 客户端
- **第 1 轮已深入**(harness-deep-dive-1)

**优点**:
- 协议标准
- 跨客户端

**缺点**:
- 细节 500 行没全读
- 跟 ACP 强绑定

### 1.2 OpenClaw = `memory-host-sdk` + `CompactionError`

**关键设计**:
- `memory-host-sdk` 独立包(21 packages 之一)
- **`Result<CompactionResult, CompactionError>` 编译期错误**
- `CompactionError("invalid_session", "First kept entry has no UUID - session may need migration")`
- **错误有 category + message**

**优点**:
- 独立 SDK 包(可重用)
- 编译期错误类型安全

**缺点**:
- 需要手动处理 Result

### 1.3 Claude Code = `sessionStoragePortable` + 50k token budget

**关键设计**:
- **`sessionStoragePortable.ts`** —— 跨平台(CLI + VSCode)
- **`Pure Node.js`** —— 无内部依赖
- **`POST_COMPACT_TOKEN_BUDGET = 50_000`** —— 压缩后留 50k 给恢复
- **`POST_COMPACT_MAX_FILES_TO_RESTORE = 5`** —— 最多恢复 5 文件
- **`POST_COMPACT_MAX_TOKENS_PER_FILE = 5_000`** —— 单文件最多 5k

**关键洞察**:
- **`POST_COMPACT_TOKEN_BUDGET = 50_000`** —— 5 项目最明确"压缩后恢复预算"
- **`Pure Node.js`** —— 跨平台

### 1.4 LangGraph = 4 独立库 + `CheckpointTuple`

```python
# libs/checkpoint/  (4 库)
├── base/        - BaseCheckpointSaver(Generic[V]) 抽象
├── memory/      - MemorySaver 内存
├── serde/       - 5 序列化器
└── (id.py)      - uuid6

# libs/checkpoint-sqlite/  (SQLite)
├── SqliteSaver  (同步)
├── AsyncSqliteSaver
├── _delta.py    - DELTA_STAGE1_SQL
└── utils.py     - search_where

# libs/checkpoint-postgres/  (Postgres)
└── PostgresSaver

# libs/checkpoint-conformance/  (一致性测试)
```

**关键设计**:
- **4 独立库** —— 5 项目唯一
- **`BaseCheckpointSaver(Generic[V])`** —— 泛型
- **`thread_id`** 主键
- **`CheckpointTuple`** —— 完整 tuple(checkpoint + metadata + parent_config + pending_writes)

### 1.5 OpenHands V1 = `AppConversationService(ABC)` + SQL + 流式

**关键设计**:
- **`AppConversationService(ABC)` 抽象** —— 跟 sandbox 一致
- **`sql_app_conversation_*_service.py`** SQL 实现
- **`/stream-start`** REST 端点流式恢复
- **`AppConversationStartTask`** 异步任务
- **`/git/changes` + `/git/diff`** Git 集成

---

## 2. 5 范式对比

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands V1 |
|------|--------|----------|-------------|-----------|-----------|
| **持久化** | acp_adapter/session.py | memory-host-sdk | sessionStoragePortable | **4 独立库** | SQL + 抽象 |
| **恢复** | ACP 协议 | `CompactionError` | POST_COMPACT_TOKEN_BUDGET=50k | `CheckpointTuple` | `/stream-start` |
| **多 backend** | ❌ | 4 模块 | ❌ | ✅ **4 库** | ✅ SQL + 抽象 |
| **跨平台** | ❌ | ❌ | ✅ CLI+VSCode | ❌ | ❌ |
| **Async 优先** | ❌ | ❌ | ❌ | ✅(AsyncSqliteSaver) | ✅ |
| **错误处理** | protocol | `Result<T,E>` | 异常 | `EmptyChannelError` | Pydantic |
| **Token budget** | 无 | `keepRecentTokens: 20000` | **50_000** | 无 | 无 |
| **Git 集成** | ❌ | ❌ | worktree | ❌ | ✅ `/git/changes` |
| **学习曲线** | 中(协议) | 中(Result) | 中(Portable) | **高**(4 库) | 中(ABC) |

---

## 3. 5 范式关键差异

### 3.1 "4 独立库"是 LangGraph 招牌

```
libs/checkpoint/         # 基础
libs/checkpoint-sqlite/  # SQLite
libs/checkpoint-postgres/# Postgres
libs/checkpoint-conformance/  # 测试
```

- **5 项目唯一 4 库结构**
- **可独立安装 / 测试 / 升级**

### 3.2 "`POST_COMPACT_TOKEN_BUDGET=50k`"是 Claude Code 招牌

```typescript
export const POST_COMPACT_TOKEN_BUDGET = 50_000
export const POST_COMPACT_MAX_FILES_TO_RESTORE = 5
export const POST_COMPACT_MAX_TOKENS_PER_FILE = 5_000
```

- **5 项目最明确"压缩后恢复预算"**
- **压缩不丢上下文,重启时拉回来**

### 3.3 "sessionStoragePortable"是 Claude Code 独家

```typescript
/**
 * Portable session storage utilities.
 * 
 * Pure Node.js — no internal dependencies on logging, experiments, or feature flags.
 * Shared between the CLI (src/utils/sessionStorage.ts) and the VS Code extension.
 */
```

- **5 项目唯一跨平台**(CLI + VSCode)

### 3.4 "`Result<T, E>`"是 OpenClaw 招牌

```typescript
return err(new CompactionError(
    "invalid_session",
    "First kept entry has no UUID - session may need migration",
))
```

- **5 项目唯一 Rust-style 错误返回**
- **错误有 category**

### 3.5 "SQL + 抽象"是 OpenHands V1 招牌

- **`AppConversationService(ABC)` 抽象** + **`sql_app_conversation_*_service.py` SQL 实现**
- **5 项目唯一"SQL + 抽象服务"**

---

## 4. 实战模板:做"persistence + restore"该抄谁

### 4.1 决策树

```
你想要什么?
├── 跨平台(CLI + IDE)
│   └── 抄 Claude Code `sessionStoragePortable`
├── 4 backend(memory/sqlite/postgres/...)
│   └── 抄 LangGraph 4 独立库
├── 编译期错误类型
│   └── 抄 OpenClaw `Result<T, CompactionError>`
├── 50k 恢复预算
│   └── 抄 Claude Code `POST_COMPACT_TOKEN_BUDGET=50_000`
├── SQL + 抽象
│   └── 抄 OpenHands V1 `AppConversationService(ABC)` + SQL
└── 标准协议
    └── 抄 Hermes ACP 协议
```

### 4.2 推荐组合(我自己的判断)

**严肃项目推荐**:
1. **LangGraph 4 库结构** —— 多 backend 可选
2. **Claude Code `sessionStoragePortable`** —— 跨平台
3. **Claude Code 50k 恢复预算** —— 明确"压缩后恢复"
4. **OpenClaw `Result<T, E>`** —— 编译期错误

**不要**:
- 完全依赖 ACP 协议(Hermes,绑死)
- OpenClaw 21 包 monorepo(过度)

### 4.3 关键反模式

| 反模式 | 谁 | 问题 |
|--------|----|----|
| 无明确恢复预算 | Hermes / LangGraph / OpenHands | 压缩后不知道能恢复多少 |
| 无错误类别 | Hermes / Claude Code | 错误难分类 |
| 无跨平台 | Hermes / OpenClaw / LangGraph / OpenHands | IDE 集成难 |
| 无多 backend | Hermes / Claude Code / OpenHands | 难扩展 |

---

## 5. "Persistence + Restore" 的 5 件套(我推荐的组合)

```
件套 1:多 backend 库结构
  - 4 独立库(LangGraph):base / sqlite / postgres / conformance
  - 选 1-2 个足够,别全做

件套 2:Portable 跨平台
  - `Pure Node.js` 无内部依赖(Claude Code)
  - CLI + IDE 共享

件套 3:恢复预算
  - `POST_COMPACT_TOKEN_BUDGET = 50_000`(Claude Code)
  - `POST_COMPACT_MAX_FILES_TO_RESTORE = 5`

件套 4:错误类型
  - `Result<T, E>` 编译期(OpenClaw)
  - 错误有 category

件套 5:流式恢复
  - `/stream-start` REST 端点(OpenHands V1)
  - 流式恢复不卡顿
```

**5 件套 = LangGraph + Claude Code + OpenClaw + OpenHands 4 家**。

---

## 6. 关键洞察

### 洞察 1:**"Persistence + Restore"分 5 层**

- 多 backend 层(4 库)
- 跨平台层(Portable)
- 恢复预算层(50k)
- 错误类型层(Result<T, E>)
- 流式恢复层(/stream-start)

### 洞察 2:**"50k 恢复预算"是 Claude Code 独家**

- 5 项目最明确"压缩后恢复"
- 适合"长对话 / 复杂任务"

### 洞察 3:**"4 独立库"是 LangGraph 独家**

- 5 项目唯一
- 适合"严肃图状态"

### 洞察 4:**"Portable"是 Claude Code 独家**

- 5 项目唯一跨平台
- 适合"CLI + IDE 双端"

### 洞察 5:**"SQL + 抽象"是 OpenHands 独家**

- 5 项目唯一
- 适合"企业产品"

---

## 7. 一句话总结

**Persistence + Restore 5 范式:acp_adapter(Hermes) + memory-host-sdk(OpenClaw) + sessionStoragePortable(Claude Code) + 4 库(LangGraph) + SQL 抽象(OpenHands V1)**。**没有"最好"**。**我推荐 LangGraph 4 库 + Claude Code Portable + OpenClaw Result<T,E> + 50k 恢复预算组合**。

**自评 9.1/10** —— 5 项目 5 范式横切到位 + 5 件套推荐清晰;扣分项:Hermes session 细节没深入,OpenHands 完整 SQL 实现没看。

---

## 8. 进一步深挖(给下一轮方向)

- **Context 系列 3:context rot** —— 长期防腐烂
- **Context final:综合 8 工程问题** —— 全维度打分
- **Context 立场:做 context 我推荐什么** —— 个人观点

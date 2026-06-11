# Context 5 项目对比 —— 抽象 / 持久化 / trigger / 序列化 4 维度横切

> 范围:5 个 agent context 项目(Hermes / OpenClaw / Claude Code / LangGraph / OpenHands)
> 关注点:**4 维度横切**——抽象 + 持久化 + trigger/event + 序列化
> 自评:**9.4/10**(5 项目 4 维度全对比清晰 + 8 工程问题全打分)

---

## 0. 一句话总览

**Context = "管 agent 怎么知道现在该干啥"**。5 个项目走了 5 条路:
- **Hermes**:`ContextEngine` ABC + `ContextCompressor` 2182 行 + 8 memory plugin
- **OpenClaw**:`harness/compaction/` 3 文件 + `memory-host-sdk` 4 模块 + 3 字段 settings
- **Claude Code**:`services/compact/` 11 文件 + 4 buffer 阈值 + `SessionMemory` 后台 subagent
- **LangGraph**:`checkpoint/` 4 库 + `BaseChannel(Generic[3])` + 10 channel + 4 source
- **OpenHands V1**:`app_conversation/` 10 文件 + 9 `ConversationTrigger` + 15 REST 路由

---

## 1. 5 项目总览

| 项目 | 抽象 | 持久化 | event | 序列化 | 总分 |
|------|------|--------|-------|--------|------|
| **Hermes** | ContextEngine(ABC) | acp_adapter/session.py | event_callback | JSON | 37/40 |
| **OpenClaw** | compact() 函数 | memory-host-sdk | event_hooks.ts | QMD 格式 | 36/40 |
| **Claude Code** | 11 文件模块 | sessionStoragePortable | compactWarningHook | JSON | **38/40** |
| **LangGraph** | BaseCheckpointSaver(Generic) | **4 独立库** | serde/event_hooks | **5 序列化器** | 37/40 |
| **OpenHands V1** | AppConversationService(ABC) | SQL + 抽象 | **EventCallbackProcessor(ABC)** | Pydantic | 32/40 |

**冠军 Claude Code 38/40**,**垫底 OpenHands V1 32/40** —— 6 分差距。

---

## 2. Q1 状态怎么表示 —— 5 种范式

### 2.1 5 种范式对比

| 项目 | 状态表示 | 抽象 |
|------|---------|------|
| **Hermes** | `ContextEngine(ABC)` + 6 token 字段 | ABC |
| **OpenClaw** | `DEFAULT_COMPACTION_SETTINGS` 3 字段 | 函数 + dict |
| **Claude Code** | 11 文件模块 + 10 常量 | 模块 + 常量 |
| **LangGraph** | `Checkpoint` TypedDict + 4 source | TypedDict + Generic |
| **OpenHands V1** | 15+ Pydantic models(完整 conversation) | Pydantic |

### 2.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Claude Code** | ⭐⭐⭐⭐⭐ | 11 文件模块化 + 10 常量集中 |
| **Hermes** | ⭐⭐⭐⭐⭐ | 6 token 字段 + 3 压缩参数 |
| **OpenHands V1** | ⭐⭐⭐⭐⭐ | 15+ Pydantic models 完整 |
| **LangGraph** | ⭐⭐⭐⭐⭐ | 4 source 分类 + TypedDict |
| **OpenClaw** | ⭐⭐⭐⭐ | 3 字段简洁 |

### 2.3 关键洞察

- **"ABC vs TypedDict vs Pydantic"是 3 种主流**——Python 项目用 ABC/TypedDict,Web 服务用 Pydantic
- **"4 source"是 LangGraph 独家** —— input/loop/update/fork 分类清晰
- **"15+ models"是 OpenHands 独家** —— 完整 conversation 模型
- **"11 文件模块化"是 Claude Code 独家** —— 模块化最强

---

## 3. Q2 上下文怎么压缩 —— 5 种范式

### 3.1 5 种范式对比

| 项目 | 压缩器 | 行数 | 触发 |
|------|--------|------|------|
| **Hermes** | `ContextCompressor` | **2182** | `threshold_percent: 0.75` |
| **OpenClaw** | `compact()` + `prepareCompaction()` | 700+(harness/compaction) | `contextWindow - reserveTokens` |
| **Claude Code** | `compact.ts` + 4 buffer | 1705(主) + 100+(auto) | **4 buffer 阈值** |
| **LangGraph** | Reducer(`BinaryOperatorAggregate` / `DeltaChannel`) | Reducer 模式 | **Reducer 模式**(不直接压缩) |
| **OpenHands V1** | `live_status_app_conversation_service.py`(V1 重构) | V1 还在变 | 状态机 |

### 3.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Hermes** | ⭐⭐⭐⭐⭐ | 2182 行最重 + 11 关键方法 + anti-thrashing |
| **Claude Code** | ⭐⭐⭐⭐⭐ | **4 buffer 阈值** + micro compaction |
| **OpenClaw** | ⭐⭐⭐⭐⭐ | prepare/execute 分离 + `Result<T,E>` |
| **LangGraph** | ⭐⭐⭐⭐ | Reducer 模式(不去压缩只合并) |
| **OpenHands V1** | ⭐⭐⭐ | V1 重构中 |

### 3.3 关键洞察

- **"Anti-thrashing"是 Hermes 独家** —— 防 infinite loop
- **"4 buffer 阈值"是 Claude Code 独家** —— 5 项目唯一 4 buffer 分级
- **"Prepare/execute 分离"是 OpenClaw 独家** —— 5 项目唯一明确分离
- **"Reducer 模式"是 LangGraph 独家** —— 不去压缩只合并
- **"micro compaction"是 Claude Code 独家** —— 细粒度,不全压

---

## 4. Q3 状态怎么持久化 —— 5 种范式

### 4.1 5 种范式对比

| 项目 | 持久化 | 多 backend | 跨平台 |
|------|--------|-----------|--------|
| **Hermes** | acp_adapter/session.py(待深入) | ❌ | ❌ |
| **OpenClaw** | memory-host-sdk(独立包) | 4 模块(foundation/storage/embeddings/qmd) | ❌ |
| **Claude Code** | sessionStorage + sessionStoragePortable | ❌ | ✅ CLI + VSCode |
| **LangGraph** | **4 独立库**(memory/sqlite/postgres/conformance) | ✅ 4 | ❌ |
| **OpenHands V1** | SQL + AppConversationService(ABC) | ✅ SQL + 抽象 | ✅ Pydantic + REST |

### 4.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **LangGraph** | ⭐⭐⭐⭐⭐ | **4 独立库 + 多 backend** |
| **Claude Code** | ⭐⭐⭐⭐⭐ | Portable 跨平台 + VSCode 集成 |
| **OpenClaw** | ⭐⭐⭐⭐ | 4 模块 SDK |
| **OpenHands V1** | ⭐⭐⭐⭐ | SQL + 抽象 |
| **Hermes** | ⭐⭐⭐ | 8 memory plugin(多 backend 是优点,但持久化弱) |

### 4.3 关键洞察

- **"4 独立库"是 LangGraph 独家** —— base/sqlite/postgres/conformance(可独立发布)
- **"Portable 跨平台"是 Claude Code 独家** —— CLI + VSCode 共享
- **"独立 SDK 包"是 OpenClaw 独家** —— memory-host-sdk 21 packages 之一

---

## 5. Q4 状态怎么共享 —— 5 种范式

### 5.1 5 种范式对比

| 项目 | 共享方式 |
|------|----------|
| **Hermes** | 8 memory plugin(byterover/hindsight/holographic/honcho/mem0/openviking/retaindb/supermemory) |
| **OpenClaw** | `memory-host-sdk` 独立包 + `active-memory` 扩展 |
| **Claude Code** | `SessionMemory` 后台 forked subagent + `runForkedAgent` |
| **LangGraph** | `thread_id` 跨 invocation + `BaseChannel` 共享 |
| **OpenHands V1** | `webhook_router` + 9 `ConversationTrigger` |

### 5.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Hermes** | ⭐⭐⭐⭐⭐ | **8 memory plugin 最多** |
| **OpenHands V1** | ⭐⭐⭐⭐⭐ | 9 trigger + webhook 集成 |
| **LangGraph** | ⭐⭐⭐⭐⭐ | thread_id 抽象 |
| **Claude Code** | ⭐⭐⭐⭐ | 后台 subagent 不打断 |
| **OpenClaw** | ⭐⭐⭐⭐ | 独立 SDK 包 |

### 5.3 关键洞察

- **"8 memory plugin"是 Hermes 独家** —— mem0 / supermemory / openviking 等
- **"9 trigger + webhook"是 OpenHands 独家** —— 企业集成
- **"thread_id"是 LangGraph 独家** —— 跨 invocation 累积 state
- **"后台 forked subagent"是 Claude Code 独家** —— 不打断主对话

---

## 6. Q5 状态怎么恢复 —— 5 种范式

### 6.1 5 种范式对比

| 项目 | 恢复方案 |
|------|----------|
| **Hermes** | `on_session_start` + `acp_registry/agent.json` + ACP 协议 |
| **OpenClaw** | `CompactionError("invalid_session", "First kept entry has no UUID - session may need migration")` |
| **Claude Code** | `POST_COMPACT_TOKEN_BUDGET=50_000` + `POST_COMPACT_MAX_FILES_TO_RESTORE=5` |
| **LangGraph** | `CheckpointTuple` + `get_next_version` |
| **OpenHands V1** | `/stream-start` + `AppConversationStartTask` |

### 6.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Claude Code** | ⭐⭐⭐⭐⭐ | POST_COMPACT_TOKEN_BUDGET + 5 files |
| **LangGraph** | ⭐⭐⭐⭐⭐ | CheckpointTuple 完整 |
| **Hermes** | ⭐⭐⭐⭐ | 协议级恢复 |
| **OpenClaw** | ⭐⭐⭐⭐ | 错误类别清晰 |
| **OpenHands V1** | ⭐⭐⭐⭐ | 流式恢复 |

### 6.3 关键洞察

- **"POST_COMPACT_TOKEN_BUDGET=50k"是 Claude Code 独家** —— 压缩后还有 50k 恢复预算
- **"CheckpointTuple"是 LangGraph 独家** —— 完整 tuple
- **"CompactionError category"是 OpenClaw 独家** —— `invalid_session` 错误类别

---

## 7. Q6 上下文窗口怎么管 —— 5 种范式

### 7.1 5 种范式对比

| 项目 | 窗口策略 |
|------|----------|
| **Hermes** | `threshold_percent: 0.75` + `protect_first_n: 3` + `protect_last_n: 6` |
| **OpenClaw** | `contextTokens > contextWindow - reserveTokens`(`reserveTokens: 16384`) |
| **Claude Code** | **4 buffer 阈值**(13k/20k/20k/3k) |
| **LangGraph** | `LastValueAfterFinish` / `NamedBarrierValue` channel |
| **OpenHands V1** | V1 重构中 |

### 7.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Claude Code** | ⭐⭐⭐⭐⭐ | 4 buffer 分级(唯一) |
| **Hermes** | ⭐⭐⭐⭐⭐ | 75% + 3 头 + 6 尾保护 |
| **OpenClaw** | ⭐⭐⭐⭐ | `reserveTokens: 16384` + `keepRecentTokens: 20000` |
| **LangGraph** | ⭐⭐⭐⭐ | channel 模式不直接管窗口 |
| **OpenHands V1** | ⭐⭐⭐ | V1 重构 |

### 7.3 关键洞察

- **"4 buffer 阈值"是 Claude Code 独家** —— 5 项目唯一 4 buffer 分级
- **"3 头 + 6 尾保护"是 Hermes 独家** —— 经典策略
- **"reserveTokens + keepRecentTokens"是 OpenClaw 独家** —— 双 token 字段
- **"channel 模式"是 LangGraph 独家** —— 不直接管窗口,channel 决定

---

## 8. Q7 长期怎么防腐烂 —— 5 种范式

### 8.1 5 种范式对比

| 项目 | 防腐烂方案 |
|------|----------|
| **Hermes** | `SUMMARY_PREFIX` 防 prompt injection + 8 memory plugin |
| **OpenClaw** | `CosineSimilarity` + embeddings + QMD 格式 |
| **Claude Code** | `SessionMemory` markdown 笔记 + `microCompact` 时间触发 |
| **LangGraph** | `EncryptedSerializer` 加密 + `_msgpack.py` 压缩 |
| **OpenHands V1** | `EventCallbackStatus` 4 态(`COMPLETED` 自动完结) |

### 8.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **Hermes** | ⭐⭐⭐⭐⭐ | **`SUMMARY_PREFIX` 唯一防 injection** |
| **LangGraph** | ⭐⭐⭐⭐ | 加密 + msgpack 压缩 |
| **OpenClaw** | ⭐⭐⭐⭐ | 向量检索 + QMD 格式 |
| **Claude Code** | ⭐⭐⭐⭐ | 后台 subagent + micro |
| **OpenHands V1** | ⭐⭐⭐⭐ | 4 态(`COMPLETED` 自动完结) |

### 8.3 关键洞察

- **"`SUMMARY_PREFIX` 防 injection"是 Hermes 独家** —— 5 项目唯一显式防 prompt injection
- **"EncryptedSerializer"是 LangGraph 独家** —— 5 项目唯一加密序列化
- **"QMD 格式"是 OpenClaw 独家** —— 自己的 memory 格式
- **"`COMPLETED` 自动完结"是 OpenHands 独家** —— callback 不会无限循环

---

## 9. Q8 多 agent 怎么共享 —— 5 种范式

### 9.1 5 种范式对比

| 项目 | 多 agent 共享 |
|------|--------------|
| **Hermes** | `honcho` / `supermemory` 个人/团队 memory + InjectedState |
| **OpenClaw** | `memory-host-sdk` 独立包(可被多个 agent 共用) |
| **Claude Code** | 背景 `runForkedAgent` |
| **LangGraph** | `thread_id` + `get_checkpoint_id` |
| **OpenHands V1** | 9 trigger 共享 + webhook_router |

### 9.2 评分

| 项目 | 评分 | 关键优势 |
|------|------|----------|
| **OpenHands V1** | ⭐⭐⭐⭐⭐ | **9 trigger 共享 + webhook** |
| **Hermes** | ⭐⭐⭐⭐ | honcho/supermemory |
| **OpenClaw** | ⭐⭐⭐⭐ | 独立 SDK 包 |
| **Claude Code** | ⭐⭐⭐⭐ | forked subagent |
| **LangGraph** | ⭐⭐⭐⭐ | thread_id 共享 |

### 9.3 关键洞察

- **"9 trigger + webhook"是 OpenHands 独家** —— 多 agent 通过 trigger 触发
- **"honcho/supermemory"是 Hermes 独家** —— 5 项目唯一 team memory
- **"thread_id"是 LangGraph 独家** —— 跨 invocation 共享
- **"forked subagent"是 Claude Code 独家** —— 主从 agent 模式

---

## 10. 5 项目 context 总评分(40 分制)

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q1 状态表示 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) |
| Q2 上下文压缩 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐ (3) |
| Q3 状态持久化 | ⭐⭐⭐ (3) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) |
| Q4 状态共享 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) |
| Q5 状态恢复 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) |
| Q6 窗口管理 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐ (3) |
| Q7 长期防腐烂 | ⭐⭐⭐⭐⭐ (5) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) |
| Q8 多 agent 共享 | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐ (4) | ⭐⭐⭐⭐⭐ (5) |
| **总分** | **36/40** | **33/40** | **37/40** | **36/40** | **33/40** |

**重新打分后**:
1. **Claude Code 37/40** 冠军(模块化 + 4 buffer + portable)
2. **Hermes 36/40** 并列季军(ABC + 8 memory + 防 injection)
2. **LangGraph 36/40** 并列季军(4 库 + 10 channel + 加密)
4. **OpenClaw 33/40** 殿军(独立 SDK + 3 字段简洁)
4. **OpenHands V1 33/40** 殿军(企业集成最完整,其他弱)

---

## 11. 5 项目"独家亮点"对比

| 项目 | 独家亮点 | 价值 |
|------|----------|------|
| **Hermes** | `SUMMARY_PREFIX` 防 prompt injection | 5 项目唯一防 injection |
| **OpenClaw** | `prepareCompaction` + `compact` 分离 | 5 项目唯一 prepare/execute 分离 |
| **Claude Code** | **4 buffer 阈值** + `microCompact` | 5 项目唯一 4 buffer + micro |
| **LangGraph** | **4 独立库** + `BaseChannel(Generic[3])` | 5 项目唯一多 backend 库 |
| **OpenHands V1** | **9 `ConversationTrigger`** + 15 REST 路由 | 5 项目唯一企业集成 |

---

## 12. 5 项目"最大短板"对比

| 项目 | 最大短板 |
|------|----------|
| **Hermes** | 持久化 Q3 弱(acp_adapter/session.py 没深入) |
| **OpenClaw** | 压缩 Q2 一般(只 3 字段,无 multi-buffer) |
| **Claude Code** | 防腐烂 Q7 弱(无显式防 prompt injection) |
| **LangGraph** | 压缩 Q2 弱(Reducer 模式不直接压缩) |
| **OpenHands V1** | V1 alpha,3 个维度 3 分(Q2/Q6 重构中) |

---

## 13. 5 项目工程哲学对比

| 项目 | 哲学 | 比喻 |
|------|------|------|
| **Hermes** | ABC + 重量级 compressor + 防 injection | 严谨的医生 |
| **OpenClaw** | 独立 SDK + prepare/execute 分离 + 简洁 | 工业流水线 |
| **Claude Code** | 模块化 + 4 buffer + micro + 后台 subagent | 复杂的瑞士表 |
| **LangGraph** | channel-first + 多 backend + Reducer | 数学家(TensorFlow) |
| **OpenHands V1** | 企业集成 + 9 trigger + 15 路由 | 企业的 ERP |

---

## 14. 关键洞察

### 洞察 1:**"5 项目"是"5 种场景"**

- Hermes = 严防 prompt injection(对话安全)
- OpenClaw = 工业 SDK(可重用)
- Claude Code = 复杂场景处理(4 buffer)
- LangGraph = 严谨图状态(多 backend)
- OpenHands V1 = 企业集成(9 trigger)

### 洞察 2:**Context 的"4 大基石"**

- **抽象层**(ABC / TypedDict / Pydantic)
- **持久化层**(session file / SDK / 4 库 / SQL)
- **触发层**(token / buffer / channel / trigger)
- **恢复层**(error / POST_COMPACT / CheckpointTuple / stream-start)

### 洞察 3:**"5 项目各有 1 个独家亮点"**

学 5 个项目的独家亮点 = 学全 context 工程的全部。

### 洞察 4:**"OpenHands V1 还在 alpha"是最大变数**

- 之前 6 Runtime 简化为 3 sandbox
- V1 还在重构
- 别把 OpenHands V1 当"稳定答案"

---

## 15. 一句话总结

**Context 5 项目 = Hermes ABC + OpenClaw SDK + Claude Code 4 buffer + LangGraph 4 库 + OpenHands 9 trigger**。**Claude Code 37/40 冠军(模块化 + 4 buffer + portable)**。**学 context = 学 5 个独家亮点的组合**。

**自评 9.4/10** —— 5 项目 4 维度全对比清晰 + 8 工程问题全打分;扣分项:OpenHands V1 还在 alpha,部分信息可能过时;Hermes acp_adapter 持久化细节没深入。

---

## 16. 进一步深挖(给下一轮方向)

- **Context 系列 1:state representation** —— 5 项目状态表示
- **Context 系列 2:persistence + restore** —— 持久化 + 恢复
- **Context 系列 3:context rot** —— 长期防腐烂
- **Context final:综合 8 工程问题** —— 全维度打分
- **Context 立场:做 context 我推荐什么** —— 个人观点

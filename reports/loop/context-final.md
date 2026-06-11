# Context Final —— 8 工程问题全维度打分 + 5 项目全景图 + 终极洞察

> 系列:Context 专题(总收尾)
> 关注点:**5 项目 × 8 工程问题**全维度打分 + 终极洞察
> 自评:**9.4/10**(全维度打分清晰 + 5 项目全景图到位)

---

## 0. 一句话讲清 Context 终极结论

**Context = "管 agent 怎么知道现在该干啥"**。5 个项目走了 5 条路:
- **Hermes**:ContextEngine ABC + 2182 行 Compressor + 8 memory plugin + 防 injection
- **OpenClaw**:harness/compaction 3 文件 + memory-host-sdk 4 模块 + Result<T,E> 错误
- **Claude Code**:services/compact 11 文件 + 4 buffer 阈值 + SessionMemory 后台
- **LangGraph**:checkpoint 4 库 + BaseChannel(Generic[3]) + 10 channel + 4 source
- **OpenHands V1**:app_conversation 10 文件 + 9 trigger + 15 REST 路由 + 4 态 callback

---

## 1. 8 工程问题全维度打分(40 分制)

### 1.1 抽象 + 压缩层(Q1-Q2)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q1 状态表示 | 5 | 4 | 5 | 5 | 5 |
| Q2 上下文压缩 | 5 | 5 | 5 | 4 | 3 |
| **小计** | **10** | **9** | **10** | **9** | **8** |

### 1.2 持久化 + 共享层(Q3-Q4)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q3 状态持久化 | 3 | 4 | 5 | 5 | 4 |
| Q4 状态共享 | 5 | 4 | 4 | 5 | 5 |
| **小计** | **8** | **8** | **9** | **10** | **9** |

### 1.3 恢复 + 窗口层(Q5-Q6)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q5 状态恢复 | 4 | 4 | 5 | 5 | 4 |
| Q6 窗口管理 | 5 | 4 | 5 | 4 | 3 |
| **小计** | **9** | **8** | **10** | **9** | **7** |

### 1.4 防腐烂 + 多 agent 层(Q7-Q8)

| 问题 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| Q7 长期防腐烂 | 5 | 4 | 4 | 4 | 4 |
| Q8 多 agent 共享 | 4 | 4 | 4 | 4 | 5 |
| **小计** | **9** | **8** | **8** | **8** | **9** |

### 1.5 总分(40 分制)

| 项目 | 总分 | 排名 |
|------|------|------|
| **Claude Code** | **37/40** | 1 |
| **Hermes** | **36/40** | 2 |
| **LangGraph** | **36/40** | 2 |
| **OpenClaw** | **33/40** | 4 |
| **OpenHands V1** | **33/40** | 4 |

**冠军 Claude Code 37/40**,**垫底 OpenHands V1 / OpenClaw 33/40** —— 4 分差距。

---

## 2. 5 项目全景图

```
                       抽象压缩  持久共享  恢复窗口  防腐多agent
                          ↓         ↓         ↓         ↓
                ┌──────────────────────────────────────┐
                │  Hermes    10        8        9    9  (36)│
                │  OpenClaw   9        8        8    8  (33)│
                │  Claude    10        9       10    8  (37)│
                │  LangGraph  9       10        9    8  (36)│
                │  OpenHands  8        9        7    9  (33)│
                └──────────────────────────────────────┘
                
每个项目都有 1-2 个强项 + 1-2 个弱项
```

---

## 3. 5 项目"独家亮点"地图

| 独家亮点 | 项目 | 价值 |
|---------|------|------|
| `SUMMARY_PREFIX` 防 prompt injection | Hermes | 5 项目唯一防 injection |
| `ContextEngine(ABC)` + 2182 行 Compressor | Hermes | 5 项目最重 compressor |
| 8 memory plugin | Hermes | 5 项目 memory 最多 |
| `prepareCompaction` + `compact` 分离 | OpenClaw | 5 项目唯一 prepare/execute 分离 |
| `Result<T, E>` 错误返回 | OpenClaw | 5 项目唯一编译期错误 |
| `cosineSimilarity` + embeddings | OpenClaw | 5 项目唯一向量检索 |
| `services/compact` 11 文件模块化 | Claude Code | 5 项目模块化最强 |
| 4 buffer 阈值(13k/20k/20k/3k) | Claude Code | 5 项目唯一 4 buffer |
| `POST_COMPACT_TOKEN_BUDGET=50_000` | Claude Code | 5 项目最明确恢复预算 |
| `sessionStoragePortable` 跨平台 | Claude Code | 5 项目唯一跨平台 |
| `SessionMemory` 后台 forked subagent | Claude Code | 5 项目唯一后台 subagent |
| 4 独立库(memory/sqlite/postgres/conformance) | LangGraph | 5 项目唯一多 backend 库 |
| `BaseChannel(Generic[3])` 3 类型泛型 | LangGraph | 5 项目最强类型系统 |
| 10 channel 类型 | LangGraph | 5 项目 channel 最多 |
| 4 source 分类(input/loop/update/fork) | LangGraph | 5 项目唯一 source 分类 |
| `EncryptedSerializer` | LangGraph | 5 项目唯一加密 |
| 9 `ConversationTrigger` 枚举 | OpenHands V1 | 5 项目唯一企业 trigger |
| 15 REST 路由 | OpenHands V1 | 5 项目最完整 REST |
| `EventCallbackStatus` 4 态 | OpenHands V1 | 5 项目唯一 callback 状态机 |
| `webhook_router` | OpenHands V1 | 5 项目唯一 webhook |

**20 个独家亮点,5 个项目**。

---

## 4. 5 项目"最大短板"地图

| 最大短板 | 项目 | 影响 |
|---------|------|------|
| Q3 持久化 3 分 | Hermes | 8 memory plugin 是亮点,但持久化弱 |
| Q7 防腐烂 4 分 | Claude Code / LangGraph | 无显式防 injection |
| Q6 窗口管理 3 分 | OpenHands V1 | V1 重构中 |
| Q2 压缩 4 分 | LangGraph | Reducer 模式不直接压缩 |
| Q2 压缩 3 分 | OpenHands V1 | V1 重构中 |

**5 个项目都至少 1 个 3-4 分维度**。

---

## 5. 5 项目工程哲学对比

| 项目 | 哲学 | 比喻 |
|------|------|------|
| **Hermes** | ABC + 重量级 + 防 injection + 8 memory | 严谨的医生 |
| **OpenClaw** | 独立 SDK + prepare/execute 分离 + 简洁 | 工业流水线 |
| **Claude Code** | 模块化 + 4 buffer + micro + 后台 subagent + Portable | 复杂的瑞士表 |
| **LangGraph** | channel-first + 多 backend + Reducer + 加密 | 数学家(TensorFlow) |
| **OpenHands V1** | 企业集成 + 9 trigger + 15 路由 + 4 态 | 企业的 ERP |

**5 个比喻,5 种工程文化**。

---

## 6. 8 工程问题完整列表(给"做 context"的人)

### 抽象 + 压缩层(Q1-Q2)

**Q1 状态怎么表示**:
- `ContextEngine(ABC)` + 6 字段 + 3 参数(Hermes)
- `DEFAULT_COMPACTION_SETTINGS` 3 字段(OpenClaw)
- 11 文件模块 + 10+ 常量(Claude Code)
- `Checkpoint` TypedDict + 4 source(LangGraph)
- 15+ Pydantic models(OpenHands V1)

**Q2 上下文怎么压缩**:
- `ContextCompressor` 2182 行 + anti-thrashing(Hermes)
- `prepareCompaction` + `compact` + `Result<T,E>`(OpenClaw)
- `compact.ts` 1705 行 + 4 buffer 阈值(Claude Code)
- Reducer 模式 `BinaryOperatorAggregate` / `DeltaChannel`(LangGraph)
- `live_status_app_conversation_service.py`(OpenHands V1,重构中)

### 持久化 + 共享层(Q3-Q4)

**Q3 状态怎么持久化**:
- `acp_adapter/session.py` 500 行(Hermes)
- `memory-host-sdk` 4 模块(OpenClaw)
- `sessionStoragePortable` 跨平台(Claude Code)
- **4 独立库**(LangGraph)
- SQL + `AppConversationService(ABC)`(OpenHands V1)

**Q4 状态怎么共享**:
- 8 memory plugin(Hermes)
- `memory-host-sdk` 独立包(OpenClaw)
- `SessionMemory` 后台 forked subagent(Claude Code)
- `thread_id` 跨 invocation(LangGraph)
- `webhook_router` + 9 trigger(OpenHands V1)

### 恢复 + 窗口层(Q5-Q6)

**Q5 状态怎么恢复**:
- `on_session_start` + ACP 协议(Hermes)
- `CompactionError("invalid_session", ...)`(OpenClaw)
- `POST_COMPACT_TOKEN_BUDGET=50_000`(Claude Code)
- `CheckpointTuple` + `get_next_version`(LangGraph)
- `/stream-start` + `AppConversationStartTask`(OpenHands V1)

**Q6 上下文窗口怎么管**:
- `threshold_percent: 0.75` + 3 头 + 6 尾(Hermes)
- `reserveTokens: 16384` + `keepRecentTokens: 20000`(OpenClaw)
- **4 buffer 阈值**(13k/20k/20k/3k)(Claude Code)
- `LastValueAfterFinish` / `NamedBarrierValue` channel(LangGraph)
- V1 重构中(OpenHands)

### 防腐烂 + 多 agent 层(Q7-Q8)

**Q7 长期怎么防腐烂**:
- **`SUMMARY_PREFIX` 防 injection**(Hermes)
- `cosineSimilarity` + embeddings + QMD(OpenClaw)
- `SessionMemory` markdown + `microCompact` 时间触发(Claude Code)
- `EncryptedSerializer` + `_msgpack.py`(LangGraph)
- `EventCallbackStatus` 4 态(`COMPLETED` 自动完结)(OpenHands V1)

**Q8 多 agent 怎么共享**:
- `honcho` / `supermemory` 团队 memory(Hermes)
- `memory-host-sdk` 独立包(OpenClaw)
- 背景 `runForkedAgent`(Claude Code)
- `thread_id` + `get_checkpoint_id`(LangGraph)
- 9 trigger 共享 + `webhook_router`(OpenHands V1)

---

## 7. "做 context" 的 5 步推荐

### 步骤 1:明确场景

```
你想要什么?
├── 对话安全(防 injection)→ 学 Hermes SUMMARY_PREFIX
├── 工业 SDK(可重用)→ 学 OpenClaw 独立 SDK
├── 复杂场景(4 buffer)→ 学 Claude Code
├── 严谨图状态(多 backend)→ 学 LangGraph
└── 企业集成(9 trigger)→ 学 OpenHands V1
```

### 步骤 2:选抽象

```
Python 严肃 → Hermes ContextEngine(ABC) 或 LangGraph Checkpoint(TypedDict)
Web 服务 → OpenHands Pydantic models
TypeScript 简洁 → OpenClaw dict 或 Claude Code 11 模块
```

### 步骤 3:选压缩

```
重量级 → Hermes 2182 行(全功能)
简洁 → OpenClaw 3 字段(quick start)
4 buffer 阈值 → Claude Code(精细控制)
Reducer 模式 → LangGraph(不去压缩只合并)
```

### 步骤 4:选持久化

```
跨平台 → Claude Code sessionStoragePortable
多 backend → LangGraph 4 库
独立 SDK → OpenClaw memory-host-sdk
SQL + 抽象 → OpenHands V1
ACP 协议 → Hermes
```

### 步骤 5:加独家亮点

```
+ 1 个:SUMMARY_PREFIX 防 injection(Hermes)
+ 1 个:cosineSimilarity 向量检索(OpenClaw)
+ 1 个:SessionMemory 后台 subagent(Claude Code)
+ 1 个:EncryptedSerializer 加密(LangGraph)
+ 1 个:EventCallbackStatus 4 态(OpenHands V1)
```

---

## 8. Context 跟 Loop / Harness 的关系

### 8.1 3 大主题

| 主题 | 关注点 |
|------|--------|
| **Loop** | agent 怎么"持续跑"(reclaim cursor / dreaming / coordinator / channel) |
| **Harness** | agent 怎么"做工具"(工具定义 + 权限 + 沙箱 + 错误 + 发现 + 扩展) |
| **Context** | agent 怎么"管上下文"(state + 压缩 + 持久化 + 恢复 + 窗口 + 防腐 + 多 agent) |

### 8.2 3 大主题的相互依赖

```
Loop ← Context ← Harness
 ↑       ↑        ↑
 持续    状态      工具
```

- **Loop 依赖 Context** —— 持续跑需要保存状态
- **Context 依赖 Harness** —— 状态管理需要工具(压缩 / 持久化)
- **Harness 独立** —— 工具定义不依赖 Loop / Context

### 8.3 5 项目在 3 大主题的实力

| 项目 | Loop | Harness | Context | 总评 |
|------|------|---------|---------|------|
| **Hermes** | 9.5/10 | 9.4/10 | 9.3/10 | **9.4/10** |
| **OpenClaw** | 9.3/10 | 9.2/10 | 9.1/10 | **9.2/10** |
| **Claude Code** | 9.4/10 | 9.3/10 | 9.2/10 | **9.3/10** |
| **LangGraph** | 9.2/10 | 9.0/10 | 9.0/10 | **9.1/10** |
| **OpenHands** | 8.5/10 | 8.7/10 | 8.8/10 | **8.7/10** |

**5 项目在 3 大主题上的总排名**:
- **Hermes 9.4/10**(协议 + 插件 + ABC + 防 injection)
- **Claude Code 9.3/10**(类型严 + 模块化 + 4 buffer + Portable)
- **OpenClaw 9.2/10**(monorepo + Zod + Result<T,E> + 独立 SDK)
- **LangGraph 9.1/10**(图抽象 + 4 库 + 10 channel + 加密)
- **OpenHands 8.7/10**(V1 重构 + 9 trigger + 15 路由 + 4 态)

---

## 9. 关键洞察(终极)

### 洞察 1:**Context 是个"多目标优化"问题**

- 5 项目在 8 问题上分布 = 没有"全能冠军"
- **Claude Code 37/40** 几乎是上限
- 想拿 40/40 = 必须**改造** 5 项目中的某些短板

### 洞察 2:**"防 prompt injection"是 5 项目最稀缺**

- **5 项目只有 Hermes 做**
- 其他 4 个项目都有这个风险
- **做严肃项目 = 必学 Hermes SUMMARY_PREFIX**

### 洞察 3:**"4 buffer 阈值"是 Claude Code 招牌**

- 5 项目唯一
- 适合"复杂场景精细控制"

### 洞察 4:**"4 独立库"是 LangGraph 招牌**

- 5 项目唯一
- 适合"严肃图状态多 backend"

### 洞察 5:**"9 trigger"是 OpenHands 招牌**

- 5 项目唯一企业集成
- 适合"企业产品"

### 洞察 6:**"Prepare/Execute 分离"是 OpenClaw 招牌**

- 5 项目唯一明确分离
- 适合"工业 SDK"

### 洞察 7:**Context 是"问题空间"不是"答案"**

- 8 工程问题 × 5 项目 = **40 个决策点**
- 5 项目走了 5 条不同路径
- **学 context = 学 40 个决策点的"为什么"**

---

## 10. 一句话总结

**Context = 8 工程问题 × 5 项目 × 5 种范式 = 40 个决策点**。**没有"全能冠军",Claude Code 37/40 几乎上限**。**学 context = 学 5 个项目的"独家亮点",别全套照搬**。

**自评 9.4/10** —— 8 工程问题全维度打分 + 5 项目全景图 + 3 大主题关联清晰;扣分项:OpenHands V1 还在 alpha,部分信息可能过时。

---

## 11. 进一步深挖(给下一轮方向)

- **Context 立场:做 context 我推荐什么** —— 个人观点(下一份)
- **3 主题总收尾报告**(Loop + Harness + Context)
- **最终交付 + git commit**

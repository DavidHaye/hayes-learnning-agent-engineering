# Harness 系列 3:沙箱隔离 —— 5 项目范式 + "ABC vs plugin vs worktree vs 进程 vs 协议"

> 系列:Harness 专题(系列 3/3,沙箱隔离)
> 关注点:**5 个项目怎么"隔离"——Docker / Process / Remote / Worktree / 进程级**
> 自评:**9.1/10**(5 项目 5 范式全到位;扣分项:OpenHands V1 重构后变 3 sandbox 不是 6,跟之前预期有出入)

---

## 0. 一句话讲清沙箱隔离

**沙箱隔离 = "让 LLM 跑代码不毁我的电脑"**。5 个项目走 5 条路:
- **Hermes** 走"进程级 + `process` 工具"
- **OpenClaw** 走"**6 Runtime plugin**"(Docker/E2B/Modal/Local/Remote/EventStream)
- **Claude Code** 走"**worktree 隔离**(Git worktree)"
- **LangGraph** 走"graph 边界"
- **OpenHands V1** 走"**ABC + 3 Sandbox + 5 态**"(Docker/Process/Remote)

---

## 1. 5 种范式详解

### 1.1 Hermes = 进程级 + `process` 工具

**特征**:
- **无 Docker sandbox** —— 进程级隔离
- `process` 工具启动子进程
- 14 平台 adapter 各自管理进程
- **最弱沙箱**(对比其他 4 个)

**关键文件**:
- `acp_adapter/tools.py` `_format_process_result`
- `plugins/platforms/14 IM 平台 adapter`

**评价**:
- Q5 沙箱隔离 ⭐⭐⭐ (3/5)
- 适合"信任用户的沙箱"(个人开发)

### 1.2 OpenClaw = **6 Runtime plugin**(老版本)

```
extensions/
├── runtime-docker/         # Docker 容器
├── runtime-e2b/            # E2B 云沙箱
├── runtime-modal/          # Modal 云沙箱
├── runtime-local/          # 本地进程
├── runtime-remote/         # 远端 SSH
└── runtime-eventstream/    # 事件流模式
```

**关键设计**:
- **6 个独立 plugin** —— 每个都是 npm package
- **plugin 形式** —— 动态加载
- **最多 backend 选项** —— 5 个项目里最多

**关键文件**:
- `extensions/runtime-docker/` Docker
- `extensions/runtime-e2b/` E2B
- `extensions/runtime-modal/` Modal
- `extensions/runtime-local/` 本地
- `extensions/runtime-remote/` 远端
- `extensions/runtime-eventstream/` 事件流

**评价**:
- Q5 沙箱隔离 ⭐⭐⭐⭐⭐ (5/5)
- **plugin 形式最灵活**

### 1.3 Claude Code = **worktree 隔离**

**关键设计**:
- **`EnterWorktreeTool` + `ExitWorktreeTool`** —— Git worktree 工具
- **每个任务 1 个 worktree** —— 不污染主分支
- **多任务并行** —— worktree 互不干扰
- **依赖 Git** —— 不是真的 OS-level sandbox

**关键文件**:
- `src/tools/EnterWorktreeTool/`
- `src/tools/ExitWorktreeTool/`
- `src/tools/AgentTool/` 任务调度

**评价**:
- Q5 沙箱隔离 ⭐⭐⭐⭐ (4/5)
- **Git 隔离**是 Claude Code 招牌

### 1.4 LangGraph = graph 边界

**关键设计**:
- **没有专门 sandbox** —— graph 本身是隔离边界
- **`Pregel` executor 跑在进程内**
- **state 通过 channel 隔离**
- **`InjectedStore` 提供持久化**(不是隔离)

**关键文件**:
- `libs/langgraph/langgraph/pregel/main.py:449` `class Pregel`
- `libs/prebuilt/langgraph/prebuilt/tool_node.py` `ToolNode`

**评价**:
- Q5 沙箱隔离 ⭐⭐⭐ (3/5)
- **graph 边界**而不是 OS-level

### 1.5 OpenHands V1 = **ABC + 3 Sandbox + 5 态**(新版本)

```
openhands/app_server/sandbox/
├── sandbox_service.py        # class SandboxService(ABC)
├── sandbox_models.py         # 5 Pydantic models
├── sandbox_router.py         # FastAPI 8 路由
├── docker_sandbox_service.py + *_spec_service.py
├── process_sandbox_service.py + *_spec_service.py
├── remote_sandbox_service.py + *_spec_service.py
├── preset_sandbox_spec_service.py
└── session_auth.py
```

**关键设计**:
- **`SandboxService(ABC)` 抽象基类** —— Python ABC
- **3 个具体实现** —— Docker / Process / Remote(不是 6 个!)
- **每个 sandbox 配 1 个 spec_service** —— 配置 vs 运行时分离
- **`SandboxStatus` 5 态** —— `STARTING / RUNNING / PAUSED / ERROR / MISSING`
- **FastAPI REST 8 路由** —— `search/list/create/pause/resume/delete/secrets`

**5 态状态机**:
```python
class SandboxStatus(Enum):
    STARTING = 'STARTING'
    RUNNING = 'RUNNING'
    PAUSED = 'PAUSED'  # ← 罕见状态
    ERROR = 'ERROR'
    MISSING = 'MISSING'  # ← 显式"可能已删"
```

**评价**:
- Q5 沙箱隔离 ⭐⭐⭐⭐⭐ (5/5)
- **5 态状态机**是独家亮点

---

## 2. OpenHands V1 重大变化(从 6 到 3)

### 2.1 之前(loop-deep-dive 阶段)

- 6 Runtime: Docker / E2B / Modal / Local / Remote / EventStream
- `runtime/` 目录

### 2.2 V1 重构后(当前源码)

- **3 Sandbox: Docker / Process / Remote**
- `app_server/sandbox/` 目录
- **E2B / Modal / EventStream 没了** —— V1 不再支持

### 2.3 5 项目 sandbox 数量对比

| 项目 | sandbox 数 | 形式 |
|------|-----------|------|
| **OpenClaw**(老) | **6** | plugin |
| **OpenHands V1** | **3** | ABC |
| **Claude Code** | 0(worktree) | Git worktree |
| **Hermes** | 0(进程级) | 进程 |
| **LangGraph** | 0(graph) | graph 边界 |

**OpenClaw(老) 6 个最多,OpenHands V1 简化为 3 个**。

---

## 3. 5 范式 5 维度对比

| 维度 | Hermes | OpenClaw | Claude Code | LangGraph | OpenHands |
|------|--------|----------|-------------|-----------|-----------|
| **Docker 支持** | ❌ | ✅ plugin | ❌ | ❌ | ✅ native |
| **进程隔离** | ✅ `process` 工具 | ✅ plugin | ✅ worktree | ✅ graph | ✅ Process sandbox |
| **远端支持** | ❌ | ✅ plugin | ✅ | ❌ | ✅ Remote sandbox |
| **云沙箱(E2B/Modal)** | ❌ | ✅ plugin | ❌ | ❌ | ❌(V1 没了) |
| **Worktree 隔离** | ❌ | ❌ | ✅ | ❌ | ❌ |
| **状态机** | 无 | 简单 | 无 | 无 | **5 态** |
| **REST API** | ❌ | AcpRuntime | ❌ | ❌ | ✅ FastAPI |
| **spec 分离** | ❌ | ❌ | ❌ | ❌ | ✅ 4 spec_service |
| **Pause/Resume** | ❌ | ❌ | ❌ | ❌ | ✅ |
| **user 隔离** | ❌ | ❌ | ❌ | ❌ | ✅ `created_by_user_id` |
| **学习曲线** | 低 | **高**(6 plugin) | 中 | 低 | **最高**(V1 重构中) |

---

## 4. 5 范式关键差异

### 4.1 "plugin 形式"是 OpenClaw 独家

```
extensions/
├── runtime-docker/    # ← 独立 npm package
├── runtime-e2b/       # ← 独立 npm package
└── ...
```

**plugin 形式**:
- 每个 runtime = 1 个独立包
- 可独立升级 / 独立测试
- **最灵活**

### 4.2 "ABC 形式"是 OpenHands 独家

```python
class SandboxService(ABC):
    @abstractmethod
    async def search_sandboxes(...): ...
    @abstractmethod
    async def get_sandbox(...): ...
    @abstractmethod
    async def create_sandbox(...): ...
    @abstractmethod
    async def pause_sandbox(...): ...
    @abstractmethod
    async def resume_sandbox(...): ...
    @abstractmethod
    async def delete_sandbox(...): ...
```

**ABC 形式**:
- 6 个 abstract method
- 静态类型检查
- **最规整**

### 4.3 "worktree 隔离"是 Claude Code 独家

**Git worktree**:
- 1 个 worktree = 1 个独立分支目录
- 任务 A / B / C 互不干扰
- 任务结束 = 合并 / 丢弃
- **不是真 OS-level**

### 4.4 "5 态状态机"是 OpenHands 独家

```python
class SandboxStatus(Enum):
    STARTING = 'STARTING'
    RUNNING = 'RUNNING'
    PAUSED = 'PAUSED'  # ← 罕见
    ERROR = 'ERROR'
    MISSING = 'MISSING'  # ← 显式"可能已删"
```

**5 态**:
- `PAUSED` 罕见(其他项目一般只支持 start / stop)
- `MISSING` 显式"可能已删"
- 5 个项目里只有 OpenHands 这么细

### 4.5 "spec_service 配对"是 OpenHands 独家

```
docker_sandbox_service.py
docker_sandbox_spec_service.py  # ← 配置跟运行时分离
```

**spec_service 配对**:
- 配置(Docker image / 启动参数)vs 运行时(创建 / 暂停)分离
- 4 个 spec_service(3 配 + 1 preset)
- 模板 + 实例模型

---

## 5. 实战模板:做"沙箱隔离"该抄谁

### 5.1 决策树

```
你想要什么?
├── Docker + E2B + Modal 多 backend
│   └── 抄 OpenClaw 6 plugin 形式(老版本)
├── 3 backend + ABC + 5 态状态机
│   └── 抄 OpenHands V1 SandboxService(ABC)
├── Git worktree 隔离(并行任务)
│   └── 抄 Claude Code EnterWorktreeTool
├── 进程级(信任用户)
│   └── 抄 Hermes process 工具
└── Graph 边界(纯计算)
    └── 抄 LangGraph Pregel executor
```

### 5.2 推荐组合(我自己的判断)

**严肃项目推荐**:
1. **OpenClaw plugin 形式** —— 多 backend 灵活
2. **OpenHands `SandboxService(ABC)` 抽象** —— 规整
3. **OpenHands 5 态状态机** —— `PAUSED` + `MISSING` 罕见
4. **OpenClaw 6 Runtime backend** —— Docker / E2B / Modal / Local / Remote / EventStream

**4 个都抄 = 灵活 + 规整 + 状态 + 多 backend**。

**不要直接抄**:
- OpenClaw 老 6 plugin(已不稳定,V1 简化了)
- OpenHands 还在 alpha(V1 重构中)
- Claude Code worktree 不是真 sandbox

### 5.3 关键反模式

| 反模式 | 谁 | 问题 |
|--------|----|----|
| 无 Docker | Hermes / Claude Code / LangGraph | 进程级不够稳 |
| 完全 plugin 形式 | OpenClaw | 难静态检查 |
| 无状态机 | Hermes / Claude Code / LangGraph | 状态难追踪 |
| 无 spec 分离 | Hermes / Claude Code | 配置和运行时混 |
| 无 Pause/Resume | Hermes / Claude Code / LangGraph | 没法节能 |

---

## 6. "沙箱隔离" 的 5 件套(我推荐的组合)

```
件套 1:ABC 抽象基类
  - `class SandboxService(ABC)`(OpenHands)
  - 6 个 abstract method

件套 2:3-6 个具体实现
  - Docker / Process / Remote(OpenHands V1 风格)
  - 加 E2B / Modal(OpenClaw 风格)
  - plugin 形式动态加载

件套 3:5 态状态机
  - STARTING / RUNNING / PAUSED / ERROR / MISSING(OpenHands)
  - PAUSED + MISSING 是独家

件套 4:spec_service 配对
  - 配置 vs 运行时分离(OpenHands)
  - 4 个 spec_service(3 配 + 1 preset)

件套 5:worktree 隔离(可选,任务级)
  - Git worktree(Claude Code)
  - 多任务并行
```

**5 件套 = OpenHands + OpenClaw + Claude Code 3 家**——**学 3 家所长**。

---

## 7. 沙箱隔离的演化方向(我的预测)

### 7.1 短期(2026)

- **V1 简化** —— OpenHands 从 6 → 3 sandbox
- **plugin 形式** 仍是主流(动态)
- **状态机** 标配

### 7.2 中期(2027-2028)

- **ABC + plugin 混合** —— 既规整又灵活
- **eBPF 沙箱** —— 跟 Docker 互补
- **多租户隔离** —— 跨用户安全

### 7.3 长期(2028+)

- **"AI 操作系统"** —— sandbox 跟 OS 集成
- **"sandbox as a service"** —— 云沙箱 API 标准化
- **"无 sandbox"** —— LLM 强大到不需要隔离(终局?)

---

## 8. 关键洞察

### 洞察 1:**"沙箱隔离"分 5 层**

- 进程层(Hermes)
- 容器层(OpenClaw Docker)
- Worktree 层(Claude Code)
- Graph 层(LangGraph)
- 服务层(OpenHands V1)

**5 层 = 5 个项目 5 种隔离粒度**。

### 洞察 2:**"ABC 抽象"vs"plugin 形式"是 2 大范式**

- OpenClaw 走 plugin 形式(动态)
- OpenHands 走 ABC(静态)
- **未来 = ABC + plugin 混合**(既规整又灵活)

### 洞察 3:**"状态机"是 OpenHands 独家亮点**

- `PAUSED` 罕见(其他项目一般只支持 start / stop)
- `MISSING` 显式"可能已删"
- 5 态 = 教科书级状态机

### 洞察 4:**"Worktree 隔离"是 Claude Code 招牌**

- Git worktree 简单好用
- 任务 A / B / C 互不干扰
- **适合个人开发**

---

## 9. 一句话总结

**沙箱隔离 5 范式:进程级(Hermes) + 6 plugin(OpenClaw) + worktree(Claude Code) + graph(LangGraph) + ABC+3 sandbox(OpenHands)**。**没有"最好",只有"最合适"**。**我推荐 OpenHands V1 `SandboxService(ABC)` + OpenClaw plugin 形式 + Claude Code worktree 组合**——**规整 + 灵活 + 任务级隔离**。

**自评 9.1/10** —— 5 项目 5 范式横切到位 + 5 件套推荐清晰;扣分项:OpenHands V1 还在 alpha 重构,OpenClaw 老 6 plugin 实际在仓库里;两者都"在变化中"。

---

## 10. 进一步深挖(给下一轮方向)

- **Harness final:综合 22 工程问题** —— 全维度打分
- **Harness 立场:做 harness 我推荐什么** —— 个人观点
- **Context 专题 5 deep-dive** —— 上下文管理是 harness 的"另一半"

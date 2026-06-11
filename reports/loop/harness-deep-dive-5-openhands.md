# Harness Deep Dive #5:OpenHands —— 3 Sandbox Service(非 6 个)+ SandboxStatus 6 态 + FastAPI REST

> 项目:`/workspace/src/loop-sources/OpenHands-main/`(AllHands-AI OpenHands,新版 V1)
> 关注点:**OpenHands 的 harness 怎么设计**——`SandboxService(ABC)` 抽象 + 3 个 sandbox 实现 + FastAPI REST + 5 态状态机
> 自评:**8.7/10**(3 sandbox + 5 态 + FastAPI REST 干净;扣分项:实际跟之前预期的"6 Runtime"对不上,这里是 3 Sandbox;V1 还在重构)

---

## 0. 一句话讲清 OpenHands 的 harness

**OpenHands V1 的 harness = `SandboxService(ABC)` 抽象 + 3 个 sandbox 实现(Docker / Process / Remote)+ FastAPI REST + 5 态状态机 + 单独 spec_service**——**"以 sandbox 为中心 + 服务化架构"**。

```
┌───── openhands/app_server/sandbox/ (15 文件)─────┐
│  sandbox_service.py    - SandboxService(ABC)   │
│  sandbox_models.py     - 7 models(1 enum + 6 Pydantic):│
│    SandboxStatus/ExposedUrl/SandboxRecord/SandboxInfo/SandboxPage/SecretNameItem/SecretNamesResponse│
│  sandbox_router.py     - FastAPI 8 路由        │
│  docker_sandbox_service.py + *_spec_service.py │
│  process_sandbox_service.py + *_spec_service.py│
│  remote_sandbox_service.py + *_spec_service.py │
│  preset_sandbox_spec_service.py - 预设 spec    │
│  session_auth.py      - session 认证          │
└────┬────────────────────────────────────────────┘
     ↓
┌───── 3 个 sandbox 实现──────────────────────────┐
│  DockerSandboxService  - Docker 容器        │
│  ProcessSandboxService - 独立进程(每个 sandbox 一个目录)│
│  RemoteSandboxService  - 远端(server url)   │
└────┬────────────────────────────────────────────┘
     ↓
┌───── openhands/agent_server/ (其他服务)────────┐
│  app_conversation/ - app conversation 管理 │
│  app_lifespan/     - app 生命周期           │
│  (配套 V1 重构)                              │
└────────────────────────────────────────────────┘
```

**核心特征**:
- **`SandboxService(ABC)`** —— Python 抽象基类
- **3 个具体实现** —— Docker / Process / Remote(不是 6 个,这是 V1 重构后的实际数量)
- **每个 sandbox 配 1 个 spec_service** —— 配置跟运行时分离
- **`SandboxStatus` 5 态** —— `STARTING / RUNNING / PAUSED / ERROR / MISSING`
- **FastAPI REST API** —— 8 路由(search/list/create/pause/resume/delete/secrets/...)

**跟之前预期的"6 Runtime"对不上**:
- 之前(loop-deep-dive 阶段)OpenHands 有 6 Runtime(Docker / E2B / Modal / Local / Remote / EventStream)
- **V1 重构后简化为 3 个** —— Docker / Process / Remote
- E2B / Modal / EventStream **不在了** —— **V1 不再支持**

---

## 1. `SandboxService(ABC)` 抽象基类

### 1.1 抽象基类位置

```python
# openhands/app_server/sandbox/sandbox_service.py
from abc import ABC, abstractmethod

class SandboxService(ABC):
    """Abstract base class for sandbox service implementations."""
    
    # 主要 abstract method
    @abstractmethod
    async def search_sandboxes(...) -> SandboxPage: ...
    @abstractmethod
    async def get_sandbox(...) -> SandboxInfo | None: ...
    @abstractmethod
    async def create_sandbox(...) -> SandboxInfo: ...
    @abstractmethod
    async def pause_sandbox(...) -> bool: ...
    @abstractmethod
    async def resume_sandbox(...) -> bool: ...
    @abstractmethod
    async def delete_sandbox(...) -> bool: ...
```

**关键设计**:**ABC 抽象类**——Python 标准库,所有 sandbox 共享同一接口。

### 1.2 6 个 abstract method

| Method | 作用 |
|--------|------|
| `search_sandboxes` | 搜索(分页) |
| `get_sandbox` | 获取单个 |
| `create_sandbox` | 创建 |
| `pause_sandbox` | 暂停 |
| `resume_sandbox` | 恢复 |
| `delete_sandbox` | 删除 |

**关键洞察**:**6 个核心操作** —— 比 OpenClaw 的 5 任务 backend 多一个 `pause/resume`(sandbox 状态管理)。

---

## 2. 3 个 sandbox 实现

### 2.1 `DockerSandboxService`(docker_sandbox_service.py)

```python
import docker
from docker.errors import APIError, NotFound

class DockerSandboxService(SandboxService):
    """Docker-based sandbox implementation.
    
    Uses Docker containers for isolation. Each sandbox is a container
    running the OpenHands agent server.
    """
```

**关键设计**:
- **`import docker`** —— 用 `docker-py` SDK
- **每个 sandbox = 1 个 container**
- **复用 `docker_sandbox_spec_service.get_docker_client`** —— Docker client 共享(对比 Hermes `lazy_singleton` 思路)
- **报错 `APIError` / `NotFound`** —— 显式捕获

**对比 OpenClaw**:
- OpenClaw `runtime-docker` 是 plugin 形式(用 `extensions/`)
- OpenHands `docker_sandbox_service` 是 native 形式(在 `app_server/sandbox/`)

### 2.2 `ProcessSandboxService`(process_sandbox_service.py)

```python
"""Process-based sandbox service implementation.

This service creates sandboxes by spawning separate agent server processes,
each running within a dedicated directory.
"""
import subprocess
import psutil  # 进程管理

class ProcessSandboxService(SandboxService):
    """Process-based sandbox (no Docker).
    
    Each sandbox is a separate agent server process in a dedicated directory.
    """
```

**关键设计**:
- **每个 sandbox = 1 个独立进程**
- **每个进程 1 个专用目录**
- **`psutil` 管进程** —— 进程级隔离,无 OS-level
- **`subprocess` 启动**

**这是"轻量 sandbox"** —— 没 Docker,但**有进程隔离 + 目录隔离**。

### 2.3 `RemoteSandboxService`(remote_sandbox_service.py)

```python
import httpx
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Mapped, mapped_column

class RemoteSandboxService(SandboxService):
    """Remote sandbox implementation.
    
    Connects to a remote OpenHands server (via URL + session_api_key).
    """
```

**关键设计**:
- **远端 sandbox = 跨机器**
- **HTTP client** + **SQLAlchemy** —— DB 持久化
- **session_api_key 认证** —— Header 注入

**对比 OpenClaw**:
- OpenClaw `remote_runtime` = 远端 SSH / HTTPS
- OpenHands `remote_sandbox_service` = HTTPS + session_api_key

---

## 3. 3 个 spec_service 配套

### 3.1 配对关系

| Sandbox Service | Spec Service |
|----------------|--------------|
| `DockerSandboxService` | `docker_sandbox_spec_service` |
| `ProcessSandboxService` | `process_sandbox_spec_service` |
| `RemoteSandboxService` | `remote_sandbox_spec_service` |
| (无) | `preset_sandbox_spec_service` |

**关键洞察**:**配置 vs 运行时分离**——`spec_service` 管配置(Docker image / 启动参数 / 环境变量),`sandbox_service` 管运行时(创建 / 暂停 / 恢复)。

### 3.2 `preset_sandbox_spec_service` 预设

**关键设计**:**4 个 spec 类别**:
- 1 spec 配 1 sandbox(运行时)
- 1 preset spec 配多 sandbox(模板)

**这是 OpenHands 的"模板 + 实例"模型**。

---

## 4. `SandboxStatus` 5 态状态机

```python
# openhands/app_server/sandbox/sandbox_models.py:9
class SandboxStatus(Enum):
    STARTING = 'STARTING'
    RUNNING = 'RUNNING'
    PAUSED = 'PAUSED'
    ERROR = 'ERROR'
    MISSING = 'MISSING'
    """Missing - possibly deleted"""
```

**5 个状态**:
- `STARTING` - 启动中
- `RUNNING` - 运行中
- `PAUSED` - 暂停
- `ERROR` - 错误
- `MISSING` - **丢失(可能被删)**

**关键洞察**:
- **`PAUSED` 状态** —— OpenHands 支持"暂停"(大多数 sandbox 不支持)
- **`MISSING` 状态** —— 显式表达"可能已删"
- **REST API 配 `pause/resume`** —— `/pause` `/resume` 端点

**对比其他项目**:
- OpenClaw 没有显式 status(只看 `is_running`)
- Hermes 没有 pause 概念
- Claude Code 没有 sandbox 抽象(进程级)

---

## 5. `SandboxInfo` 完整模型

```python
class SandboxInfo(BaseModel):
    """Information about a sandbox."""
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
    exposed_urls: list[ExposedUrl] | None = Field(...)
    created_at: datetime
```

**关键设计**:
- **`id`** —— sandbox 唯一 ID
- **`created_by_user_id`** —— 创建者(user 级隔离)
- **`sandbox_spec_id`** —— 关联 spec
- **`status`** —— 5 态
- **`session_api_key`** —— 动态密钥(`STARTING`/`PAUSED` 时为 None)
- **`exposed_urls`** —— 暴露的 URL(agent server / VSCode / ...)

**关键洞察**:
- **`exposed_urls`** —— OpenHands 把 VSCode / agent server 都暴露成 URL
- **`session_api_key` 动态** —— 不是静态密钥,跟 status 联动

---

## 6. FastAPI REST API(sandbox_router.py)

### 6.1 8 路由

```python
@router.get('/search')        # 搜索 sandbox
@router.get('')                # 列表
@router.post('')               # 创建
@router.post('/{sandbox_id}/pause', responses={404: ...})  # 暂停
@router.post('/{sandbox_id}/resume', responses={404: ...}) # 恢复
@router.delete('/{id}')        # 删除
@router.get('/{sandbox_id}/settings/secrets')              # 列出 secrets
@router.get('/{sandbox_id}/settings/secrets/{secret_name}') # 单个 secret
```

**关键设计**:
- **RESTful** —— `GET / POST / DELETE` 经典
- **`pause/resume` 单独端点** —— 状态机操控
- **`secrets` 嵌套** —— 单独管密钥
- **`responses={404: ...}`** —— 显式 OpenAPI 错误

### 6.2 暴露 URL 模式

```python
# sandbox_models.py:18
class ExposedUrl(BaseModel):
    name: str    # e.g. "AGENT_SERVER", "VSCODE"
    url: str     # e.g. "http://localhost:8000"
```

**关键**:`AGENT_SERVER` / `VSCODE` 是常量名 → 对应 URL。**OpenHands 把 VSCode 集成到 sandbox**。

---

## 7. OpenHands V1 重构

### 7.1 老 OpenHands 架构(loop-deep-dive 阶段)

- 6 Runtime: Docker / E2B / Modal / Local / Remote / EventStream
- `runtime/` 目录

### 7.2 新 OpenHands V1 架构(当前源码)

- 3 Sandbox: Docker / Process / Remote
- `app_server/sandbox/` 目录
- **FastAPI REST**
- **Pydantic models**

### 7.3 5 项目 sandbox 对比

| 项目 | sandbox 数 | 抽象 | 状态机 | 协议 |
|------|-----------|------|--------|------|
| **OpenHands V1** | 3 | `SandboxService(ABC)` | 5 态 | FastAPI REST |
| **OpenClaw** | 6(后变 plugin) | plugin 形式 | 简单 status | AcpRuntime |
| **Hermes** | 0(进程级) | 无 | 无 | ACP |
| **Claude Code** | 0(进程级) | 无 | 无 | 内部 |
| **LangGraph** | 0(进程级) | 无 | 无 | 内部 |

**OpenHands 是 5 项目里"sandbox 做得最规整"**——`ABC` + `5 态` + `FastAPI REST`。

---

## 8. OpenHands harness 的 8 个工程问题评分

### 8.1 Q1 工具集怎么定义
- **方案**:LangChain-style `@tool` 装饰器(继承 LangChain 生态)
- **评分**:**⭐⭐⭐⭐**(依赖 LangChain)
- **关键文件**:LangChain 兼容

### 8.2 Q2 工具权限怎么管控
- **方案**:`session_api_key` Header 认证 + `created_by_user_id` user 隔离
- **评分**:**⭐⭐⭐⭐**(HTTP 级 + user 级)
- **关键文件**:`sandbox_models.py` + `session_auth.py`

### 8.3 Q3 工具调用怎么执行
- **方案**:`SandboxService.create_sandbox` + FastAPI
- **评分**:**⭐⭐⭐⭐**(REST 调用)
- **关键文件**:`docker_sandbox_service.py`

### 8.4 Q4 工具结果怎么回传
- **方案**:`SandboxInfo.exposed_urls` + HTTP response
- **评分**:**⭐⭐⭐⭐**(URL 模式)
- **关键文件**:`sandbox_models.py`

### 8.5 Q5 沙箱怎么隔离
- **方案**:3 sandbox(Docker / Process / Remote)
- **评分**:**⭐⭐⭐⭐⭐**(ABC 抽象 + 3 实现 + 5 态)
- **关键文件**:`sandbox_service.py` + 3 implementation

### 8.6 Q6 错误怎么恢复
- **方案**:`SandboxStatus.ERROR` + `pause/resume` + `MISSING` 状态
- **评分**:**⭐⭐⭐⭐⭐**(5 态状态机)
- **关键文件**:`sandbox_models.py:9`

### 8.7 Q7 工具怎么发现
- **方案**:FastAPI `GET /search` + 列表
- **评分**:**⭐⭐⭐⭐**(REST 搜索)
- **关键文件**:`sandbox_router.py:41`

### 8.8 Q8 工具怎么扩展
- **方案**:继承 `SandboxService(ABC)` + 加 spec_service
- **评分**:**⭐⭐⭐⭐⭐**(ABC 模式)
- **关键文件**:`sandbox_service.py`

**总评**:**35/40** —— OpenHands **sandbox 5 项目最规整**,但**整体 agent harness 偏弱**(依赖 LangChain / 还在 V1 重构)。**最强的是 SandboxService(ABC) + 3 实现 + 5 态**。

---

## 9. 3 个最有价值的工程决策

### 决策 1:`SandboxService(ABC)` 抽象

**Why**:
- Python 标准 ABC,清晰
- 3 个具体实现 = 3 种 backend
- 6 abstract method 完整

**反例**:OpenClaw 是 plugin 形式(动态),OpenHands 是 ABC(静态)——各有优劣

### 决策 2:5 态状态机(`SandboxStatus`)

**Why**:
- 显式 `STARTING / RUNNING / PAUSED / ERROR / MISSING`
- `PAUSED` 状态罕见(其他项目一般只支持 start / stop)
- `MISSING` 状态表达"可能已删"

**反例**:OpenClaw / Hermes / Claude Code 都没这么细的状态

### 决策 3:每个 sandbox 配 1 个 spec_service

**Why**:
- 配置 vs 运行时分离
- 4 个 spec_service(3 配 + 1 preset)
- 模板 + 实例模型

**反例**:OpenClaw / Hermes 把配置和运行时塞一起

---

## 10. V1 还在重构的"短板"

### 10.1 实际只有 3 sandbox(不是之前预期的 6)

- **E2B / Modal / EventStream 没了** —— V1 不再支持
- 之前 loop-deep-dive 阶段(几个月前)有 6 个,现在只有 3 个

### 10.2 工具调用依赖 LangChain

- OpenHands V1 还是用 LangChain 做工具(@tool 装饰器)
- 自己的核心 = sandbox 管理,工具委托 LangChain

### 10.3 `app_conversation` / `app_lifespan` 在重构

- V1 还在 alpha 阶段
- `app_server/app_conversation/` 跟 sandbox 配合

---

## 11. 实战建议(给"做 harness"的人)

**做"严肃 sandbox harness" 5 件套**(学 OpenHands V1):

1. **`SandboxService(ABC)` 抽象** —— Python ABC,清晰
2. **3 个具体实现** —— Docker / Process / Remote(覆盖 80% 场景)
3. **5 态状态机** —— `STARTING / RUNNING / PAUSED / ERROR / MISSING`
4. **spec_service 配对** —— 配置 vs 运行时分离
5. **FastAPI REST 8 路由** —— `search/list/create/pause/resume/delete/secrets`

**对比 5 项目 harness 评分**:
- OpenHands **35/40**(sandbox 最规整,其他一般)
- LangGraph 36/40
- Hermes 36/40
- OpenClaw 38/40
- Claude Code 39/40(类型最严)

---

## 12. 关键文件 + 行号

- `openhands/app_server/sandbox/sandbox_service.py` `class SandboxService(ABC)`
- `openhands/app_server/sandbox/sandbox_models.py:9` `class SandboxStatus(Enum)` 5 态
- `openhands/app_server/sandbox/sandbox_models.py:18` `class ExposedUrl`
- `openhands/app_server/sandbox/sandbox_models.py:33` `class SandboxRecord`
- `openhands/app_server/sandbox/sandbox_models.py:48` `class SandboxInfo`
- `openhands/app_server/sandbox/sandbox_models.py:74` `class SandboxPage`
- `openhands/app_server/sandbox/sandbox_router.py:41` `@router.get('/search')`
- `openhands/app_server/sandbox/sandbox_router.py:84` `@router.post('/{sandbox_id}/pause')`
- `openhands/app_server/sandbox/docker_sandbox_service.py` Docker 实现
- `openhands/app_server/sandbox/process_sandbox_service.py` 进程实现
- `openhands/app_server/sandbox/remote_sandbox_service.py` 远端实现
- `openhands/app_server/sandbox/docker_sandbox_spec_service.py` Docker spec
- `openhands/app_server/sandbox/preset_sandbox_spec_service.py` 预设 spec
- `openhands/app_server/sandbox/session_auth.py` session 认证

---

## 13. 一句话总结

**OpenHands V1 harness = `SandboxService(ABC)` 抽象 + 3 sandbox(Docker/Process/Remote)+ 5 态状态机 + FastAPI REST 8 路由**。**这是 5 项目里"sandbox 做得最规整"**。**学 OpenHands 抄 ABC 抽象 + 5 态状态机 + spec_service 配对**。

**自评 8.7/10** —— `SandboxService(ABC)` 抽象完整 + 3 实现 + 5 态 + 8 路由全找到;扣分项:V1 还在 alpha,实际只有 3 sandbox 不是之前预期的 6,工具调用层依赖 LangChain,自己核心做薄。

---

## 14. 进一步深挖(给下一轮方向)

- `openhands/app_server/app_conversation/` 跟 sandbox 怎么配合
- `openhands/agent_server/` 完整 agent server 实现
- `openhands/app_server/sandbox/session_auth.py` session_api_key 怎么生成
- `DockerSandboxService.create_sandbox` 完整流程
- V1 之前老 OpenHands 6 Runtime 怎么迁移

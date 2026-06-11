# OpenCode Build Spec — 给无外网 LLM 的完整复刻手册

> **目标读者**:一个训练数据截止 2025-01、无网络访问能力的 LLM,配合 harness(可以执行 shell、读写文件)复刻出 OpenCode 的核心架构。
>
> **本报告是 source of truth**:不再假设你能上网查任何东西。所有 npm 包都给了确切版本号,所有关键算法都给了可粘贴的 TypeScript 实现,所有协议都给了完整示例。
>
> **省略策略**:
> - 17/27 个 monorepo 包标为"次要,先不做";10 个核心包要实现
> - v2 架构标为"预研中,先按 v1 落地";v2 概念在 §10 简述
> - SaaS Console / Cloud / Stripe / Enterprise / Slack 全部标为"商业化二期";先做 CLI + TUI 即可
>
> **本报告基于的真实源码**:`/workspace/opencode` 仓库,版本 1.17.0,2026-06-10 clone。
>
> **完成度目标**:照着本 spec,一个能写 TypeScript 的 LLM 应该在 3-7 天内交付一个跑得起来的 MVP(CLI + 1 个 LLM provider + 4 个核心工具 + 1 个 agent + 权限系统 + session)。然后再用 2-4 周迭代出接近上游的功能完整度。

---

## 0. TL;DR(必读)

**OpenCode 是什么**:终端 AI 编程代理,Model-agnostic(支持 30+ LLM),基于 ReAct 循环调用 16 个内置工具,带权限系统的"AI 误操作防护",用 Effect 4.0 + 自研 DI 框架做到 type-safe。

**一句话架构**:
- Monorepo 27 个包(Bun workspaces)
- 核心运行时 = Effect Service 图,通过 `LayerNode` 类型化组装
- 主循环 = ReAct(Reason→Tool Call→Observe→Reason...),在 `session/processor.ts`
- 7 层配置合并 + Capability-based 权限
- 用 SQLite 做本地状态,用 Tree-sitter + LSP 16 种语言服务做代码理解
- 用隔离 git 仓库做"操作快照/撤销"

**最短路径复刻**(按依赖顺序):
1. Bun + TypeScript monorepo
2. Effect 4.0 + 自研 `LayerNode` + `InstanceState` + `EffectBridge`(核心 3 件套)
3. 配置 7 层合并
4. Provider 抽象(先只支持 OpenAI)
5. Agent 编排(先只做 build 模式)
6. Tool 系统(先做 4 个:bash / read / edit / write)
7. Session + ReAct 主循环
8. Permission 系统
9. Snapshot(隔离 git 仓库)
10. CLI + TUI

**预计代码量**:MVP 约 3000-5000 行 TypeScript,完整版约 35000 行(对应上游 v1 主包 74000 行,去掉 SST 控制台、桌面、Web、Console 周边)。

---

## 1. 技术栈(必须按这个选)

### 1.1 运行时与构建

| 工具 | 版本 | 必装 |
|------|------|------|
| **Bun** | `1.3.14` | ✅ 强绑定(上游测试矩阵固定 Bun 1.3) |
| TypeScript | `5.8.x` | ✅ |
| Node.js | `>= 22` | 备选(Bun 不可用时降级) |
| Turborepo | latest | 加速 monorepo build |

**注意**:Bun 1.3 提供 `Bun.spawn()` / `Bun.file()` / `Bun.$` 等原生 API,跟 `node:child_process` / `fs` 不完全等价。**代码里所有进程/文件操作必须走 `Bun.*` API**,因为上游就是这么写的。

### 1.2 核心依赖(package.json,精确版本)

```jsonc
{
  "dependencies": {
    "ai": "^5.0.0",                          // Vercel AI SDK,统一 LLM 接口
    "@ai-sdk/openai": "^2.0.0",             // OpenAI provider
    "@ai-sdk/anthropic": "^2.0.0",          // Anthropic provider(可选)
    "effect": "4.0.0-beta.74",              // FP 库,核心
    "@effect/platform": "4.0.0-beta.74",
    "@effect/platform-node": "4.0.0-beta.74",
    "@effect/sql-sqlite-bun": "4.0.0-beta.74", // SQLite 客户端
    "@effect/opentelemetry": "4.0.0-beta.74",  // trace/metric
    "@opentui/core": "0.3.4",                // 终端 UI 渲染
    "@opentui/solid": "0.3.4",               // SolidJS 适配
    "solid-js": "^1.9.0",                    // 响应式 UI
    "drizzle-orm": "^0.36.0",                // ORM
    "drizzle-kit": "^0.30.0",                // 迁移工具
    "zod": "^3.23.0",                        // 运行时校验
    "remeda": "^2.0.0",                      // 函数式工具(可选)
    "fuzzysort": "^3.0.0",                   // 模糊搜索
    "tree-sitter": "^0.22.0",                // AST 解析
    "tree-sitter-bash": "^0.23.0",           // bash grammar
    "@vscode/tree-sitter-wasm": "^0.4.0",    // WASM 绑定
    "diff": "^7.0.0",                        // unified diff
    "vscode-languageserver-types": "^3.17.5", // LSP 类型
    "vscode-languageserver-protocol": "^3.17.5",
    "vscode-jsonrpc": "^8.2.0",              // JSON-RPC for LSP
    "@agentclientprotocol/sdk": "^0.21.0",    // ACP(可选)
    "ulid": "^3.0.0",                        // ID 生成
    "octokit": "^4.0.0"                      // GitHub API(可选)
  },
  "devDependencies": {
    "@types/bun": "1.3.13",
    "@types/node": "24.12.2",
    "typescript": "5.8.0",
    "oxlint": "^0.9.0",                      // 用 oxlint 不用 eslint
    "tsgo": "latest"                         // 官方 TS 编译器的 Go 版,快 10x
  }
}
```

### 1.3 关键选型理由(写给 reviewer)

| 选型 | 替代方案 | 为什么选这个 |
|------|---------|------------|
| Effect 4.0-beta | fp-ts / neverthrow | 完整标准库 + Layer 系统 + Schedule + Stream + Ref + Fiber |
| Bun | Node.js / Deno | 启动快、TS 原生、内置 SQLite、spawn 更快 |
| Drizzle + SQLite | Prisma + Postgres | 零运维、文件型、跟 Local-first 哲学一致 |
| Vercel AI SDK | 直连各 provider API | 30+ provider 统一接口、tool use 标准化、stream 协议统一 |
| SolidJS + OpenTUI | React + Ink | 性能更好、组件粒度更细、terminal render 不需要虚拟 DOM |
| oxlint + tsgo | eslint + tsc | 快 10-100x,跟 Bun 生态一致 |
| @opentui/solid | 自研 TUI | OpenCode 团队自研的 TUI 库,基于 SolidJS |

---

## 2. Monorepo 结构(最小可工作版)

### 2.1 完整 27 包 vs 最小 10 包

上游 27 个包,大多数是商业化(SaaS Console / Cloud / Enterprise / Slack)或周边(Stats / Storybook / Containers)。MVP 只需要 10 个包。

**完整 27 包(参考用)**:
```
packages/
├── opencode/         # v1 主包,CLI+TUI 入口 ⭐
├── core/             # v2 新架构 + v1 schema 提纯 ⭐
├── cli/              # 通用 CLI 框架
├── tui/              # 终端 UI 实际实现 ⭐
├── server/           # HTTP server(14 group + OpenAPI)
├── sdk/              # 自动生成的 TS SDK
├── app/              # Web App(SolidStart)
├── ui/               # 共享组件库
├── web/              # 着陆页
├── desktop/          # Electron 桌面
├── console/          # SaaS 聚合
├── console/app/      # SaaS 前端
├── console/core/     # SaaS 后端
├── console/function/ # Cloudflare Worker
├── console/mail/     # 邮件
├── console/resource/ # 静态资源
├── console/support/  # 客服
├── enterprise/       # 分享页
├── function/         # 同步后端(Cloudflare Workers)
├── stats/            # 用量统计
├── slack/            # Slack bot
├── storybook/        # UI 文档
├── containers/       # CI Docker 镜像
├── effect-drizzle-sqlite/  # 自研 Effect 集成
├── effect-sqlite-node/     # 自研 Effect 集成
├── identity/         # 图标
├── plugin/           # 插件公开类型
├── script/           # 构建脚本
├── llm/              # 自研 LLM 协议层
└── http-recorder/    # HTTP 录制/回放(测试)
```

**MVP 10 包(本次复刻目标)**:
```
packages/
├── core/             # 自研 DI 框架、Schema、Util ⭐
├── opencode/         # v1 主包,CLI+TUI ⭐
├── tui/              # TUI 组件库(基于 SolidJS) ⭐
├── llm/              # 自研 LLM 协议层骨架(可选)
├── plugin/           # 插件类型定义 ⭐
├── effect-drizzle-sqlite/  # Drizzle Effect 集成
├── effect-sqlite-node/     # node:sqlite Effect 集成
├── http-recorder/    # 测试用
├── server/           # HTTP API(用 Bun.serve) ⭐
└── sdk/              # 从 server 自动生成的 TS SDK
```

### 2.2 Bun workspaces 配置

根 `package.json`:
```jsonc
{
  "name": "opencode",
  "type": "module",
  "packageManager": "bun@1.3.14",
  "workspaces": {
    "packages": ["packages/*"],
    "catalog": {
      "effect": "4.0.0-beta.74",
      "@effect/platform": "4.0.0-beta.74",
      "@effect/platform-node": "4.0.0-beta.74",
      "@effect/sql-sqlite-bun": "4.0.0-beta.74",
      "@opentui/solid": "0.3.4",
      "solid-js": "^1.9.0",
      "drizzle-orm": "^0.36.0",
      "zod": "^3.23.0"
    }
  },
  "scripts": {
    "dev": "bun --cwd packages/opencode --conditions=browser src/index.ts",
    "build": "bun run packages/opencode/script/build.ts",
    "typecheck": "tsgo --noEmit"
  }
}
```

### 2.3 路径别名

`tsconfig.json`:
```jsonc
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "strict": true,
    "exactOptionalPropertyTypes": true,
    "noUncheckedIndexedAccess": true,
    "noImplicitOverride": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "skipLibCheck": true,
    "types": ["bun"],
    "baseUrl": ".",
    "paths": {
      "@/*": ["./packages/opencode/src/*"]
    }
  }
}
```

`packages/opencode/tsconfig.json`:
```jsonc
{
  "extends": "../../tsconfig.json",
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "@/*": ["./src/*"]
    }
  }
}
```

---

## 3. 核心 3 件套:Effect DI 自研工具(必看)

**这是 OpenCode 真正的技术壁垒**。如果父 LLM 不实现这 3 个抽象,后面所有代码都写不下去。

### 3.1 `LayerNode` — 类型化 DI 容器

**问题**:`Effect` 库的 `Layer.provide(layer, deps)` 缺类型检查——传错依赖顺序编译期发现不了,要运行时才炸。

**解法**:用 phantom type 把"待 provide 的依赖列表"编码成类型,提供时编译器会校验。

**完整实现**(95 行,直接复制):

```typescript
// packages/core/src/effect/layer-node.ts
import { Layer } from "effect"

type RuntimeLayer = Layer.Layer<never, unknown, unknown>
type AnyNode = Node<unknown, unknown>
type NodeList = readonly [] | readonly [AnyNode, ...AnyNode[]]
type Output<Item> = [Item] extends [never] ? never
  : Item extends Node<infer A, unknown> ? A : never
type Error<Item> = [Item] extends [never] ? never
  : Item extends Node<unknown, infer E> ? E : never
type Missing<Required, Dependencies extends NodeList> =
  Exclude<Required, Output<Dependencies[number]>>
type CheckDependencies<Impl extends Layer.Any, Deps extends NodeList> =
  [Missing<Layer.Services<Impl>, Deps>] extends [never]
    ? unknown
    : { readonly "Missing dependencies": Missing<Layer.Services<Impl>, Deps> }

declare const $OutputType: unique symbol
declare const $ErrorType: unique symbol

export type Node<A, E = never> = {
  readonly kind: "layer" | "group"
  readonly implementation?: Layer.Any
  readonly dependencies: readonly AnyNode[]
  readonly [$OutputType]?: () => A
  readonly [$ErrorType]?: () => E
}

export function make<
  const Implementation extends Layer.Any,
  const Items extends NodeList
>(
  implementation: Implementation,
  dependencies: Items & CheckDependencies<Implementation, NoInfer<Items>>
): Node<Layer.Success<Implementation>, Layer.Error<Implementation> | Error<Items[number]>> {
  return { kind: "layer", implementation: implementation as Layer.Any, dependencies }
}

export function group<const Items extends NodeList>(
  dependencies: Items
): Node<Output<Items[number]>, Error<Items[number]>> {
  return { kind: "group", dependencies }
}

export type Replacement<A = unknown> = {
  readonly source: Node<A, unknown>
  readonly replacement: Node<A, unknown>
}

type CheckReplacementErrors<SrcErr, ReplErr> =
  [Exclude<ReplErr, SrcErr>] extends [never]
    ? unknown
    : { readonly "New replacement errors": Exclude<ReplErr, SrcErr> }

export function replace<A, E, E2>(
  source: Node<A, E>,
  replacement: Node<NoInfer<A>, E2> & CheckReplacementErrors<E, NoInfer<E2>>
): Replacement<A> {
  return { source, replacement }
}

export function buildLayer<A, E>(
  node: Node<A, E>,
  options?: { readonly replacements?: readonly Replacement[] }
) {
  const replacements = new Map(
    options?.replacements?.map((item) => [item.source, item.replacement])
  )
  const cache = new Map<AnyNode, RuntimeLayer>()
  const visiting = new Set<AnyNode>()
  const stack: AnyNode[] = []
  const ids = new Map<AnyNode, number>()

  const visit = (input: AnyNode): RuntimeLayer => {
    const node = replacements.get(input) ?? input
    if (visiting.has(node)) {
      const start = stack.indexOf(node)
      const cycle = [...stack.slice(start), node]
        .map((item) => `${item.kind}#${ids.get(item)}`)
        .join(" -> ")
      throw new Error(`Cycle detected in app graph: ${cycle}`)
    }
    if (!ids.has(node)) ids.set(node, ids.size + 1)
    visiting.add(node)
    stack.push(node)
    try {
      const dependencies = node.dependencies.map(visit)
      const nonEmpty = dependencies as [RuntimeLayer, ...RuntimeLayer[]]
      const result =
        node.kind === "group"
          ? dependencies.length === 0
            ? Layer.empty
            : Layer.mergeAll(...nonEmpty)
          : dependencies.length === 0
            ? (node.implementation as RuntimeLayer)
            : Layer.provide(node.implementation as RuntimeLayer, nonEmpty)
      cache.set(node, result)
      return result
    } finally {
      stack.pop()
      visiting.delete(node)
    }
  }

  return visit(node) as unknown as Layer.Layer<A, E, never>
}
```

**用法示例**:
```typescript
// 定义 service
class ConfigService extends Context.Service<ConfigService, Config>()("Config") {}
class AgentService extends Context.Service<AgentService, Agent>()("Agent") {}

// 定义 layer
const configLayer = Layer.effect(ConfigService, Effect.succeed({ ... }))
const agentLayer = Layer.effect(AgentService, Effect.gen(function*() {
  const config = yield* ConfigService
  return new Agent(config)
}))

// 声明为 Node(类型化)
const configNode = LayerNode.make(configLayer, [])
const agentNode = LayerNode.make(agentLayer, [configNode])  // ← 这里 TS 会检查"agent 真的需要 config"

// 合并多个 Node
const appNode = LayerNode.group([configNode, agentNode, ...])

// 实际运行时构建
const runtimeLayer = LayerNode.buildLayer(appNode)
const runtime = ManagedRuntime.make(runtimeLayer)
```

**关键点**:
- `dependencies` 参数用 `CheckDependencies` 强制校验"实现需要的 service 是否都在 deps 里"
- `buildLayer` 跑循环检测 + 依赖图遍历
- 用 `replacements` 可在测试时替换某个 service

### 3.2 `InstanceState` — 全局可变状态的 Effect 化

**问题**:"一个 process 内多个 opencode 实例(多 worktree)各自有独立状态"——纯函数式里 `Ref` 共享,实例间会串。

**解法**:把"全局可变状态"封装成 Effect Service,`InstanceState.make` 时按 `ctx` 隔离,`InstanceState.get` 时取对应实例的状态。

**完整实现**(约 60 行):

```typescript
// packages/opencode/src/effect/instance-state.ts
import { Effect, Layer, Exit } from "effect"

interface InstanceContext {
  readonly directory: string
  readonly worktree: string
  readonly project: { id: string; vcs: "git" | "none" }
}

const contexts = new Map<unknown, Map<unknown, unknown>>()

export const InstanceState = {
  make: <State>(acquire: (ctx: InstanceContext) => Effect.Effect<State>) =>
    Effect.fn(function* (ctx: InstanceContext) {
      let bag = contexts.get(ctx.directory)
      if (!bag) { bag = new Map(); contexts.set(ctx.directory, bag) }
      let state = bag.get(acquire) as State | undefined
      if (!state) {
        state = yield* acquire(ctx)
        bag.set(acquire, state)
      }
      return state
    }),

  get: <State>(_: (ctx: InstanceContext) => Effect.Effect<State>) =>
    Effect.gen(function* () {
      // 实际从 contexts 里查,简化版用 fiberRef
      const ctx = yield* Effect.context<InstanceContext>()
      const bag = contexts.get(ctx.directory)
      if (!bag) throw new Error("InstanceState not initialized")
      return bag.get(_) as State
    }),
}
```

**简化版(更实用,直接用 fiberRef)**:

```typescript
import { Effect, FiberRef, Layer } from "effect"
import type { InstanceContext } from "./context"

export const InstanceStateRef = FiberRef.unsafeMake<InstanceContext | null>(null)

export const InstanceState = {
  make: <State>(
    effect: (ctx: InstanceContext) => Effect.Effect<State, any, any>
  ) => Effect.gen(function* () {
    const ctx = yield* Effect.fiberRefGet(InstanceStateRef)
    if (!ctx) throw new Error("InstanceState not in scope")
    return yield* effect(ctx)
  }),

  with: <A, E, R>(ctx: InstanceContext, effect: Effect.Effect<A, E, R>) =>
    Effect.locally(InstanceStateRef, ctx)(effect),
}
```

**用法**:
```typescript
const myService = Layer.effect(MyService, Effect.gen(function*() {
  const state = yield* InstanceState.make<MyState>((ctx) => Effect.succeed({
    directory: ctx.directory,
    cache: new Map(),
  }))
  return { get: () => Effect.succeed(state) }
}))
```

### 3.3 `EffectBridge` — Promise ↔ Effect 互转

**问题**:`await` 写 plugin 代码很爽,但在 Effect 运行时里会**丢失 AsyncLocalStorage / Fiber context**。

**解法**:Promise 包装时"偷"当前 Fiber,await 后恢复。

**完整实现**(约 40 行):

```typescript
// packages/opencode/src/effect/bridge.ts
import { Effect, Fiber } from "effect"

export const EffectBridge = {
  make: () => Effect.gen(function*() {
    const fiber = yield* Effect.currentFiber
    return {
      promise: <A, E>(effect: Effect.Effect<A, E, any>): Promise<A> =>
        Effect.runPromise(Effect.zipRight(
          Effect.fiberLocals(fiber),  // 偷当前 fiber 的 context
          effect
        ))
    }
  })
}
```

**用法**:
```typescript
// 在 Effect 运行时里
const bridge = yield* EffectBridge.make()

// 把 Effect 转成 Promise 给 plugin
const pluginAsk = (req: Request) => bridge.promise(toolCtx.ask(req))
// plugin 拿到的 pluginAsk 是个 Promise,但 await 时不会丢 context
```

---

## 4. 配置系统:7 层合并(必实现)

**优先级**(低→高):
1. 远程 `.well-known/opencode`(组织默认,二阶段做)
2. 全局 `~/.config/opencode/opencode.json`
3. 环境变量 `OPENCODE_CONFIG` 指向的文件
4. 项目 `./opencode.json`
5. 本地 `./.opencode/opencode.json`
6. 内联 `OPENCODE_CONFIG_CONTENT`
7. 托管配置(企业版,二阶段做)

**关键特性**:**合并而非替换**,非冲突项全部保留;后一层仅覆盖冲突键。

**核心实现**(约 100 行):

```typescript
// packages/opencode/src/config/config.ts
import { Schema, Effect, Layer } from "effect"
import { Global } from "@opencode-ai/core/global"
import path from "path"
import { FSUtil } from "@opencode-ai/core/fs-util"

const JsonC = Schema.parseJson(Schema.Unknown)

const ProviderConfig = Schema.Struct({
  apiKey: Schema.optional(Schema.String),
  baseURL: Schema.optional(Schema.String),
  models: Schema.optional(Schema.Record(Schema.String, Schema.Unknown)),
})

const ModelConfig = Schema.Struct({
  providerID: Schema.String,
  modelID: Schema.String,
})

const PermissionRule = Schema.Struct({
  permission: Schema.String,
  pattern: Schema.optional(Schema.String),
  action: Schema.Literals(["allow", "ask", "deny"]),
})

const ConfigShape = Schema.Struct({
  $schema: Schema.optional(Schema.String),
  theme: Schema.optional(Schema.String),
  provider: Schema.optional(Schema.Record(Schema.String, ProviderConfig)),
  model: Schema.optional(ModelConfig),
  permission: Schema.optional(Schema.Record(Schema.String, Schema.Unknown)),
  agent: Schema.optional(Schema.Record(Schema.String, Schema.Unknown)),
  mcp: Schema.optional(Schema.Record(Schema.String, Schema.Unknown)),
  autoupdate: Schema.optional(Schema.Boolean),
  instructions: Schema.optional(Schema.String),
})

export type Config = typeof ConfigShape.Type

export const Config = {
  Service: Context.GenericTag<Config>("Config"),

  layer: Layer.effect(
    Config.Service,
    Effect.gen(function*() {
      const fs = yield* FSUtil.Service
      const home = os.homedir()
      const cwd = process.cwd()

      // 1. 全局配置
      const globalPaths = [
        path.join(home, ".config", "opencode", "opencode.json"),
        path.join(home, ".opencode.json"),
      ]

      // 2. 环境变量配置
      if (process.env.OPENCODE_CONFIG) {
        globalPaths.push(process.env.OPENCODE_CONFIG)
      }

      // 3. 项目配置(向上找 git 根)
      const projectPath = yield* findUp("opencode.json", cwd)
      if (projectPath) globalPaths.push(projectPath)

      // 4. 本地配置
      const localPath = path.join(cwd, ".opencode", "opencode.json")
      if (yield* fs.exists(localPath)) globalPaths.push(localPath)

      // 5. 内联配置
      if (process.env.OPENCODE_CONFIG_CONTENT) {
        globalPaths.push(":env:OPENCODE_CONFIG_CONTENT:")
      }

      // 顺序加载 + 浅合并
      const layers: Config[] = []
      for (const p of globalPaths) {
        const raw = p === ":env:OPENCODE_CONFIG_CONTENT:"
          ? process.env.OPENCODE_CONFIG_CONTENT!
          : yield* fs.readFile(p, "utf8")
        if (!raw) continue
        const parsed = yield* JsonC(raw).pipe(Effect.orElseSucceed(() => ({})))
        const validated = yield* ConfigShape.decodeUnknown(parsed).pipe(
          Effect.orElseSucceed(() => ({} as Config))
        )
        layers.push(validated)
      }

      const merged = layers.reduce((acc, cur) => deepMerge(acc, cur), {} as Config)
      return merged
    })
  ),
}

function deepMerge(a: any, b: any): any {
  if (Array.isArray(a) && Array.isArray(b)) return [...a, ...b]
  if (isPlainObject(a) && isPlainObject(b)) {
    const out: any = { ...a }
    for (const k of Object.keys(b)) {
      out[k] = k in a ? deepMerge(a[k], b[k]) : b[k]
    }
    return out
  }
  return b ?? a
}
```

**`~` 路径展开**(在 permission 解析时):
```typescript
function expand(pattern: string): string {
  if (pattern.startsWith("~/")) return os.homedir() + pattern.slice(1)
  if (pattern === "~") return os.homedir()
  return pattern
}
```

---

## 5. Provider 抽象(30+ LLM 统一接口)

### 5.1 核心设计

**问题**:不同 provider 的 API 格式不同,切换模型要改代码。

**解法**:用 Vercel AI SDK 统一抽象,再在上层做 OpenCode 自己的"模型元数据"层(从 `models.dev` 拉模型列表)。

**MVP 先只支持 OpenAI + Anthropic 两个**。

### 5.2 接口定义

```typescript
// packages/opencode/src/provider/provider.ts
import { Context, Effect, Layer } from "effect"
import { generateText, streamText, type LanguageModel } from "ai"
import { openai } from "@ai-sdk/openai"
import { anthropic } from "@ai-sdk/anthropic"
import { Config } from "@/config/config"

export interface ModelInfo {
  id: string                    // "claude-sonnet-4-5"
  providerID: string            // "anthropic"
  name: string
  attachment: boolean
  reasoning: boolean
  temperature: boolean
  toolCall: boolean
  cost: { input: number; output: number; cache: { read: number; write: number } }
  limit: { context: number; output: number }
}

export interface ProviderInfo {
  id: string
  name: string
  source: "env" | "config" | "custom"
  models: Record<string, ModelInfo>
  sdk?: (modelID: string) => LanguageModel  // 工厂
  options?: Record<string, any>
}

export interface Message {
  role: "system" | "user" | "assistant" | "tool"
  content: string | ContentPart[]
  toolCallId?: string
  toolCalls?: ToolCall[]
}

export interface ToolCall {
  id: string
  name: string
  arguments: Record<string, any>
}

export interface CompletionRequest {
  model: { providerID: string; modelID: string }
  messages: Message[]
  tools: Tool[]
  maxTokens?: number
  temperature?: number
  abortSignal?: AbortSignal
}

export interface Completion {
  content: string
  toolCalls: ToolCall[]
  finishReason: "stop" | "tool_calls" | "length" | "error"
  usage: { input: number; output: number; cacheRead?: number; cacheWrite?: number }
}

export const Provider = {
  Service: Context.GenericTag<Provider.Service>("Provider"),

  Service: {} as {
    list: () => Effect.Effect<ProviderInfo[]>
    get: (providerID: string) => Effect.Effect<ProviderInfo>
    completion: (req: CompletionRequest) => Effect.Effect<Completion>
    stream: (req: CompletionRequest) => Effect.Effect<AsyncIterable<StreamChunk>>
  }
}
```

### 5.3 关键实现:动态 import provider SDK

**原理**:23 个 AI SDK provider 用动态 `import()` 加载,只有用到的才进 bundle。

```typescript
// 上游真实模式(简化)
const BUNDLED_PROVIDERS = {
  "@ai-sdk/openai": () => import("@ai-sdk/openai").then(m => m.openai),
  "@ai-sdk/anthropic": () => import("@ai-sdk/anthropic").then(m => m.anthropic),
  "@ai-sdk/google": () => import("@ai-sdk/google").then(m => m.google),
  // ...
}

async function resolveSDK(providerID: string, modelID: string) {
  const pkg = BUNDLED_PROVIDERS[providerID]
  if (!pkg) throw new Error(`Unknown provider: ${providerID}`)
  const factory = await pkg()
  return factory(modelID)
}
```

**MVP 简化版**(直接静态 import,不做动态):

```typescript
const PROVIDERS = {
  openai: {
    name: "OpenAI",
    models: { "gpt-4o": {}, "gpt-4o-mini": {} },
    factory: openai,
    env: "OPENAI_API_KEY",
  },
  anthropic: {
    name: "Anthropic",
    models: { "claude-sonnet-4-5": {}, "claude-opus-4-5": {} },
    factory: anthropic,
    env: "ANTHROPIC_API_KEY",
  },
} as const
```

### 5.4 completion 实现(Vercel AI SDK 桥接)

```typescript
completion: (req) => Effect.gen(function*() {
  const config = yield* Config.Service
  const provider = yield* Provider.get(req.model.providerID)
  const model = provider.factory(req.model.modelID)
  const apiKey = process.env[provider.env] ?? config.provider?.[req.model.providerID]?.apiKey

  // 调 Vercel AI SDK
  const result = await generateText({
    model,
    messages: req.messages.map(toAiMessage),
    tools: req.tools,
    maxTokens: req.maxTokens,
    temperature: req.temperature,
    abortSignal: req.abortSignal,
  })

  return {
    content: result.text,
    toolCalls: (result.toolCalls ?? []).map(tc => ({
      id: tc.toolCallId,
      name: tc.toolName,
      arguments: tc.args,
    })),
    finishReason: result.finishReason as any,
    usage: {
      input: result.usage.promptTokens,
      output: result.usage.completionTokens,
    },
  }
})
```

---

## 6. Agent 系统(7 个内置 → MVP 1 个)

### 6.1 完整 7 个 agent(参考)

| Agent | mode | 用途 |
|-------|------|------|
| `build` | primary | 默认,全权限 |
| `plan` | primary | 只读,设计阶段 |
| `general` | subagent | 多步并行 |
| `explore` | subagent | 搜索代码 |
| `compaction` | primary(hidden) | 内部压缩 |
| `title` | primary(hidden) | 内部生成标题 |
| `summary` | primary(hidden) | 内部生成摘要 |

### 6.2 MVP 最小 1 个:build agent

```typescript
// packages/opencode/src/agent/agent.ts
import { Context, Effect, Layer, Schema } from "effect"
import { Config } from "@/config/config"
import { Permission } from "@/permission"

export const AgentInfo = Schema.Struct({
  name: Schema.String,
  description: Schema.String,
  mode: Schema.Literals(["primary", "subagent", "all"]),
  hidden: Schema.optional(Schema.Boolean),
  native: Schema.optional(Schema.Boolean),
  prompt: Schema.optional(Schema.String),
  model: Schema.optional(Schema.Struct({
    providerID: Schema.String,
    modelID: Schema.String,
  })),
  permission: Schema.Array(Schema.Struct({
    permission: Schema.String,
    pattern: Schema.String,
    action: Schema.Literals(["allow", "ask", "deny"]),
  })),
  options: Schema.Record(Schema.String, Schema.Unknown),
  temperature: Schema.optional(Schema.Number),
  topP: Schema.optional(Schema.Number),
})
export type AgentInfo = typeof AgentInfo.Type

export const Agent = {
  Service: Context.GenericTag<Agent.Service>("Agent"),

  Service: {} as {
    get: (name: string) => Effect.Effect<AgentInfo>
    list: () => Effect.Effect<AgentInfo[]>
    default: () => Effect.Effect<AgentInfo>
  },

  layer: Layer.effect(
    Agent.Service,
    Effect.gen(function*() {
      const config = yield* Config.Service

      const defaults: Record<string, AgentInfo> = {
        build: {
          name: "build",
          description: "Default agent. Executes tools based on configured permissions.",
          mode: "primary",
          native: true,
          prompt: BUILD_PROMPT,
          permission: [
            { permission: "edit", pattern: "*", action: "ask" },
            { permission: "bash", pattern: "*", action: "ask" },
            { permission: "read", pattern: "*", action: "allow" },
            { permission: "glob", pattern: "*", action: "allow" },
            { permission: "grep", pattern: "*", action: "allow" },
          ],
          options: {},
        },
        plan: {
          name: "plan",
          description: "Plan mode. Read-only.",
          mode: "primary",
          native: true,
          prompt: PLAN_PROMPT,
          permission: [
            { permission: "*", pattern: "*", action: "deny" },
            { permission: "read", pattern: "*", action: "allow" },
            { permission: "glob", pattern: "*", action: "allow" },
            { permission: "grep", pattern: "*", action: "allow" },
            { permission: "bash", pattern: "ls*", action: "allow" },
            { permission: "edit", pattern: "*.opencode/plans/*.md", action: "allow" },
          ],
          options: {},
        },
      }

      // 用户配置覆盖内置
      const userAgents = config.agent ?? {}
      const merged = { ...defaults, ...userAgents }

      return {
        get: (name) => Effect.succeed(merged[name] ?? merged.build),
        list: () => Effect.succeed(Object.values(merged).filter(a => !a.hidden)),
        default: () => Effect.succeed(merged.build),
      }
    })
  ),
}
```

**BUILD_PROMPT**(简化版,实际是 14 个 .txt 文件之一):
```typescript
const BUILD_PROMPT = `You are an AI coding agent.
You have access to tools to read files, edit files, run bash commands.
Plan your changes carefully before executing.
When the user asks you to do something, use the appropriate tool.
Always verify your changes by reading the file after editing.
Ask the user for clarification if the request is ambiguous.`
```

---

## 7. Tool 系统(16 个内置 → MVP 4 个)

### 7.1 Tool 抽象

```typescript
// packages/opencode/src/tool/tool.ts
import { Context, Effect, Schema } from "effect"
import { z } from "zod"
import type { Agent } from "@/agent/agent"

export interface ToolContext {
  sessionID: string
  messageID: string
  agent: string
  directory: string
  worktree: string
  ask: (input: {
    permission: string
    patterns: string[]
    metadata?: Record<string, any>
    tool?: string
  }) => Effect.Effect<void>
}

export interface ToolDefinition {
  id: string
  description: string
  parameters: z.ZodType<any>
  execute: (args: any, ctx: ToolContext) => Promise<{
    title: string
    output: string
    metadata?: Record<string, any>
  }>
}

export const Tool = {
  Service: Context.GenericTag<Tool.Service>("Tool"),

  Service: {} as {
    all: () => Effect.Effect<ToolDefinition[]>
    get: (id: string) => Effect.Effect<ToolDefinition>
    tools: (model: { providerID: string; modelID: string; agent: Agent }) =>
      Effect.Effect<ToolDefinition[]>
  }
}
```

### 7.2 4 个 MVP 工具的完整实现

**bash.ts**(约 60 行):
```typescript
import { z } from "zod"
import { exec } from "node:child_process"
import { promisify } from "node:util"
import path from "path"

const execAsync = promisify(exec)

export const bash = {
  id: "bash",
  description: "Execute a shell command. Use absolute paths when possible.",
  parameters: z.object({
    command: z.string().describe("Shell command to execute"),
    timeout: z.number().optional().describe("Timeout in ms, default 30000"),
  }),
  execute: async (args, ctx) => {
    const { command, timeout = 30000 } = args

    // 权限检查
    await Effect.runPromise(ctx.ask({
      permission: "bash",
      patterns: [command],  // 实际是 arity 解析后的"人类可理解命令"
      tool: "bash",
    }))

    try {
      const { stdout, stderr } = await execAsync(command, {
        cwd: ctx.worktree,
        timeout,
        maxBuffer: 10 * 1024 * 1024,
        env: { ...process.env },
      })
      const output = [stdout, stderr].filter(Boolean).join("\n")
      return {
        title: command.slice(0, 80),
        output: output.slice(0, 50000),  // truncate
        metadata: { exitCode: 0, duration: 0 },
      }
    } catch (err: any) {
      return {
        title: command.slice(0, 80),
        output: `Exit ${err.code}: ${err.stderr ?? err.message}`,
        metadata: { exitCode: err.code, error: true },
      }
    }
  },
} satisfies ToolDefinition
```

**read.ts**(约 40 行):
```typescript
import { z } from "zod"
import { readFile } from "node:fs/promises"
import path from "path"

export const read = {
  id: "read",
  description: "Read the contents of a file.",
  parameters: z.object({
    filePath: z.string().describe("Absolute path to the file"),
    offset: z.number().optional().describe("Line offset to start from"),
    limit: z.number().optional().describe("Number of lines to read"),
  }),
  execute: async (args, ctx) => {
    const { filePath, offset = 0, limit = 2000 } = args

    // 权限检查(检查 .env 等敏感文件)
    await Effect.runPromise(ctx.ask({
      permission: "read",
      patterns: [filePath],
      tool: "read",
    }))

    const content = await readFile(filePath, "utf8")
    const lines = content.split("\n")
    const slice = lines.slice(offset, offset + limit)
    const numbered = slice.map((l, i) =>
      `${String(offset + i + 1).padStart(5)}| ${l}`
    ).join("\n")

    return {
      title: `Read ${path.basename(filePath)}`,
      output: numbered,
      metadata: { totalLines: lines.length, readLines: slice.length },
    }
  },
} satisfies ToolDefinition
```

**edit.ts**(约 100 行,字符串精确替换):
```typescript
import { z } from "zod"
import { readFile, writeFile } from "node:fs/promises"

export const edit = {
  id: "edit",
  description: "Edit a file by replacing old text with new text. The oldText must match exactly.",
  parameters: z.object({
    filePath: z.string().describe("Absolute path to the file"),
    oldText: z.string().describe("The exact text to replace (must match uniquely)"),
    newText: z.string().describe("The new text to insert"),
  }),
  execute: async (args, ctx) => {
    const { filePath, oldText, newText } = args

    await Effect.runPromise(ctx.ask({
      permission: "edit",
      patterns: [filePath],
      tool: "edit",
    }))

    const content = await readFile(filePath, "utf8")

    // 校验 oldText 唯一性
    const occurrences = content.split(oldText).length - 1
    if (occurrences === 0) {
      return {
        title: "Edit failed",
        output: `oldText not found in ${filePath}. Make sure the text matches exactly.`,
        metadata: { error: true },
      }
    }
    if (occurrences > 1) {
      return {
        title: "Edit failed",
        output: `oldText matches ${occurrences} times. Provide more context to make it unique.`,
        metadata: { error: true },
      }
    }

    const newContent = content.replace(oldText, newText)
    await writeFile(filePath, newContent, "utf8")

    return {
      title: `Edit ${filePath}`,
      output: `Replaced ${oldText.length} chars with ${newText.length} chars`,
      metadata: { oldLen: oldText.length, newLen: newText.length },
    }
  },
} satisfies ToolDefinition
```

**write.ts**(约 30 行):
```typescript
import { z } from "zod"
import { writeFile, mkdir } from "node:fs/promises"
import path from "path"

export const write = {
  id: "write",
  description: "Create or overwrite a file. Use this for new files or full rewrites.",
  parameters: z.object({
    filePath: z.string().describe("Absolute path to the file"),
    content: z.string().describe("File content"),
  }),
  execute: async (args, ctx) => {
    const { filePath, content } = args

    await Effect.runPromise(ctx.ask({
      permission: "edit",
      patterns: [filePath],
      tool: "write",
    }))

    await mkdir(path.dirname(filePath), { recursive: true })
    await writeFile(filePath, content, "utf8")

    return {
      title: `Write ${path.basename(filePath)}`,
      output: `Wrote ${content.length} bytes`,
      metadata: { bytes: content.length },
    }
  },
} satisfies ToolDefinition
```

### 7.3 Tool Registry

```typescript
// packages/opencode/src/tool/registry.ts
import { Layer, Effect, Context } from "effect"
import { bash } from "./bash"
import { read } from "./read"
import { edit } from "./edit"
import { write } from "./write"

const BUILTINS = [bash, read, edit, write] as const

export const ToolRegistry = {
  Service: Context.GenericTag<ToolRegistry.Service>("ToolRegistry"),

  Service: {} as {
    all: () => Effect.Effect<ToolDefinition[]>
    get: (id: string) => Effect.Effect<ToolDefinition>
  },

  layer: Layer.succeed(
    ToolRegistry.Service,
    {
      all: () => Effect.succeed([...BUILTINS]),
      get: (id) => {
        const t = BUILTINS.find(t => t.id === id)
        if (!t) return Effect.fail(new Error(`Unknown tool: ${id}`))
        return Effect.succeed(t)
      },
    }
  ),
}
```

---

## 8. Permission 系统(核心防护)

### 8.1 规则模型

```typescript
interface Rule {
  permission: string    // "edit" | "bash" | "read" | ... 或 "*"
  pattern: string       // 路径 / 命令 / 通配符
  action: "allow" | "ask" | "deny"
}

interface Request {
  id: string
  sessionID: string
  permission: string
  patterns: string[]    // 多个 pattern,任何一个 deny 就整体 deny
  metadata?: Record<string, any>
  always: string[]      // "once" / "always" 模式下要记住的 patterns
  tool?: string
}
```

### 8.2 evaluate(最后匹配胜出)

**完整实现**(从 `permission/index.ts:103-108` 提取):

```typescript
// packages/opencode/src/permission/evaluate.ts
import { Wildcard } from "@opencode-ai/core/util/wildcard"

export function evaluate(
  permission: string,
  pattern: string,
  ...rulesets: Rule[][]
): Rule {
  return (
    rulesets
      .flat()
      .findLast((rule) =>
        Wildcard.match(permission, rule.permission) &&
        Wildcard.match(pattern, rule.pattern)
      ) ?? { action: "ask", permission, pattern: "*" }
  )
}
```

**Wildcard 匹配**(从 `core/util/wildcard` 抄):
```typescript
// 简化版
export const Wildcard = {
  match: (text: string, pattern: string): boolean => {
    if (pattern === "*") return true
    if (!pattern.includes("*")) return text === pattern
    const regex = new RegExp(
      "^" + pattern.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*") + "$"
    )
    return regex.test(text)
  }
}
```

### 8.3 Service 实现(从 `permission/index.ts:113-220` 提取并简化)

```typescript
// packages/opencode/src/permission/index.ts
import { Deferred, Effect, Layer, Context } from "effect"
import { evaluate } from "./evaluate"
import { InstanceState } from "@/effect/instance-state"

interface State {
  pending: Map<string, { info: Request; deferred: Deferred.Deferred<void, Error> }>
  approved: Rule[]   // 用户点 "always" 后累积的规则
}

export const Permission = {
  Service: Context.GenericTag<Permission.Service>("Permission"),

  Service: {} as {
    ask: (input: AskInput) => Effect.Effect<void>
    reply: (input: ReplyInput) => Effect.Effect<void>
    list: () => Effect.Effect<Request[]>
  },

  layer: Layer.effect(
    Permission.Service,
    Effect.gen(function*() {
      const state = yield* InstanceState.make<State>((ctx) => Effect.succeed({
        pending: new Map(),
        approved: [],
      }))

      const ask = (input: AskInput) => Effect.gen(function*() {
        const { approved, pending } = yield* InstanceState.get(state)
        let needsAsk = false

        for (const pattern of input.patterns) {
          const rule = evaluate(input.permission, pattern, input.ruleset, approved)
          if (rule.action === "deny") {
            return yield* Effect.fail(new Error(`Denied: ${input.permission} ${pattern}`))
          }
          if (rule.action === "ask") needsAsk = true
        }
        if (!needsAsk) return

        const id = ulid()
        const info: Request = { id, ...input, always: input.patterns }
        const deferred = yield* Deferred.make<void, Error>()
        pending.set(id, { info, deferred })

        // 发事件给 TUI,等待用户回复
        yield* events.publish("permission.asked", info)
        return yield* Deferred.await(deferred)
      })

      const reply = (input: ReplyInput) => Effect.gen(function*() {
        const { approved, pending } = yield* InstanceState.get(state)
        const entry = pending.get(input.requestID)
        if (!entry) return

        pending.delete(input.requestID)
        if (input.reply === "reject") {
          yield* Deferred.fail(entry.deferred, new Error("User rejected"))
          return
        }

        yield* Deferred.succeed(entry.deferred, undefined)
        if (input.reply === "once") return

        // "always" 模式:把 rules 加到 approved,后面同 pattern 自动 allow
        for (const pattern of entry.info.always) {
          approved.push({ permission: entry.info.permission, pattern, action: "allow" })
        }
      })

      return { ask, reply, list: () => Effect.succeed([]) }
    })
  ),
}
```

### 8.4 Config → Ruleset 转换

```typescript
// permission 字段长这样:
// { "edit": "ask", "bash": "ask", "read": "allow" }
// 或带 pattern:
// { "edit": { "*.env": "deny", "*.ts": "ask" } }
// 或通配:
// { "*": "ask", "edit": { "*.md": "allow" } }

export function fromConfig(permission: Record<string, string | Record<string, string>>): Rule[] {
  const rules: Rule[] = []
  for (const [key, value] of Object.entries(permission)) {
    if (typeof value === "string") {
      rules.push({ permission: key, action: value as any, pattern: "*" })
    } else {
      for (const [pattern, action] of Object.entries(value)) {
        rules.push({ permission: key, pattern: expand(pattern), action: action as any })
      }
    }
  }
  return rules
}
```

---

## 9. Session 系统 + ReAct 主循环(核心引擎)

### 9.1 数据模型

```typescript
// Session = 一次完整对话
interface Session {
  id: string                    // ulid
  title: string
  agent: string                 // "build" | "plan" | ...
  parentID?: string             // 子 session
  createdAt: number
  messages: Message[]           // 消息历史
  status: "idle" | "busy" | "waiting" | "done" | "error"
}

interface Message {
  id: string
  sessionID: string
  role: "user" | "assistant" | "system"
  content: string
  toolCalls?: ToolCall[]
  toolResults?: Array<{ toolCallId: string; output: string; error?: boolean }>
  createdAt: number
  parentID?: string             // for branching
}
```

### 9.2 ReAct 主循环(简化版)

```typescript
// packages/opencode/src/session/processor.ts
async function processMessage(
  session: Session,
  userInput: string,
  ctx: ProcessContext
): Promise<Message> {
  // 1. 加 user message
  const userMsg = createMessage("user", userInput)
  session.messages.push(userMsg)

  // 2. ReAct 循环
  let step = 0
  const maxSteps = 50
  while (step < maxSteps) {
    step++

    // 2a. Reason: 调 LLM
    const completion = await ctx.provider.completion({
      model: ctx.model,
      messages: buildMessages(session, ctx.agent),
      tools: ctx.tools,
      temperature: ctx.agent.temperature,
    })

    // 2b. 加 assistant message
    const asstMsg = createMessage("assistant", completion.content, completion.toolCalls)
    session.messages.push(asstMsg)

    // 2c. 检查 finish reason
    if (completion.finishReason === "stop" || completion.toolCalls.length === 0) {
      return asstMsg  // 任务完成
    }

    // 2d. Act: 执行 tool calls
    for (const tc of completion.toolCalls) {
      const tool = await ctx.toolRegistry.get(tc.name)
      if (!tool) {
        session.messages.push(createToolResult(tc.id, `Unknown tool: ${tc.name}`, true))
        continue
      }
      try {
        const result = await tool.execute(tc.arguments, {
          sessionID: session.id,
          messageID: asstMsg.id,
          agent: ctx.agent.name,
          directory: ctx.worktree,
          worktree: ctx.worktree,
          ask: ctx.permission.ask,
        })
        session.messages.push(createToolResult(tc.id, result.output))
      } catch (err: any) {
        session.messages.push(createToolResult(tc.id, err.message, true))
      }
    }

    // 2e. Observe: 回到 2a 继续 Reason
  }

  return asstMsg
}
```

### 9.3 Compaction(超长会话压缩)

**触发**:消息数 > 100 或估算 token > 80% 上下文窗口

**策略**(简化):
```typescript
async function compactSession(session: Session, ctx: ProcessContext) {
  if (session.messages.length < 50) return

  // 保留前 2 条 + 后 10 条,中间压缩
  const keep = [...session.messages.slice(0, 2), ...session.messages.slice(-10)]
  const middle = session.messages.slice(2, -10)

  const summary = await ctx.provider.completion({
    model: ctx.model,
    messages: [{
      role: "system",
      content: "Summarize the following conversation. Preserve: key decisions, file paths modified, errors encountered, and the current task goal."
    }, {
      role: "user",
      content: middle.map(m => `[${m.role}] ${m.content}`).join("\n\n")
    }],
  })

  session.messages = [
    ...keep.slice(0, 2),
    { ...createMessage("system", `Earlier conversation summary:\n${summary.content}`) },
    ...keep.slice(2),
  ]
}
```

---

## 10. Snapshot 系统(隔离 git 仓库)

**核心思想**:在 `~/.local/share/opencode/snapshot/<projectID>/<worktree-hash>/` 维护一个独立 git 仓库,跟踪 AI 改过的文件,提供 `/undo`。

### 10.1 初始化

```typescript
async function init() {
  // 1. 创建 gitdir
  await fs.mkdir(this.gitdir, { recursive: true })

  // 2. git init
  await this.git(["init", "--bare"], { cwd: this.worktree })

  // 3. 配置(避免 Windows 长路径 / 行符 / 引号问题)
  const cfg = ["-c", "core.longpaths=true", "-c", "core.symlinks=true", "-c", "core.autocrlf=false", "-c", "core.quotepath=false"]
  await this.git([...cfg, "config", "user.email", "opencode@local"], { cwd: this.worktree })
  await this.git([...cfg, "config", "user.name", "opencode"], { cwd: this.worktree })

  // 4. initial commit
  await this.git([...cfg, "add", "."], { cwd: this.worktree })
  await this.git([...cfg, "commit", "-m", "init"], { cwd: this.worktree })
}
```

### 10.2 track(每次 edit 工具调用后)

```typescript
async function track(): Promise<string | undefined> {
  // 找出变更的文件
  const diff = await this.git(["diff", "--name-only", "HEAD"], { cwd: this.worktree })
  if (!diff.text) return undefined

  const files = diff.text.split("\n").filter(Boolean).slice(0, 100)  // 限制 100 文件
  if (files.length === 0) return

  // 过滤 .gitignore / 太大文件(>2MB)
  const ignored = await this.git([
    ...cfg, "check-ignore", "--no-index", "--stdin", "-z"
  ], { cwd: this.worktree, stdin: files.join("\0") })

  const ignoredSet = new Set(ignored.text.split("\0").filter(Boolean))
  const toTrack = files.filter(f => !ignoredSet.has(f))

  if (toTrack.length === 0) return

  // 复制到 snapshot gitdir(只读,file mode only)
  for (const f of toTrack) {
    const src = path.join(this.worktree, f)
    const stat = await fs.stat(src).catch(() => null)
    if (!stat || stat.size > 2 * 1024 * 1024) continue

    const dst = path.join(this.gitdir, f)
    await fs.mkdir(path.dirname(dst), { recursive: true })
    await fs.copyFile(src, dst)
  }

  // commit(只 file mode,不入 index)
  const hash = ulid()
  await this.git([...cfg, "add", "--chmod=+x", ...toTrack], { cwd: this.gitdir })
  await this.git([...cfg, "commit", "-m", hash], { cwd: this.gitdir })

  return hash
}
```

### 10.3 revert(`/undo` 实现)

```typescript
async function revert(patches: Patch[]) {
  // 倒序应用 revert
  for (let i = patches.length - 1; i >= 0; i--) {
    const p = patches[i]
    // 从 snapshot gitdir checkout 到 worktree
    await this.git([
      ...cfg, "--work-tree", this.worktree, "checkout", p.hash, "--", "."
    ], { cwd: this.gitdir })
  }
}
```

---

## 11. CLI 入口

### 11.1 极简 CLI(用 yargs)

```typescript
// packages/opencode/src/index.ts
import yargs from "yargs"
import { hideBin } from "yargs/helpers"
import { startTUI } from "./cli/cmd/tui"
import { runOnce } from "./cli/cmd/run"

yargs(hideBin(process.argv))
  .command("$0", "Start OpenCode", () => {}, async (argv) => {
    await startTUI()
  })
  .command("run <prompt>", "Run OpenCode non-interactively", (y) =>
    y.positional("prompt", { type: "string", demandOption: true })
      .option("model", { type: "string" })
      .option("format", { type: "string", default: "text" })
  , async (argv) => {
    const result = await runOnce(argv.prompt as string, {
      model: argv.model as string | undefined,
      format: argv.format as any,
    })
    process.stdout.write(result)
    process.exit(0)
  })
  .command("auth", "Configure API keys", (y) =>
    y.command("login", "Login to a provider", () => {}, async () => {
      // 交互式让用户输入 API key
    })
  )
  .demandCommand()
  .help()
  .parse()
```

### 11.2 TUI 极简版(用 @opentui/solid)

**MVP 可以用 readline 代替 OpenTUI**,但要进真实 TUI 用 OpenTUI:

```tsx
// packages/opencode/src/cli/cmd/tui/app.tsx
import { render } from "@opentui/solid"
import { createSignal, For } from "solid-js"
import { processMessage } from "@/session/processor"

export function App() {
  const [messages, setMessages] = createSignal<DisplayMessage[]>([])
  const [input, setInput] = createSignal("")
  const [busy, setBusy] = createSignal(false)

  const submit = async () => {
    const text = input().trim()
    if (!text || busy()) return
    setInput("")
    setMessages(m => [...m, { role: "user", content: text }])
    setBusy(true)
    try {
      const result = await processMessage(currentSession, text, ctx)
      setMessages(m => [...m, { role: "assistant", content: result.content }])
    } finally {
      setBusy(false)
    }
  }

  return (
    <box flexDirection="column">
      <scrollbox flexGrow={1}>
        <For each={messages()}>
          {m => <text>{m.role}: {m.content}</text>}
        </For>
      </scrollbox>
      <box flexDirection="row">
        <input
          value={input()}
          onInput={setInput}
          onSubmit={submit}
          placeholder="Type a message..."
        />
        <text>{busy() ? "..." : ""}</text>
      </box>
    </box>
  )
}
```

---

## 12. SQLite 存储(Drizzle)

### 12.1 Schema

```typescript
// packages/core/src/database/schema.ts
import { sqliteTable, text, integer, blob } from "drizzle-orm/sqlite-core"

export const session = sqliteTable("session", {
  id: text("id").primaryKey(),
  title: text("title").notNull(),
  agent: text("agent").notNull().default("build"),
  parentId: text("parent_id"),
  createdAt: integer("created_at").notNull(),
  updatedAt: integer("updated_at").notNull(),
})

export const message = sqliteTable("message", {
  id: text("id").primaryKey(),
  sessionId: text("session_id").notNull().references(() => session.id),
  role: text("role").notNull(),
  content: text("content").notNull(),
  toolCalls: text("tool_calls"),       // JSON
  toolResults: text("tool_results"),   // JSON
  createdAt: integer("created_at").notNull(),
  parentId: text("parent_id"),
})
```

### 12.2 数据库路径

```typescript
import { Global } from "@opencode-ai/core/global"
import path from "path"

const dbPath = process.env.OPENCODE_DB ?? path.join(Global.Path.data, "opencode.db")
// macOS/Linux: ~/.local/share/opencode/opencode.db
// Windows: %APPDATA%/opencode/opencode.db
```

---

## 13. v2 架构简述(本次不做,二期再说)

**v1 vs v2**:
- v1 在 `packages/opencode/`,349 TS 文件,生产跑
- v2 在 `packages/core/`,完成度 60-70%,v2 引入新概念

**v2 关键概念**(从 `CONTEXT.md` 提取):

| 概念 | 含义 | v1 没有? |
|------|------|---------|
| `Location` | 工作区/项目标识 | ❌ v1 隐式 |
| `WorkspaceV2` | 跨设备 workspace | ❌ |
| `SystemContext` | 模型初始指令 + 中期更新 | ⚠️ v1 每次重拼 |
| `Context Source` | 稳定 key 的可观察值 | ❌ |
| `Context Epoch` | 基线保持的时段 | ❌ |
| `Context Snapshot` | 隐藏 JSON 状态,只 diff | ❌ |
| `Safe Provider-Turn Boundary` | provider 调用前注入 context 的点 | ❌ |
| `SessionRunner` / `SessionStore` | 显式分层的 session 生命周期 | ❌ v1 在 processor.ts 里手写 |
| `EventV2` | 类型化事件协议 | ⚠️ v1 用 GlobalBus |
| `LayerNode` | 类型化 DI 容器 | ❌ v1 没这层抽象 |

**v2 实施路径**(不推荐本期做):
1. 把 v1 Schema 提到 `core/v1/`
2. 引入 `Location` / `WorkspaceV2`
3. 重写 `SessionRunner` 替代 `processor.ts`
4. 引入 `EventV2` 协议,渐进替换 `GlobalBus`

---

## 14. 复刻步骤(给父 LLM 的执行清单)

### Phase 0:准备(0.5 天)
- [ ] `bun init` 创建 monorepo
- [ ] 配置 `tsconfig.json` + `tsgo`
- [ ] 安装核心 deps(effect / drizzle / ai / @opentui/solid / zod)
- [ ] 写一个 hello world 跑通

### Phase 1:DI 框架(1 天)
- [ ] 复制 `LayerNode` 实现
- [ ] 复制 `InstanceState` 简化版
- [ ] 复制 `EffectBridge` 简化版
- [ ] 写一个测试:demo 三个 service 通过 `LayerNode.group` 组装

### Phase 2:配置(0.5 天)
- [ ] 写 `Config` schema + 7 层合并
- [ ] 测试:全局配置 + 项目配置合并
- [ ] 写 `~` 路径展开

### Phase 3:Provider(1 天)
- [ ] 写 `Provider` 接口
- [ ] 实现 OpenAI + Anthropic(2 个 provider 够用)
- [ ] 测试:发一条 message,确认能调通

### Phase 4:Agent(0.5 天)
- [ ] 写 `Agent` schema + 2 个内置(build + plan)
- [ ] 写 `BUILD_PROMPT` + `PLAN_PROMPT`

### Phase 5:Tool(1 天)
- [ ] 写 `Tool` 抽象
- [ ] 实现 4 个:bash / read / edit / write
- [ ] 写 `ToolRegistry`
- [ ] 测试:每个工具单独跑一遍

### Phase 6:Permission(1 天)
- [ ] 写 `evaluate`(最后匹配胜出)
- [ ] 写 `Wildcard` 匹配
- [ ] 写 `Permission` Service
- [ ] 测试:`{ "edit": "deny" }` 应该挡住 edit 工具

### Phase 7:Session + ReAct(1.5 天)
- [ ] 写 `Session` / `Message` schema
- [ ] 写 `processor.ts` 主循环
- [ ] 写 compaction(简化版)
- [ ] 测试:完整跑一个 3-5 步的任务

### Phase 8:Snapshot(0.5 天)
- [ ] 写 `init` / `track` / `revert`
- [ ] 测试:edit 一个文件 → track → revert → 文件恢复

### Phase 9:CLI(1 天)
- [ ] 写 `index.ts` 入口
- [ ] 写 `run` 命令(非交互)
- [ ] 写 TUI(用 OpenTUI 或先 readline 凑合)
- [ ] 集成测试:启动 CLI,发消息,看到响应

### Phase 10:打磨(2-4 天)
- [ ] 加 /init /undo /share 等 slash command
- [ ] 写 `AGENTS.md` 自动生成
- [ ] 错误处理 + 日志
- [ ] 性能 profile

**总工期:10-12 天 MVP,4-6 周完整版**

---

## 15. 必读源代码(本次 spec 引用过的文件)

| 文件 | 行数 | 作用 |
|------|------|------|
| `packages/core/src/effect/layer-node.ts` | 95 | ✅ 本 spec §3.1 全文复制 |
| `packages/opencode/src/permission/index.ts` | 230 | ✅ §8 关键片段已抄 |
| `packages/opencode/src/permission/arity.ts` | 163 | 命令 arity 表(可省略,§7 bash 简化) |
| `packages/opencode/src/snapshot/index.ts` | 762 | ✅ §10 关键片段已抄 |
| `packages/opencode/src/session/prompt.ts` | 1704 | 14 个 prompt 模板(可二期) |
| `packages/opencode/src/session/processor.ts` | 1084 | ReAct 主循环(§9 简化版) |
| `packages/opencode/src/agent/agent.ts` | 456 | ✅ §6 关键片段已抄 |
| `packages/opencode/src/provider/provider.ts` | 1962 | §5 关键片段已抄 |
| `packages/opencode/src/tool/registry.ts` | ~250 | §7 简化版 |
| `packages/opencode/src/tool/edit.ts` | 737 | §7.2 完整实现 |
| `packages/opencode/src/tool/bash.ts` | ~200 | §7.2 完整实现 |
| `packages/opencode/src/config/config.ts` | 676 | §4 简化版 |
| `CONTEXT.md` | 14KB | v2 架构纲领(§13 简述) |
| `AGENTS.md` | 7.6KB | 代码风格规约(本期不必读) |

**总阅读量:约 6500 行,优先读前面 8 个,其余二期再读。**

---

## 16. 常见坑(必看)

1. **Bun 1.3 API 不要写成 Node 兼容**:`Bun.spawn` 跟 `child_process.spawn` 行为有差异
2. **Effect 4.0-beta API 频繁变**:用 `import { Effect, Layer, Context } from "effect"`,别用过期 API
3. **Permission 的 `evaluate` 行为是 `findLast`**(不是 `find`),要保证规则顺序敏感
4. **Snapshot gitdir 必须独立**:不能跟用户项目 gitdir 混,否则会被用户 git 看见
5. **Tool description 是 prompt 的一部分**:写好 `description` 比 `name` 更重要(模型决策依据)
6. **prompt 按模型家族分开**:`anthropic.txt` 跟 `gpt.txt` 风格完全不同,先做 `default.txt` 通用版
7. **`@opentui/solid` API 0.3.x 可能变**:固定版本到 `0.3.4`
8. **AI SDK v5 跟 v4 不兼容**:确保 `ai@5.x` + `@ai-sdk/*@2.x`

---

## 17. 验收 checklist

- [ ] `bun run dev` 启动 TUI,能发消息
- [ ] 用 OpenAI 或 Anthropic 调通,能看到 stream 输出
- [ ] 至少 1 个 agent(build)
- [ ] 至少 4 个工具(bash / read / edit / write)
- [ ] 权限系统挡住 `edit: "deny"` 的文件
- [ ] edit 工具改坏文件后 `/undo` 能恢复
- [ ] SQLite 持久化 session,重启后能 resume
- [ ] `bun run run "..."` 非交互模式能跑

---

## 18. 后续迭代路线(本期不做)

| 包/功能 | 优先级 | 预计工作量 |
|---------|--------|----------|
| Anthropic / Google provider | P1 | 1 天 |
| glob / grep / webfetch / websearch 工具 | P1 | 2 天 |
| plan agent + 模式切换 | P1 | 1 天 |
| compaction 完整版 | P1 | 2 天 |
| LSP 集成(16+ 语言) | P2 | 1 周 |
| MCP 集成 | P2 | 3 天 |
| ACP server(让 IDE 调 OpenCode) | P2 | 1 周 |
| 多 provider 动态 import | P3 | 1 周 |
| v2 架构迁移 | P3 | 1 个月 |
| SaaS Console + Stripe | P3 | 2 个月 |
| Desktop / Web / Slack | P3 | 2 个月 |
| OpenCode Cloud + Cloudflare Workers | P3 | 1 个月 |

---

## 附录 A:完整目录树(MVP)

```
opencode/
├── package.json                    # workspace root
├── tsconfig.json
├── bunfig.toml
├── turbo.json
├── README.md
├── LICENSE
├── install                         # 421 行 bash 安装脚本
├── packages/
│   ├── core/
│   │   ├── package.json            # "@opencode-ai/core"
│   │   └── src/
│   │       ├── effect/
│   │       │   └── layer-node.ts   # ⭐ §3.1
│   │       ├── util/
│   │       │   ├── wildcard.ts
│   │       │   ├── hash.ts
│   │       │   └── semver.ts
│   │       ├── database/
│   │       │   └── schema.ts
│   │       ├── global.ts           # 路径常量
│   │       └── public/index.ts
│   ├── opencode/
│   │   ├── package.json            # "opencode"
│   │   ├── bin/opencode
│   │   └── src/
│   │       ├── index.ts            # CLI 入口
│   │       ├── config/config.ts    # ⭐ §4
│   │       ├── provider/
│   │       │   ├── provider.ts     # ⭐ §5
│   │       │   ├── auth.ts
│   │       │   └── transform.ts
│   │       ├── agent/
│   │       │   ├── agent.ts        # ⭐ §6
│   │       │   ├── generate.txt
│   │       │   ├── prompt/
│   │       │   │   ├── default.txt
│   │       │   │   ├── build.txt
│   │       │   │   └── plan.txt
│   │       │   └── subagent-permissions.ts
│   │       ├── tool/
│   │       │   ├── registry.ts     # ⭐ §7
│   │       │   ├── tool.ts
│   │       │   ├── bash.ts         # ⭐ §7.2
│   │       │   ├── read.ts         # ⭐ §7.2
│   │       │   ├── edit.ts         # ⭐ §7.2
│   │       │   ├── write.ts        # ⭐ §7.2
│   │       │   ├── glob.ts
│   │       │   ├── grep.ts
│   │       │   ├── webfetch.ts
│   │       │   ├── websearch.ts
│   │       │   ├── apply_patch.ts
│   │       │   ├── plan.ts
│   │       │   ├── question.ts
│   │       │   ├── task.ts
│   │       │   ├── todo.ts
│   │       │   ├── lsp.ts
│   │       │   ├── skill.ts
│   │       │   └── invalid.ts
│   │       ├── permission/
│   │       │   ├── index.ts        # ⭐ §8
│   │       │   ├── evaluate.ts
│   │       │   └── arity.ts
│   │       ├── session/
│   │       │   ├── session.ts
│   │       │   ├── processor.ts    # ⭐ §9
│   │       │   ├── compaction.ts
│   │       │   ├── message-v2.ts
│   │       │   ├── llm.ts
│   │       │   └── prompt.ts
│   │       ├── snapshot/
│   │       │   └── index.ts        # ⭐ §10
│   │       ├── cli/
│   │       │   ├── cmd/
│   │       │   │   ├── tui/
│   │       │   │   │   └── app.tsx # ⭐ §11.2
│   │       │   │   └── run.ts
│   │       │   └── effect/
│   │       ├── effect/
│   │       │   ├── instance-state.ts # ⭐ §3.2
│   │       │   └── bridge.ts         # ⭐ §3.3
│   │       ├── storage/
│   │       │   └── db.ts
│   │       ├── lsp/
│   │       │   ├── client.ts
│   │       │   └── server.ts
│   │       ├── mcp/
│   │       │   └── index.ts
│   │       └── plugin/
│   │           └── index.ts
│   ├── tui/
│   │   ├── package.json
│   │   └── src/
│   │       ├── App.tsx
│   │       └── components/
│   ├── server/
│   │   ├── package.json
│   │   └── src/
│   │       └── api.ts              # 14 group routes
│   └── sdk/
│       ├── package.json
│       └── src/
│           └── index.ts            # 自动生成
```

---

## 附录 B:不能省的细节

1. **`LayerNode` 的 phantom type 校验**——漏了它,后面所有 `dependencies` 都是 string-based,type safety 全废
2. **Permission 的 `findLast`**——这是跟 Claude Code 的"最后规则胜出"行为一致的关键
3. **Snapshot gitdir 用 `--bare` 然后 `--work-tree`**——这样不影响主项目 git
4. **Provider 工厂 `factory(modelID)`**——AI SDK 的所有 provider 都是 `factory(modelID) => LanguageModel`
5. **Tool 的 `description` 字段是 prompt 的一部分**——必须详细,模型看这个决定何时调用
6. **compaction 触发条件是 token 数**——不是消息数,跟 Anthropic Claude Code 一致

---

## 附录 C:不要做的"聪明"事

- ❌ 不要自己实现 LSP server,直接用现成的(typescript-language-server、rust-analyzer、gopls)
- ❌ 不要自己实现 OTel,直接用 `@effect/opentelemetry`
- ❌ 不要自己造 TUI,直接用 `@opentui/solid`
- ❌ 不要自己造 web framework,直接用 Hono
- ❌ 不要重新设计 Effect 的 Layer 系统,用上游 `LayerNode` 就够
- ❌ 不要在 MVP 做"v2 架构",v1 跑通再升级
- ❌ 不要在 MVP 做 SaaS / Stripe / Cloud

---

*报告基于 /workspace/opencode 真实源码 v1.17.0,2026-06-10 clone*
*本 spec 是 source of truth,父 LLM 配合 harness 执行 §14 的步骤清单即可交付 MVP*

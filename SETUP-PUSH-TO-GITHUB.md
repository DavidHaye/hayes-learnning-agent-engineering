# GitHub 推送准备指南

> 目标:把 `/workspace`(AI agent 框架工程研究的 78 篇报告仓库)推到你的 GitHub public 仓库
> URL:`https://github.com/DavidHaye/hayes-learnning-agent-engineering`

---

## 0. 在你跑命令前,我需要知道 2 件事

### 问题 1:你的 GitHub 仓库是不是空的?

```bash
# 在你本地跑(不是这里),先看仓库当前状态:
cd /path/to/your/existing/repo
git ls-files | head -10
# 或
ls
```

**A. 空仓库**(刚创建没内容)→ 直接 push,我们的 reports/ 会成为主分支
**B. 已有内容** → 我建议改用**子目录模式**(避免冲突)

### 问题 2:你想用哪种推送方式?

```bash
# 方式 1: HTTPS(简单,需要 token 或 GitHub CLI)
git remote add origin https://github.com/DavidHaye/hayes-learnning-agent-engineering.git

# 方式 2: SSH(已有 SSH key 配置时更顺)
git remote add origin git@github.com:DavidHaye/hayes-learnning-agent-engineering.git
```

**A. HTTPS** → 需要 Personal Access Token (PAT)
**B. SSH** → 已有 SSH key 时推荐

---

## 1. 推送流程(标准 4 步)

### 第 1 步:确认远程 + 拉空仓库(可选,如果 A 情况)

```bash
# 仓库在 A 情况(空)时:
cd /path/to/empty/repo

# 第 2 步:从我们这 clone 出 reports/ 推送内容
# (不能用 git remote add,因为我们这是独立仓库,有 6 个 commit)
# 方式 1:把我们的仓库作为 remote
git remote add source /workspace
git fetch source main
git checkout main
git merge source/main --allow-unrelated-histories
git push origin main

# 方式 2:直接复制 reports/ + .gitignore(不推荐,丢 commit history)
```

### 简化:在 GitHub 网页上**清空**仓库,然后从我这 push

```bash
# 1. 在 GitHub 仓库 Settings → Danger Zone → Delete this repository(确认空)
# 2. 重新创建空仓库(同名)
# 3. 在本地:
cd /path/to/empty/repo
git remote add origin https://github.com/DavidHaye/hayes-learnning-agent-engineering.git
git push -u origin main
```

---

## 2. 我推荐的最终方案:**B 情况 = 用子目录模式**

如果你 GitHub 仓库**已经有内容**,改用这个:

```bash
# 在你 GitHub 仓库根目录
cd /path/to/your/existing/repo

# 创建子目录
mkdir -p ai-agent-warehouse

# 把我准备好的 reports/ + .gitignore 拷进去
cp -r /workspace/reports ai-agent-warehouse/
cp /workspace/.gitignore ai-agent-warehouse/.gitignore

# 我准备好的 README + .github/workflows
cp /workspace/README.md ai-agent-warehouse/README.md  # 注意:这是 reports/README.md

# commit + push
git add ai-agent-warehouse/
git commit -m "feat: add 78 AI agent engineering reports (D24)"
git push origin main
```

**结果**:
```
https://github.com/DavidHaye/hayes-learnning-agent-engineering
├── (你现有的内容)
└── ai-agent-warehouse/         ← 新增子目录
    ├── README.md
    ├── reports/                ← 78 报告(2MB)
    │   ├── loop/
    │   ├── hermes/
    │   ├── openclaw/
    │   ├── claude-code/
    │   ├── opencode/
    │   ├── misc/
    │   └── README.md
    └── .gitignore              (避免把 src/ 拉进去)
```

---

## 3. 推送前的准备(我已经做完)

我会在 `/workspace` 准备:
- ✅ 修改 README 头部(加 GitHub badge + clone 引导)
- ✅ 创建 `.github/workflows/ci.yml`(基础 CI:链接检查)
- ✅ 创建 `push-to-github.sh` 自动化脚本
- ✅ 创建 `LICENSE`(MIT,推荐 public 仓库用)
- ✅ 写清楚"如何从我们这个仓库导出到你的 GitHub 仓库"

---

## 4. 你只需要决定一件事

**A 还是 B?**
- **A**:GitHub 仓库是空的(刚创建)→ 我给你**直接 push 脚本**
- **B**:GitHub 仓库已有内容 → 我给你**子目录模式脚本**

回我 A 或 B,我立刻给你具体的命令。

---

## 5. 不要现在跑(等我给具体命令)

⚠️ 看到这里**先别跑任何 git push**——我需要先给你做好:
1. README header 改
2. LICENSE
3. CI 配置
4. 推送脚本

然后你再跑。

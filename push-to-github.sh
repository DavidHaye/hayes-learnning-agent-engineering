#!/bin/bash
# push-to-github.sh
# 一键把 AI agent 框架工程研究仓库推到 GitHub
# 用法:
#   1. 把这个文件 + reports/ + LICENSE + .github/ 拷到你的 GitHub 仓库根
#   2. bash push-to-github.sh
#   3. 输入 GitHub Personal Access Token

set -e

GITHUB_REPO="DavidHaye/hayes-learnning-agent-engineering"
GITHUB_BRANCH="${GITHUB_BRANCH:-main}"

echo "🚀 推送 AI agent 框架工程研究到 GitHub"
echo "   目标: $GITHUB_REPO"
echo "   分支: $GITHUB_BRANCH"
echo ""

# 1. 检查 git 状态
if [ ! -d ".git" ]; then
    echo "❌ 当前目录不是 git 仓库"
    echo "请在你的 GitHub 仓库根目录运行这个脚本"
    exit 1
fi

# 2. 检查 GitHub remote
if ! git remote -v | grep -q "github.com"; then
    echo "⚠️  没有 GitHub remote,设置..."
    git remote add origin "https://github.com/${GITHUB_REPO}.git"
fi

# 3. 确认分支
current_branch=$(git symbolic-ref --short HEAD 2>/dev/null || git branch --show-current)
echo "📍 当前分支: $current_branch"
if [ "$current_branch" != "$GITHUB_BRANCH" ]; then
    echo "⚠️  当前不是 $GITHUB_BRANCH 分支"
    echo "如果你的 GitHub 默认分支是 main,继续;"
    echo "如果是 master,请用 GITHUB_BRANCH=master bash push-to-github.sh"
    echo ""
    read -p "继续吗? (y/n) " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# 4. 准备文件(如果从我们的仓库同步过来)
echo ""
echo "📦 准备文件..."

# 检查 reports/ 是否存在
if [ ! -d "reports" ]; then
    echo "❌ reports/ 目录不存在"
    echo "请先从 /workspace 复制 reports/ 目录"
    exit 1
fi

# 检查 LICENSE
if [ ! -f "LICENSE" ]; then
    echo "⚠️  LICENSE 不存在,跳过"
fi

# 检查 .gitignore
if [ ! -f ".gitignore" ]; then
    echo "⚠️  .gitignore 不存在,跳过"
fi

# 检查 .github/workflows/
if [ ! -d ".github/workflows" ]; then
    echo "⚠️  .github/workflows 不存在,跳过 CI"
fi

# 5. 检查 git 状态
echo ""
echo "🔍 Git 状态:"
git status --short | head -20

# 6. add + commit
echo ""
echo "📝 添加 + 提交..."
git add reports/ LICENSE .gitignore .github/ 2>/dev/null || true
git add reports/ 2>/dev/null || true

# 检查是否有 changes
if git diff --cached --quiet; then
    echo "ℹ️  没有 changes 需要 commit"
else
    git commit -m "feat: add 78 AI agent engineering reports (D24)

- 78 个 .md 报告(2.0M)
- 5 项目源码级对比(Hermes/OpenClaw/Claude Code/LangGraph/OpenHands)
- 3 大主题:Loop + Harness + Context
- D23 README 宝藏仓库导读
- D24 知识更新迭代
- LICENSE (MIT)
- GitHub Actions CI" 2>&1 | tail -5
fi

# 7. push
echo ""
echo "🚀 推送到 GitHub..."
echo "如果用 HTTPS,需要输入 GitHub Personal Access Token"
echo "(token 不是密码,需要在 https://github.com/settings/tokens 生成)"
echo ""

# 先试 push,如果失败提示
if git push -u origin "$GITHUB_BRANCH" 2>&1; then
    echo ""
    echo "✅ 推送成功!"
    echo "🌐 仓库: https://github.com/${GITHUB_REPO}"
    echo ""
    echo "📋 下一步:"
    echo "1. 访问 https://github.com/${GITHUB_REPO} 确认内容"
    echo "2. 在 Settings → Pages 启用 GitHub Pages(可选)"
    echo "3. 在 About 右边齿轮里加 description + topics"
    echo "   - description: 'AI agent framework engineering research warehouse'"
    echo "   - topics: ai-agents, hermes, openclaw, langgraph, openhands"
else
    echo ""
    echo "❌ 推送失败"
    echo ""
    echo "🔍 常见问题:"
    echo "1. 认证失败 → 用 Personal Access Token:"
    echo "   - https://github.com/settings/tokens → Generate new token (classic)"
    echo "   - 勾选 'repo' 权限"
    echo "   - 推送时 username=DavidHaye, password=<token>"
    echo ""
    echo "2. 仓库不是空的 → 强制 push(会覆盖):"
    echo "   git push -u origin main --force"
    echo ""
    echo "3. 仓库已有不同内容 → 用子目录模式(把 reports/ 放子目录)"
    echo "   mkdir -p ai-agent-warehouse && cp -r reports/ ai-agent-warehouse/"
    exit 1
fi

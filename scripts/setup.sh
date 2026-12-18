#!/usr/bin/env bash
# Setup claude-workflow on a new machine.
#
# Usage:
#   ./scripts/setup.sh
#
# What it does:
#   1. Checks required tools (claude, git, node)
#   2. Moves old symlinks (~/.claude/{skills,commands,agents} → this repo) into a backup
#   3. Installs the pipeline as the Claude Code plugin workflow@claude-workflow
#   4. Prints next steps for project-level AGENTS.md and memory

set -euo pipefail

CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_DIR="$CLAUDE_DIR/backups/setup-$(date +%Y%m%d-%H%M%S)"
BACKUP_USED=0

backup_path() {
  # Move an existing path into BACKUP_DIR (created lazily so empty runs leave no folder).
  local src="$1"
  if [ "$BACKUP_USED" -eq 0 ]; then
    mkdir -p "$BACKUP_DIR"
    BACKUP_USED=1
  fi
  mv "$src" "$BACKUP_DIR/$(basename "$src")"
  echo "    Backed up: $src -> $BACKUP_DIR/$(basename "$src")"
}

echo "==> claude-workflow setup"
echo "    Repo:   $REPO_DIR"
echo "    Target: $CLAUDE_DIR"
echo ""

# 1. Check tool dependencies
echo "==> Checking tool dependencies..."
missing=0
for tool in claude git node npm glab gh; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "    [MISSING] $tool"
    missing=1
  else
    echo "    [ok]      $tool ($(command -v "$tool"))"
  fi
done
if [ "$missing" -eq 1 ]; then
  echo ""
  echo "    Install missing tools before continuing. See README.md."
fi
echo ""

# 2. 舊版是 symlink 進 ~/.claude;和 plugin 並存會載入兩份,搬進備份
for dst in "$CLAUDE_DIR/skills/workflow-orchestrator" "$CLAUDE_DIR/commands/workflow.md" \
           "$CLAUDE_DIR/commands/workflow" "$CLAUDE_DIR"/agents/*.md; do
  if [ -L "$dst" ] && [[ "$(readlink "$dst")" == "$REPO_DIR"/* ]]; then
    backup_path "$dst"
  fi
done

# 3. 裝成 plugin。裝的是 GitHub 上整合分支的那一版,複製進 ~/.claude/plugins/cache ——
#    這個工作樹怎麼切分支都不影響線上。換版本:plugin.json 的 version 調高、merge,
#    再跑 claude plugin marketplace update claude-workflow && claude plugin update workflow@claude-workflow
#    開發中的分支用 claude --plugin-dir <worktree> 試,只影響那一個 session。
SOURCE="${WORKFLOW_MARKETPLACE:-$(git -C "$REPO_DIR" remote get-url origin)}"
if claude plugin marketplace list 2>/dev/null | grep -qx '  ❯ claude-workflow'; then
  echo "==> Marketplace already added: claude-workflow"
else
  claude plugin marketplace add "$SOURCE"
fi
if claude plugin list 2>/dev/null | grep -qx '  ❯ workflow@claude-workflow'; then
  echo "==> Plugin already installed: workflow@claude-workflow"
else
  claude plugin install workflow@claude-workflow
fi
echo "    (重啟 Claude Code session 才會載入;指令是 /workflow:run、/workflow:spec …)"
echo ""

echo "==> Done."
if [ "$BACKUP_USED" -eq 1 ]; then
  echo "    Pre-existing paths were backed up to: $BACKUP_DIR"
  echo "    Delete that directory once you've confirmed the plugin works."
fi
echo ""
echo "Next steps:"
echo "  - For each project repo, copy and customize the template:"
echo "      cp $REPO_DIR/templates/project-AGENTS.md.template <repo>/AGENTS.md"
echo "  - Restore project memory (private repo):"
echo "      mkdir -p ~/.claude/projects/-Users-\$(whoami)-<project>"
echo "      git clone <your-private-memory-repo> ~/.claude/projects/-Users-\$(whoami)-<project>/memory"
echo "  - Restart Claude Code so it picks up the plugin."

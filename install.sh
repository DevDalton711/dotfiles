#!/usr/bin/env bash
# Personal dotfiles installer.
# Safe to run any number of times on Crostini, Codespaces or a local dev container.
# Owns personal tools only (shell, git, Claude Code, skills, MCP).
# Project tools (Node, Python, gcloud, deps) belong in each repo's .devcontainer.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

log() { printf '[dotfiles] %s\n' "$*"; }

# ---------------------------------------------------------------- environment
if [ "${CODESPACES:-}" = "true" ]; then
  ENV_NAME=codespaces
elif [ -n "${REMOTE_CONTAINERS:-}" ] || [ -f /.dockerenv ]; then
  ENV_NAME=devcontainer
elif [ -d /mnt/chromeos ]; then
  ENV_NAME=crostini
else
  ENV_NAME=linux
fi
log "Environment: $ENV_NAME"

# Link SRC to DEST. A real file or folder already at DEST is backed up first,
# so a link never lands inside an existing directory.
link() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv "$dest" "$dest.bak.$(date +%Y%m%d%H%M%S)"
    log "Backed up existing $dest"
  fi
  ln -sfn "$src" "$dest"
}

# Append a block to a file once, keyed by a marker comment.
append_once() {
  local file="$1" marker="$2" block="$3"
  touch "$file"
  grep -qF "$marker" "$file" || printf '\n%s\n%s\n' "$marker" "$block" >> "$file"
}

# ---------------------------------------------------------------- shell
link "$DOTFILES_DIR/.bash_aliases" "$HOME/.bash_aliases"
# Debian's stock .bashrc already sources ~/.bash_aliases. Only add it if no
# active (uncommented) line does.
if ! grep -qE '^[[:space:]]*(\.|source)[[:space:]]+~/\.bash_aliases' "$HOME/.bashrc" 2>/dev/null; then
  append_once "$HOME/.bashrc" "# dotfiles: aliases" \
    '[ -f ~/.bash_aliases ] && . ~/.bash_aliases'
fi
append_once "$HOME/.bashrc" "# dotfiles: local bin" \
  'case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac'

# ---------------------------------------------------------------- git
GIT_INCLUDE="$DOTFILES_DIR/git/aliases.gitconfig"
if ! git config --global --get-all include.path 2>/dev/null | grep -qxF "$GIT_INCLUDE"; then
  git config --global --add include.path "$GIT_INCLUDE"
  log "Added git aliases include"
fi

# ---------------------------------------------------------------- agent skills
# One skills folder, shared by every agent CLI.
for dir in "$CLAUDE_DIR" "$HOME/.agents" "$HOME/.gemini"; do
  link "$DOTFILES_DIR/skills" "$dir/skills"
done

# ---------------------------------------------------------------- Claude Code
link "$DOTFILES_DIR/claude/CLAUDE.md"        "$CLAUDE_DIR/CLAUDE.md"
link "$DOTFILES_DIR/claude/settings.json"    "$CLAUDE_DIR/settings.json"
link "$DOTFILES_DIR/claude/keybindings.json" "$CLAUDE_DIR/keybindings.json"
# Hook scripts, if you keep them in the repo. Point hook commands at
# ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/hooks/... so they work in Codespaces too.
[ -d "$DOTFILES_DIR/claude/hooks" ] && link "$DOTFILES_DIR/claude/hooks" "$CLAUDE_DIR/hooks"

# Native install (not npm). Skipped if claude is already on PATH.
CLAUDE_BIN="$(command -v claude || true)"
if [ -z "$CLAUDE_BIN" ] && [ -x "$HOME/.local/bin/claude" ]; then
  CLAUDE_BIN="$HOME/.local/bin/claude"
fi
if [ -z "$CLAUDE_BIN" ]; then
  log "Installing Claude Code (native)"
  curl -fsSL https://claude.ai/install.sh | bash
  CLAUDE_BIN="$HOME/.local/bin/claude"
fi

# User-scope MCP servers live in ~/.claude.json, which Claude Code manages.
# Register them with the CLI instead of linking a file it never reads.
if [ -n "${GH_PAT:-}" ] && [ -x "$CLAUDE_BIN" ]; then
  "$CLAUDE_BIN" mcp remove --scope user github >/dev/null 2>&1 || true
  "$CLAUDE_BIN" mcp add-json --scope user github \
    "{\"type\":\"http\",\"url\":\"https://api.githubcopilot.com/mcp\",\"headers\":{\"Authorization\":\"Bearer ${GH_PAT}\"}}" \
    >/dev/null
  log "Registered GitHub MCP server (user scope)"
else
  log "GH_PAT not set: skipped GitHub MCP server"
fi

log "Done. Open a new terminal to pick up shell changes."

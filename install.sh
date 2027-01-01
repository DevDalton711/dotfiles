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

# ---------------------------------------------------------------- secret guard
# 1. Git's global ignore file gets the key-file list in git/ignore. It's a block
#    between markers, because Claude Code adds its own lines to the same file.
GIT_IGNORE="$(git config --global --type=path core.excludesFile 2>/dev/null || true)"
GIT_IGNORE="${GIT_IGNORE:-${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore}"
mkdir -p "$(dirname "$GIT_IGNORE")"
touch "$GIT_IGNORE"
tmp="$(mktemp)"
{
  sed '/^# >>> dotfiles/,/^# <<< dotfiles/d' "$GIT_IGNORE"
  echo "# >>> dotfiles: key files"
  cat "$DOTFILES_DIR/git/ignore"
  echo "# <<< dotfiles"
} > "$tmp"
if ! cmp -s "$tmp" "$GIT_IGNORE"; then
  cat "$tmp" > "$GIT_IGNORE"
  log "Updated the key-file list in $GIT_IGNORE"
fi
rm "$tmp"

# 2. git/hooks/pre-push scans new commits before they leave this machine.
GIT_HOOKS="$(git config --global core.hooksPath 2>/dev/null || true)"
if [ -z "$GIT_HOOKS" ]; then
  git config --global core.hooksPath "$DOTFILES_DIR/git/hooks"
  log "Turned on the secret scan before each push"
elif [ "$GIT_HOOKS" != "$DOTFILES_DIR/git/hooks" ]; then
  log "Kept this machine's own core.hooksPath ($GIT_HOOKS): no secret scan on push"
fi

# 3. The scanner: gitleaks, official release, pinned and checked by checksum.
# To upgrade: change the version and both checksums (on its release page), then
# run dotup.
GITLEAKS_VERSION=8.30.1
case "$(uname -m)" in
  x86_64) gl_arch=x64 gl_sum=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
  aarch64) gl_arch=arm64 gl_sum=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080 ;;
  *) gl_arch="" gl_sum="" ;;
esac
GITLEAKS_BIN="$HOME/.local/bin/gitleaks"
if [ "$("$GITLEAKS_BIN" version 2>/dev/null || true)" != "$GITLEAKS_VERSION" ]; then
  tmp="$(mktemp -d)"
  if [ -n "$gl_arch" ] \
    && curl -fsSL -o "$tmp/gitleaks.tar.gz" "https://github.com/gitleaks/gitleaks/releases/download/v$GITLEAKS_VERSION/gitleaks_${GITLEAKS_VERSION}_linux_$gl_arch.tar.gz" \
    && echo "$gl_sum  $tmp/gitleaks.tar.gz" | sha256sum -c --status \
    && tar -xzf "$tmp/gitleaks.tar.gz" -C "$tmp" gitleaks; then
    mkdir -p "$(dirname "$GITLEAKS_BIN")"
    install -m 755 "$tmp/gitleaks" "$GITLEAKS_BIN"
    log "Installed gitleaks $GITLEAKS_VERSION"
  else
    log "gitleaks install failed: pushes only get the file name check. Run dotup to retry."
  fi
  rm -r "$tmp"
fi

# ---------------------------------------------------------------- agent skills
# Each repo skill is linked one by one, so a skills folder can still hold
# skills that aren't in the repo (like Claude Code's own synced/ folder),
# and those never end up inside this repo.
# ~/.gemini/skills is read by Antigravity CLI; ~/.gemini/config/skills by the
# Antigravity app too. ~/.agents/skills is kept for tools that use the shared path.
for dir in "$CLAUDE_DIR" "$HOME/.agents" "$HOME/.gemini" "$HOME/.gemini/config"; do
  skills="$dir/skills"
  # An older version of this script linked the whole folder. Undo that.
  if [ -L "$skills" ]; then rm "$skills"; fi
  mkdir -p "$skills"
  for skill in "$DOTFILES_DIR"/skills/*/; do
    [ -d "$skill" ] || continue
    link "${skill%/}" "$skills/$(basename "$skill")"
  done
  # Drop links to skills that were removed from the repo.
  for l in "$skills"/*; do
    if [ -L "$l" ] && [ ! -e "$l" ] && readlink "$l" | grep -q "^$DOTFILES_DIR/"; then rm "$l"; fi
  done
done

# ---------------------------------------------------------------- Claude Code
link "$DOTFILES_DIR/claude/CLAUDE.md"        "$CLAUDE_DIR/CLAUDE.md"
link "$DOTFILES_DIR/claude/keybindings.json" "$CLAUDE_DIR/keybindings.json"

# ---------------------------------------------------------------- Antigravity
# Same global rules for Antigravity (CLI and app) as for Claude Code.
link "$DOTFILES_DIR/claude/CLAUDE.md" "$HOME/.gemini/GEMINI.md"

# Claude-only skills (slash commands like /new-app). Linked into Claude Code's
# skills folder only, not the shared agent folders above.
for skill in "$DOTFILES_DIR"/claude/skills/*/; do
  [ -d "$skill" ] || continue
  link "${skill%/}" "$CLAUDE_DIR/skills/$(basename "$skill")"
done

# settings.json is merged, not linked: each machine keeps its own hooks,
# plugins and anything else, and gets the shared allow and deny rules added.
# The status line is set to this repo's script unless the machine already
# has a different status line, which is left alone.
SETTINGS="$CLAUDE_DIR/settings.json"
SHARED="$DOTFILES_DIR/claude/settings.json"
STATUSLINE="$DOTFILES_DIR/claude/statusline.sh"
chmod +x "$STATUSLINE"
if [ -L "$SETTINGS" ]; then
  # An older version of this script linked it. Turn it back into a real file.
  cp --remove-destination "$(readlink -f "$SETTINGS")" "$SETTINGS"
fi
if command -v jq >/dev/null; then
  had_settings=no
  if [ -s "$SETTINGS" ]; then had_settings=yes; else echo '{}' > "$SETTINGS"; fi
  tmp="$(mktemp)"
  jq -s --arg sl "$STATUSLINE" '.[0] as $d | .[1]
         | .["$schema"] = $d["$schema"]
         | .permissions.allow = (((.permissions.allow // []) + $d.permissions.allow) | unique)
         | .permissions.deny = (((.permissions.deny // []) + $d.permissions.deny) | unique)
         | if (.statusLine == null) or ((.statusLine.command // "") | endswith("/claude/statusline.sh"))
           then .statusLine = {"type": "command", "command": $sl}
           else . end' \
    "$SHARED" "$SETTINGS" > "$tmp"
  if ! cmp -s "$tmp" "$SETTINGS"; then
    [ "$had_settings" = no ] || cp "$SETTINGS" "$SETTINGS.bak.$(date +%Y%m%d%H%M%S)"
    mv "$tmp" "$SETTINGS"
    log "Merged shared rules into Claude Code settings"
  else
    rm "$tmp"
  fi
  if ! jq -e --arg sl "$STATUSLINE" '.statusLine.command == $sl' "$SETTINGS" >/dev/null; then
    log "Kept this machine's own status line in $SETTINGS"
  fi
elif [ ! -s "$SETTINGS" ]; then
  cp "$SHARED" "$SETTINGS"
  log "Added Claude Code settings (no jq: status line skipped)"
else
  log "jq not found: skipped merging rules and status line into $SETTINGS"
fi
# Hooks stay on each machine in $CLAUDE_DIR/hooks; this script doesn't touch them.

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

# ---------------------------------------------------------------- fzf
# Fuzzy search for the shell (keys are set up in .bash_aliases). Official repo,
# pinned release, installed to ~/.fzf without sudo, so Crostini and Codespaces
# get the same version. Distro packages are too old for `fzf --bash`.
# To upgrade: change FZF_VERSION and run dotup.
FZF_VERSION=0.75.0
FZF_DIR="$HOME/.fzf"
fzf_have="$("$FZF_DIR/bin/fzf" --version 2>/dev/null | cut -d' ' -f1 || true)"
if [ "$fzf_have" != "$FZF_VERSION" ]; then
  log "Installing fzf $FZF_VERSION"
  if [ -d "$FZF_DIR/.git" ]; then
    git -C "$FZF_DIR" fetch --quiet --depth 1 origin tag "v$FZF_VERSION"
    git -C "$FZF_DIR" -c advice.detachedHead=false checkout --quiet "v$FZF_VERSION"
  else
    if [ -e "$FZF_DIR" ]; then
      mv "$FZF_DIR" "$FZF_DIR.bak.$(date +%Y%m%d%H%M%S)"
      log "Backed up existing $FZF_DIR"
    fi
    git clone --quiet --depth 1 --branch "v$FZF_VERSION" \
      https://github.com/junegunn/fzf.git "$FZF_DIR"
  fi
  # --bin downloads the binary only; it doesn't touch .bashrc.
  "$FZF_DIR/install" --bin >/dev/null
fi

# ---------------------------------------------------------------- claude-mem
# Memory plugin for Claude Code, from thedotmack's repo only (look-alike copies
# exist). It's a plugin, so Claude Code installs it; copying files won't work.
# Memory stays in ~/.claude-mem on each machine: a new codespace starts empty.
# Needs Node 20.19+ or 22.12+; it adds Bun and uv itself if they're missing.
if [ -x "$CLAUDE_BIN" ]; then
  if "$CLAUDE_BIN" plugin list 2>/dev/null | grep -q 'claude-mem'; then
    :
  else
    log "Installing claude-mem plugin"
    "$CLAUDE_BIN" plugin marketplace add thedotmack/claude-mem >/dev/null 2>&1 || true
    "$CLAUDE_BIN" plugin install claude-mem@thedotmack >/dev/null 2>&1 \
      || log "claude-mem install failed: run 'claude plugin install claude-mem@thedotmack' to see why"
  fi
else
  log "Claude Code not found: skipped claude-mem plugin"
fi

# ---------------------------------------------------------------- Firebase
# Firebase's agent skills and MCP server for Claude Code, from Firebase's own
# repo (firebase/agent-skills). It's a plugin, so Claude Code installs it.
# The MCP server runs through npx (needs Node) and wants one sign-in per
# machine: npx -y firebase-tools@latest login (add --no-localhost in a codespace).
# Antigravity gets Firebase from its own Marketplace, not from this script.
if [ -x "$CLAUDE_BIN" ]; then
  if "$CLAUDE_BIN" plugin list 2>/dev/null | grep -q 'firebase@firebase'; then
    :
  else
    log "Installing Firebase plugin"
    "$CLAUDE_BIN" plugin marketplace add firebase/agent-skills >/dev/null 2>&1 || true
    "$CLAUDE_BIN" plugin install firebase@firebase >/dev/null 2>&1 \
      || log "Firebase install failed: run 'claude plugin install firebase@firebase' to see why"
  fi
else
  log "Claude Code not found: skipped Firebase plugin"
fi

# ---------------------------------------------------------------- npm
# Keeps npm on its latest release, so a new or rebuilt codespace doesn't fall
# back to the npm that came with its Node. Skipped if npm is already current.
# Newer npm releases drop older Node versions, so the update only runs when
# this machine's Node is one the new npm supports. Never uses sudo: where the
# global folder needs root (like a system Node on Crostini), it just warns.
if command -v npm >/dev/null && command -v node >/dev/null; then
  npm_check() { if command -v timeout >/dev/null; then timeout 60 "$@"; else "$@"; fi; }
  npm_have="$(npm --version 2>/dev/null || true)"
  npm_latest="$(npm_check npm view npm@latest version 2>/dev/null || true)"
  if [ -z "$npm_latest" ]; then
    log "npm update skipped: couldn't look up the latest npm version"
  elif [ "$npm_have" = "$npm_latest" ]; then
    :
  else
    npm_engines="$(npm_check npm view "npm@$npm_latest" engines.node 2>/dev/null || true)"
    # Check Node against the new npm's range with the semver copy npm ships.
    node_ok="$(NPM_SEMVER="$(npm root -g 2>/dev/null)/npm/node_modules/semver" \
      RANGE="$npm_engines" node -e '
        try {
          const semver = require(process.env.NPM_SEMVER);
          const range = process.env.RANGE;
          console.log(!range || semver.satisfies(process.version, range) ? "yes" : "no");
        } catch (e) { console.log("unknown"); }' 2>/dev/null || echo unknown)"
    if [ "$node_ok" = "no" ]; then
      log "npm update skipped: npm $npm_latest needs Node $npm_engines, this machine has $(node --version)"
    else
      log "Updating npm $npm_have -> $npm_latest"
      if npm_check npm install -g "npm@$npm_latest" >/dev/null 2>&1; then
        log "npm is now $(npm --version 2>/dev/null || echo unknown)"
      else
        log "npm update failed: run 'npm install -g npm@latest' to see why"
      fi
    fi
  fi
else
  log "npm not found: skipped npm update"
fi

log "Done. Open a new terminal to pick up shell changes."

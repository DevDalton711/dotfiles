# Checkpoint commit before an agent task.
# --no-verify skips pre-commit hooks (husky, lint-staged) for checkpoints only.
savepoint() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "Not in a git repo"; return 1; }
  git add -A && git commit --no-verify -m "checkpoint: ${1:-before ai edit}"
}

# Throw away everything since the last commit, after showing what goes.
# Ignored files (.env, tokens) are kept, since git clean -fd skips them.
undo-ai() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "Not in a git repo"; return 1; }
  if [ -z "$(git status --porcelain)" ]; then echo "Nothing to undo"; return 0; fi
  git status --short
  read -r -p "Discard all of the above? [y/N] " ans
  [ "$ans" = "y" ] || { echo "Kept everything"; return 0; }
  git reset --hard HEAD && git clean -fd
}

# Squash the checkpoint commits on this branch into one before you push.
# Usage: squash-checkpoints "feat: real message"
squash-checkpoints() {
  local base
  base="$(git log --format='%H %s' | awk '$2 != "checkpoint:" {print $1; exit}')"
  [ -n "$base" ] || { echo "No non-checkpoint commit found"; return 1; }
  git reset --soft "$base" && git commit -m "${1:?Give a commit message}"
}

# ---------------------------------------------------------------- shortcuts

# Pull the newest dotfiles and rerun the installer, then reload the shell.
# Works on Crostini (~/dotfiles) and Codespaces (/workspaces/dotfiles):
# it finds the repo from where ~/.bash_aliases links to.
dotup() {
  local d
  d="$(dirname "$(readlink -f "$HOME/.bash_aliases")")"
  [ -f "$d/install.sh" ] || { echo "Can't find dotfiles (looked in $d)"; return 1; }
  git -C "$d" pull && bash "$d/install.sh" && exec bash
}

# Switch to main and pull the newest commits.
syncmain() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "Not in a git repo"; return 1; }
  git switch main && git pull
}

# Start a new branch from the newest main. Usage: nb fix-login
nb() {
  [ -n "${1:-}" ] || { echo "Usage: nb <branch-name>"; return 1; }
  syncmain && git switch -c "$1"
}

# Open a Codespace in VS Code in the browser. Lists yours to pick from.
# Pass a repo to narrow it: cs DevDalton711/macro-tracker
cs() {
  command -v gh >/dev/null || { echo "gh is not installed. Install steps: https://github.com/cli/cli#installation"; return 1; }
  if [ -n "${1:-}" ]; then gh codespace code --web -R "$1"; else gh codespace code --web; fi
}

# ---------------------------------------------------------------- fzf
# Ctrl+R searches history, Ctrl+T pastes a file path, Alt+C jumps to a
# folder, and **<Tab> fuzzy-completes (cd **<Tab>). install.sh puts fzf in ~/.fzf.
if [[ $- == *i* ]] && [ -x "$HOME/.fzf/bin/fzf" ]; then
  case ":$PATH:" in *":$HOME/.fzf/bin:"*) ;; *) export PATH="$HOME/.fzf/bin:$PATH" ;; esac
  eval "$(fzf --bash)"
fi

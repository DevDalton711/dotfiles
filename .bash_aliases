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

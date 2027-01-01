# Global notes for Claude Code (all projects)

- I work on an ASUS Chromebook Plus (Crostini, Debian) and in GitHub Codespaces.
  Give Linux commands. Flag anything that only works on Windows or macOS.
- I run commands in a separate Linux terminal window, not VS Code's integrated one.
- Keep replies short in coding sessions. Do the work, then summarize in a few lines.
- Before a risky multi-file change, suggest `savepoint` (my checkpoint alias).
- Never read or print secrets (.env files, tokens, keys). Ask me instead.
- Prefer the stack already in the repo over adding new dependencies.
- If the secret scan stops a push, don't use `--no-verify`. Tell me what it found.
- New Supabase tables get row level security with owner-only rules, never "any
  signed-in user". New API routes check the sign-in before anything else.

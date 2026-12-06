---
name: new-app
description: Start a new app repo from the app-starter template (private, under DevDalton711) and fill in its name.
disable-model-invocation: true
argument-hint: "[app-name]"
arguments: [name]
---

Start a new app called `$name` from the `DevDalton711/app-starter` template.

1. If no name was given, ask for one. It must be lowercase letters, digits and
   hyphens only (it becomes the repo name and the Cloud Run service name).
2. Check the repo doesn't exist yet: `gh repo view DevDalton711/$name`.
   If it exists, stop and say so.
3. Pick the folder: if the current directory is inside a git repo, ask where
   to put the new one. Otherwise clone into the current directory.
4. Create it (private) and clone it:
   `gh repo create DevDalton711/$name --private --template DevDalton711/app-starter --clone`
   - If GitHub says the token can't create repos (common in a Codespace),
     stop and tell me to run `/new-app` on the Chromebook instead.
   - If the clone comes back empty, GitHub is still copying the template:
     wait a few seconds, then `git pull` inside it.
5. In `$name/infra/config.env` set `GH_REPO=DevDalton711/$name` and
   `SERVICE=$name-api`. Change nothing else.
6. Commit that one change: `git commit -am "Configure app name"`.
   Don't push. The first push runs the deploy workflow.
7. Finish with the next setup steps from the new repo's README, as a short
   list: steps 3 to 5 (Google Cloud bootstrap, first push, Vercel).

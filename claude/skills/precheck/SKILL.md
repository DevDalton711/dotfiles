---
name: precheck
description: Run this repo's tests, lint and build before a push, and report what passed and what failed.
disable-model-invocation: true
---

Run the checks this repo already has, from the repo root, and report.

1. Find them, in this order, and use the first that exists:
   - a `Makefile` with a `test` target: `make test`, then `npm run build`
     inside each folder whose `package.json` has a `build` script
   - a root `package.json`: its `test`, `lint` and `build` scripts, the ones it has
   - Python tests (`tests/` or `pytest.ini` or `pyproject.toml`): `pytest -q`
2. Run them. Don't install anything new. If a tool is missing, say which.
3. Report in a few lines: each check with pass or fail, and for a failure the
   first error and the file it points to.
4. Don't fix anything unless I ask.

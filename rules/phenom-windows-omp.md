---
description: Windows and omp basics
alwaysApply: true
trigger: always_on
---
# Windows and omp basics

- `pwsh -NoProfile -Command '...'` for short powershell commands.
- Call `todo` `op: "init"` once per plan (`list` or flat `items`); never re-call `init` for progress (it resets the whole list), use `start`, `done`, `append`, `drop`, `rm`.

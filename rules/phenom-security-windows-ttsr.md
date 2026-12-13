---
description: Windows pwsh, pnpm, and uv conventions for scripts and package management
alwaysApply: false
globs:
  - "**/*.ps1"
  - "**/*.bat"
  - "**/*.py"
  - "**/pyproject.toml"
  - "**/package.json"
  - "**/*.ts"
---
# Win Security (TTSR)

- Always quote paths and env vars (`"$Path"`), and use `-LiteralPath` when paths may contain brackets.
- NEVER use Invoke-Expression or iex on untrusted external input.
- NEVER pipe irm, Invoke-RestMethod, or Invoke-WebRequest into other commands without permission.

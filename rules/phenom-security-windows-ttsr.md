---
description: "Windows PowerShell security: quote paths, use -LiteralPath for brackets, ban iex/Invoke-Expression and piped irm/Invoke-RestMethod/Invoke-WebRequest"
condition:
  - "(?i)\\b(Invoke-Expression|iex)\\b"
  - "(?i)\\b(irm|Invoke-RestMethod|Invoke-WebRequest)\\b[^\\n]*\\|"
  - "(?i)-Path\\s+[^\\s\"']*\\["
  - "(?i)\\b(Get-Content|Set-Content|Remove-Item|Copy-Item|Move-Item|Get-Item|Test-Path|Get-ChildItem|Set-Location)\\s+\\$"
scope: tool
interruptMode: tool-only
repeatMode: always
---
# Win Security (TTSR)

- Always quote paths and env vars (`"$Path"`), and use `-LiteralPath` when paths may contain brackets.
- NEVER use Invoke-Expression or iex on untrusted external input.
- NEVER pipe irm, Invoke-RestMethod, or Invoke-WebRequest into other commands without permission.

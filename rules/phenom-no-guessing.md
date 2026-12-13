---
description: Interrupt speculation in thinking or prose and force web_search verification
condition: "(?i)\\b(I think the (flag|syntax|option|parameter) is|I'm not sure (if|whether|about the exact)|I don't (recall|remember) the exact|assuming the API|let me guess|probably takes the flag|think flag is|Need not guess)\\b"
scope: [thinking, text]
interruptMode: prose-only
repeatMode: always
---
# STOP SPECULATING: verify syntax, flags, and APIs

1. Local code: run `grep`, `read`, or `--help` via `pwsh`.
2. External libs, CLIs, or docs: call `web_search` or read the URL before writing code.

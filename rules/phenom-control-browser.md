---
description: "Browser tool: clear broken OMP UA per tab, drive the user's browser safely, and Site gotchas"
alwaysApply: true
---
# Control the Browser

OMP's UA empties `navigator.userAgentData` while keeping `navigator.userAgent`. Run this on every tab after `browser.open`, before first navigation:

```js
await t.run(async ({ page }) => {
  const cdp = await page.target().createCDPSession();
  await cdp.send("Network.setUserAgentOverride", { userAgent: "", acceptLanguage: "", platform: "", userAgentMetadata: null });
  await cdp.detach();
});
```

Empty `navigator.userAgentData.getHighEntropyValues(["fullVersionList"])` means the UA override is still set.

## Usage

- Relay uses the user's logged-in browser; on `target:`-borrowed tabs, NEVER navigate or clear cookies/storage without permission.
- Release tabs with `browser.close({ all: true })` (borrowed tabs release, not close).
- Keep request rates human.

## Sites

- eBay: `/sch/i.html?_nkw=<q>&LH_Sold=1&LH_Complete=1&_ipg=200`; filter titles to exclude unrelated items.
- Facebook Marketplace: `input[aria-label="Search Marketplace"]` or `/marketplace/<nodeId>/search/?query=<term>` (NEVER `?q=`, returns feed); wait 3s, scroll once.
- Reddit: read username from `old.reddit` `#header-bottom-right .user a` (`me.json` and `www` header omit it).

## Gotchas

- API: `browser.open({ url, name })`; `tab.press("Enter", { selector })`.
- Use `aria/Name`, CSS, or XPath selectors; NEVER use `has-text()`.
- `tab.evaluate`: expression or IIFE (no top-level `return`). Print in JS eval cells with `print()`.
- `"Chrome detached omp from this tab"` (debug bar cancelled): reuse adopted tab or set `app: "auto"`.
- `"Attempted to use detached Frame"` (idle tab closed): reopen (`persist: true` survives turns).

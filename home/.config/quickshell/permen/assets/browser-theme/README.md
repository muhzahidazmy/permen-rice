# Permen Ink — Firefox static theme

This is an optional, static Firefox theme manifest. It does not read or modify
Firefox profiles, preferences, or browser state. Accent changes made in Permen
are not pushed into this file automatically; edit a copy if you want a different
static accent.

## Manual load

1. Open Firefox and visit `about:debugging#/runtime/this-firefox`.
2. Choose **Load Temporary Add-on…**.
3. Select `manifest.json` in this directory.
4. If necessary, enable **Permen Ink** under `about:addons` → **Themes**.

Firefox may remove temporary themes when it restarts. Remove it from the same
page when finished. For a persistent install, package/review the manifest using
Firefox's normal theme publishing flow; this setup intentionally does not touch
profiles or install anything automatically.

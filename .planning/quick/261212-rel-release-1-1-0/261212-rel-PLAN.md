---
phase: quick-261212-rel
plan: 1
type: quick
---

# Quick 261212-rel: release 1.1.0 and the homepage

The user asked for a new release with the work of 261212-dar, -spo, -deu and -cmp, and for the homepage
to show it.

## What is done here

- Version 1.1.0: iOS build 104 (`Info.plist`), Android versionCode 110.
- Homepage (`docs/index.html`): a "New in 1.1" section in English and German with the 24 companions and
  six short notes. Scoped to iPhone and iPad, because streaks, companions, feelings and German are iOS.
- "What's New" copy for the App Store in English and German (`docs/store/app-store-copy.md`).
- README status.
- CI: `scripts/sync-privacy.sh` reads the policy text again. 261212-deu had wrapped the literal in
  `String(localized:)`, which the script's pattern did not match, so the iOS workflow failed on the PR.

## Not done here

The App Store upload and submission. The repo has no upload tooling; earlier builds were uploaded from
Xcode in a separate session.

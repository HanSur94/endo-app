---
phase: quick-261212-rel
plan: 1
status: complete
subsystem: release
tags: [release, homepage, ci]
key-files:
  modified:
    - Sources/EndoApp/Resources/Info.plist
    - android/app/build.gradle.kts
    - docs/index.html
    - docs/store/app-store-copy.md
    - README.md
    - scripts/sync-privacy.sh
  created:
    - docs/assets/companions/*.svg
---

# Quick 261212-rel Summary: release 1.1.0 and the homepage

- **Version.** iOS 1.1.0 (104), Android 1.1.0 (110).
- **Homepage.** New section "New in 1.1 · iPhone & iPad" between "How it works" and "Screens": the 24
  companions and six notes (completed days, companions, 19 kinds of movement, finer body map, feelings and
  the thought for the day, German). Every new string has its German entry in the page's dictionary; the
  companion names are the app's own.
- **Store copy.** "What's New — 1.1.0" in English and German.
- **CI.** The privacy parity check accepts the localized policy literal; `docs/privacy.md` is in sync.

## Checks

- `EndoAppTests` 388 passed, `EndoInsightsTests` 162 passed.
- Android `:insights:test :app:testDebugUnitTest :app:lintDebug`: build successful.
- Homepage in a browser at 1200 px and 500 px, German and English: 24 companion images load, no
  horizontal overflow.

## Limits

- The homepage describes 1.1 before 1.1.0 is in the App Store.
- The German legal texts are still a draft translation (see 261212-deu).
- No new screenshots: the page's screenshots still show 1.0.

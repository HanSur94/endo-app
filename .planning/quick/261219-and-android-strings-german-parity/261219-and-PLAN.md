---
phase: quick-261219-and
plan: 1
type: quick
subsystem: android
issues: [52, 51, 28, 30, 36]
---

# Quick 261219-and Plan: Android strings and German, dark mode, 1.1 Home extras, engine wiring

Branch `fix/android-parity-l10n`, cut from `fix/insights-engine` (pull request #64). Merge after #64.

## Scope

1. **#52** Move all user-facing Android copy to `res/values/strings.xml`, add `res/values-de/strings.xml`,
   keep every copy audit meaningful in both languages, add `locales_config.xml`. Port the language-aware
   insight wording to the Kotlin engine with German golden vectors.
2. **#51** Port, in this order: dark mode (adaptive Bloom palette), logged-days calendar and runs, daily
   affirmation, companions. Feelings already exist on Android.
3. **#28 / #30, app side** Pass suppression periods and medication names to the engine; both in the cache key.
4. **#36** Check how Android keys a day; prove it or fix it.

## Decisions

- **Copy objects stay, constants become resource getters.** `ShellCopy.TAB_LOG` and its siblings keep their
  names; each reads `R.string.…` through a process-wide `AppStrings` that the application and every activity
  install. Screens and the tests that compare a screen with its copy object did not have to be rewritten and
  now follow the language. Plain-JVM tests that read copy run under Robolectric.
- **Audits read both files and both rendered catalogs.** File level: key parity, placeholder parity, claims
  policy per language, glossary, every key used, no hard-coded copy in UI sources. Rendered: `CopyAuditTest`
  (English) and `GermanCopyTest` (German). The repo-wide l10n registries (Kotlin and Swift) claim the new files.
- **Legal texts.** No new German legal wording. Consent explainer, consent-withdrawal text and privacy policy
  stay English in the German app (`translatable="false"` / Kotlin constant). Disclaimer and report footer
  reuse the iOS German draft. All of it waits for the legal review (#57).
- **Suppression needs no schema change.** `TreatmentState` rows are appended with a timestamp on every change
  of the switch, so the periods are derived from the existing table.
- **Home extras store nothing in Room.** Runs and unlocks are derived from `DayEntry`; the three display
  preferences live in their own DataStore file. No migration, export file unchanged.
- **Companion pictures are the iOS PNGs**, byte for byte, not a vector conversion.
- **Version is not touched.** Android already says 1.1.0 (110). With the five features of #51 present that
  number is closer to the truth than before; whether to keep it is a question for the pull request.

## Not in scope

Files of other open pull requests: signing and build types in `android/app/build.gradle.kts`, the privacy
policy URL, `StoreListingCopy.kt`, `docs/`, `scripts/`, `.github/`.

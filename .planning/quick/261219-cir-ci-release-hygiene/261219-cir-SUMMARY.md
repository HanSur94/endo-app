---
phase: quick-261219-cir
plan: 1
status: complete
subsystem: ci
tags: [release, signing, ci, android]
---

# Quick 261219-cir Summary: release signing, tests before publish, CI and repo hygiene

- **Signing (#55).** `release.yml` takes one persistent key from four repository secrets, fails in a
  preflight job without them, verifies the APK and optionally pins the certificate fingerprint
  (`ANDROID_SIGNING_CERT_SHA256`). No key is generated anywhere. `ReleaseSigningConfigTest` pins the rules.
- **Tests before publish (#55, #58).** Android JVM tests and lint, iOS unit tests, and by default the iOS UI
  suite and the Android emulator suite run before the build jobs. Only the publish job can write.
- **Build (#53).** Release build type with R8, resource shrinking and env-based signing; the workflow also
  builds the app bundle as the artifact `android-play-bundle`.
- **Hygiene (#58, #54).** Nightly UI and emulator runs, Android workflow also triggered by `EndoInsights/**`
  and `ClaimsPolicy.swift`, actions pinned by SHA, Dependabot, changelog, templates, a `docs` workflow that
  runs the site sync scripts in check mode, `CONTRIBUTING.md`, release checklist.

## Checks

- `./gradlew :app:assembleRelease`: build successful, `app-release-unsigned.apk` 2.3 MB (R8 on).
- With a scratch key that existed only for the check and was deleted: `app-release.apk` produced and
  accepted by `apksigner verify`.
- `./gradlew :insights:test :app:testDebugUnitTest :app:lintDebug`: 287 and 530 tests, 0 failed, 1 skipped.
- `./scripts/sync-privacy.sh --check`: in sync. All workflow files parse as YAML.

## Limits

- The workflows themselves were not executed: `release.yml` needs the secrets, the schedules only run on
  the default branch.
- The minified APK was not started on a device or emulator (none set up on this machine). R8 problems show
  at runtime; the checklist has the device walk-through as an open item.
- The owner still has to create the key and the secrets (`docs/release/SIGNING.md`) and do the Play Console
  steps. Users of builds up to v1.1.0 have to export, uninstall, install and import once.

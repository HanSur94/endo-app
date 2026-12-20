---
phase: quick-261219-cir
plan: 1
type: quick
---

# Quick 261219-cir: release signing, tests before publish, CI and repo hygiene

From the December 2026 code review: issues #55 (each sideload APK signed with a new key), #53 (Play
release prerequisites, the part that lives in the build and the workflow), #58 (CI and repo hygiene) and
the workflow half of #54 (Swift engine changes must run the Kotlin guards).

## What is done here

- `release.yml`: no key generation. The APK and the app bundle are signed with one persistent key from
  repository secrets; the run stops in a preflight job when the secrets are missing. Test lanes run before
  the builds; the publish job alone has write permission. No default tag. Optional certificate pin.
- `android/app/build.gradle.kts`: release build type with R8, resource shrinking and a signing config read
  from environment variables; unsigned when they are absent.
- Release notes moved to `docs/release/SIDELOAD-NOTES.md` and corrected (export, uninstall, install, import
  for users of builds signed with an old key).
- `docs/release/SIGNING.md`: the one-time steps only the repository owner can do.
- `ios.yml` / `android.yml`: nightly runs including the UI and emulator suites, `EndoInsights/**` and
  `ClaimsPolicy.swift` in the Android path filter, read-only token, actions pinned by commit SHA.
- Dependabot for Gradle and GitHub Actions; changelog; pull request and feature request templates;
  issue template config; `CONTRIBUTING.md` without a hardcoded simulator and with the `l10n/` rules.
- `docs/release/RELEASE-CHECKLIST.md` brought in line with the build.

## Not done here

- Creating the signing key and the repository secrets (owner only).
- Play Console steps and the device-gated checks of the checklist.
- The Android privacy policy URL: it moves with the hosted policy page in the docs and site change.

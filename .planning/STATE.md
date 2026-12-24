---
gsd_state_version: "1.0"
milestone: v2.1
milestone_name: Multilingual
current_phase: 26
current_phase_name: Shared l10n Foundation
status: executing
stopped_at: Phase 26 complete; iOS 1.0.0, 1.0.1 and 1.1.0 released; German on iOS shipped by quick task 261212-deu; December 2026 review findings (#26–#59) in work; phases 27–33 need re-planning before they start
last_updated: "2026-12-24T00:00:00.000Z"
last_activity: 2026-12-24
last_activity_desc: Review findings merged to main; release 1.2.0 in preparation (issue #59)
state_head: 1f3b7009485f0f3ac33f91b61d808685d69381b6
progress:
  total_phases: 8
  completed_phases: 1
  total_plans: 5
  completed_plans: 5
---

# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-10-31; its "Current State" block predates the App Store releases — this file is the current record)

**Core value:** Turn everyday self-tracking into understanding — correlations, cycle/trend patterns, flare warnings, and personalized recommendations that help people with endometriosis make sense of their condition.
**Current focus:** Stabilisation after the December 2026 code review (GitHub issues #26–#59), then the re-planned rest of milestone v2.1 Multilingual (see ROADMAP.md, "v2.1 re-plan")

## Current Position

As of 2026-12-24.

Phase: 26 (Shared l10n Foundation) — COMPLETE. No roadmap phase is in execution; phases 27–33 have not started.
Status: Between phases. Work since phase 26 ran as quick tasks and releases, not as roadmap phases (see "Shipped since the last update").
Last activity: 2026-12-24 — review findings merged, release 1.2.0 in preparation

Progress: [█░░░░░░░░░] 13% (1 of 8 v2.1 phases; the count does not show what the quick tasks delivered — see REQUIREMENTS.md for the per-requirement state)

### Shipped since the last update (2026-10-31)

| Version | Date | Platform | What | Evidence |
|---------|------|----------|------|----------|
| 1.0.0 | 2026-11-01 | iOS (App Store), Android (sideload APK) | First public release | git tag `v1.0.0`; GitHub release "OpenEndo v1.0.0" |
| 1.0.1 | 2026-12-11 | iOS (App Store) | Dark mode: adaptive Bloom palette | quick task `261211-myi`; commit `31b80cc` (build 103); no git tag |
| 1.1.0 | 2026-12-12 | iOS (App Store), Android (sideload APK) | Completed days and streaks, 24 companions, 19 sports, finer body map, feelings, thought for the day, German on iOS | quick tasks `261212-dar`, `-spo`, `-deu`, `-cmp`, `-rel`; git tag `v1.1.0`; `Info.plist` 1.1.0 (104), `android/app/build.gradle.kts` 1.1.0 (110) |

- **iOS** is live on the App Store as "Open Endo" (id 6830289220). The dates above are the version dates in the repo; the day each version became available on the store is not recorded in the repo (unverified here).
- **Android** is not on Google Play. It is distributed as a sideload APK attached to the GitHub releases (`OpenEndo-v1.0.0-android.apk`, `OpenEndo-v1.1.0-android.apk`), signed with a per-build throwaway key (issue #55). It is English only and behind iOS (issue #51): no German, no dark mode, no companions or streak calendar, no iCloud sync.
- **German on iOS** was delivered by quick task `261212-deu`, not by roadmap phases 27 and 30. It took a different route than the roadmap describes: a String Catalog that follows the device (or per-app iOS Settings) language, no in-app picker, and the Swift engine writes German itself instead of emitting a language-neutral message contract. The German legal texts are an unreviewed draft (issue #57).
- **After 1.1.0, on `main`, not yet in a store release:** iOS encrypted backup and restore in the Android file format plus "erase all data" (commit `644f8c9`, issue #31); Android feelings in the check-in and day editor (commit `2a8d4ee`, issue #31); several insights and Home fixes from the review (issues #18–#25, #32, #33, #37–#39, #45).

### December 2026 code review

A code review in December 2026 produced GitHub issues #18 to #59. The six review branches (insights engine, iOS data and sync, iOS UI and privacy, Android parity, CI and release, docs and planning) are merged to `main`, followed by the leftovers in quick tasks `261224-ins`, `261224-and` and `261224-iui`. CI runs on the Mac mini (`docs/release/SELF-HOSTED-RUNNER.md`).

What stays open needs a person, not code:

| Issue | Needs |
|-------|-------|
| #34, #41 | A check on two devices with live CloudKit |
| #47 | A project mailbox, then its address in the app |
| #51 | A look at the new Android screens on a device |
| #53 | A Play Console account, its forms, and device checks |
| #55 | The Android signing key and its four repository secrets |
| #57 | Review of the German legal texts by someone qualified |

How the findings sit relative to milestone v2.1 is proposed in ROADMAP.md ("Review findings and this milestone") and still needs the owner's confirmation.

### Release 1.2.0 (in preparation)

Steps in order: `docs/release/RELEASE-1.2.0.md`. Before it can go out: the Android signing secrets (#55) for the GitHub release, and the CloudKit schema deployed to Production for the App Store release (new field `CD_dayKey`; without it sync fails for real users).

## Performance Metrics

**Velocity:**

- v2.1 plans completed: 5 (phase 26: 26-01..26-03 Android, 26-04/26-05 iOS)
- Prior milestones: v1.0 39 plans · v1.1 17 plans · v2.0 42 plans (per-plan durations live in the archived phase summaries)

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| - | - | - | - |

*Updated after each plan completion*
**Per-Plan Metrics:**

| Plan | Duration | Tasks | Files |
|------|----------|-------|-------|
| Phase 26 P01 | 9min | 3 tasks | 8 files |
| Phase 26 P02 | 12min | 3 tasks | 8 files |
| Phase 26 P03 | 20min | 3 tasks | 10 files |

Phase 26 P04/P05 (iOS half) and the quick tasks of December 2026 have no recorded durations.

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table. Recent decisions affecting current work:

- [Roadmap v2.1]: Research order kept unchanged — 26 policy/glossary → 27 engine message contract → (28 Android plumbing → 29 Android catalog ∥ 30 iOS spike + plumbing + catalog) → 31 formats/PDF → 32 DE/FR/ES translations → 33 legal/store + human gate. Translation waits for both catalog migrations so strings are translated once, into final keys.
- [Roadmap v2.1]: Branch split — Android on `claude/endo-android-version-e608a7`, iOS on a branch from `main`. Both-platform phases (26, 27, 31, 32, 33) land in two halves; shared `l10n/` files stay byte-identical on both lines; the Swift halves of 26 + 27 must be on the iOS line before Phase 30.
- [Roadmap v2.1]: Cross-platform LANG-03/04/05 + TRNS-05 are owned by Phase 30 (expected to close after Phase 28; its spike may re-word LANG-04's iOS clause). Phase 28 builds the Android half under a **Cross-platform** field; re-open the four if Phase 30 ever completes before Phase 28 verifies.
- [Research v2.1]: Engine contract is ADDITIVE — engines keep byte-identical English `headline`/`detail` and add `InsightMessage`; gate `render(message, en) == headline` on all 157 fixtures; UI + PDF render only from the message; cache stores the message with a fingerprint version bump.
- [Research v2.1]: Android per-app language WITHOUT AppCompat (framework `LocaleManager` on 33+, app-owned controller on 26–32, tag in SharedPreferences read synchronously); fallback AppCompat 1.7.1 if the API 30 check fails. iOS in-app override gated by a 1-day spike (fallback: Settings deep-link + re-word LANG-02); do not write `AppleLanguages` by default.
- [Research v2.1]: Shared dir is `l10n/` (`glossary.json`, `insight-messages.json`, `claims-policy.{de,fr,es}.json`, `golden/`); English forbidden lists stay in code unchanged (the drift test regex-parses the Swift declarations). Register fixed by SAFE-03: DE "du", FR "vous", ES "tú".
- [Carried invariants]: absence ≠ 0, the single `HonestyGate`, the ClaimsPolicy copy choke-point, no-`INTERNET` manifest, read-only Health Connect/HealthKit, zero analytics — all stay green through v2.1. Substring traps are real ("her" ⊂ "here", "cause" ⊂ "because") — the DE/FR/ES lists need allow-lists from day one.
- [Phase 26]: 26-01: DE certainty uses stems vorhersag/vorhergesag/vorherseh so allow token vorher is a pure EN-trap control
- [Phase 26]: 26-01: selfTest first-hit {category, term} fixtures verified against a reference matcher of the README spec; 26-02 Kotlin matcher must reproduce them
- [Phase 26]: 26-01: SAFE-01..03 left unchecked until the failing tests land in 26-02/26-03 (plan delivers data only)
- [Phase 26]: 26-02: No seed-data tuning needed; all DE/FR/ES fixtures green against the Kotlin matcher on first run (policyRevision stays 1)
- [Phase 26]: 26-02: README clarifies policyRevision stays 1 through Phase 26 seed tuning and is bumped on every data change from the 26-03 freeze onward
- [Phase 26]: 26-03: l10n/ frozen for the iOS copy at 411463b (last l10n change 3e70c3f); iOS takes it only via git checkout claude/endo-android-version-e608a7 -- l10n; any later data change bumps policyRevision on the Android branch first
- [Phase 26]: 26-03: glossary conformance order is register, then banned over all triggered concepts (mask on), then missing approved (mask off)
- [Phase 26]: 26-03: later phases register each localized source with one L10nSource line in the :app test registry; the tripwire fails until they do

### Pending Todos

- Confirm or change the proposed v2.1 re-plan (ROADMAP.md) before any of phases 27–33 is planned.
- Human review of the nine German legal catalog entries (issue #57) — cannot be done by a test or a document.
- MILESTONES.md has no entry yet for the App Store releases 1.0.0, 1.0.1 and 1.1.0; PROJECT.md "Current State" has a status line from 2026-12-19 above older blocks.

### Blockers/Concerns

- [Phase 30]: The iOS in-app language override is not a first-class API. Quick task `261212-deu` shipped German without an in-app picker (the language follows iOS; iOS offers a per-app language in Settings). The spike never ran; LANG-02 and the iOS clause of LANG-04 need a decision (see REQUIREMENTS.md).
- [Phase 28]: Android API 26–32 controller (cold start, recreation, WorkManager context, channel name) — the API 30 emulator check is the exit gate.
- [Phase 27]: Riskiest refactor — touches the parity anchor on both engines; stays additive so the anchor is never red mid-refactor. Since `261212-deu` the Swift engine renders German itself (`EndoInsights/Sources/EndoInsights/InsightLanguage.swift`) and the Kotlin engine is English only, so the two engines now differ in shape; the message contract (no `InsightMessage` type and no `l10n/insight-messages.json` exist) would replace the Swift per-language rendering.
- [Phase 31]: Changes the iOS `ReportPDFRenderer` — the v1.1 "PDF path byte-identical" guard must be re-baselined per locale, and the deferred host-flaky `ReportFlowUITests` PDF re-run must happen AFTER Phase 31 on a clean host.
- [Phases 29/31]: JVM (JDK CLDR) and device (ICU) date output differ — JVM tests assert locale selection/structure, not exact cross-runtime strings.
- [PORT-01]: Outdated premise — iOS has an encrypted backup and restore in the Android file format since commit `644f8c9` (issue #31; `Sources/EndoApp/Persistence/Backup/`, `Tests/EndoAppTests/BackupTests.swift` opens the Android golden file). PORT-01 needs re-wording to include the iOS side; cross-language import is still untested on both platforms.
- [Phase 33]: Binding legal language for consent + privacy policy (all equal vs German vs English) needs legal counsel. More pressing since 1.1.0: the German consent, privacy policy and disclaimer shipped as an unreviewed draft (issue #57).
- [v2.1 release]: Named native-speaker + legal review per language is human-gated — no test or document may mark it done.
- [v1.0 carried]: App Store 5.1.3(ii) private-CloudKit-health-storage reviewer interpretation — no longer a go/no-go: three versions passed App Review and the app is live.
- [Android distribution]: each release APK is signed with a new key, so a sideload update cannot install over the previous one (issue #55).
- [CloudKit]: any SwiftData model change needs the schema re-initialised in Development and deployed to Production before release (`Sources/EndoApp/Persistence/CloudKitSchemaInitializer.swift`); several review fixes touch the models (issues #35, #36, #41).

## Deferred Items

Items carried forward from previous milestone closes (release/device/human-gated). Status re-checked 2026-12-19; "unverified" means the repo holds no evidence either way.

| Category | Item | Status | Deferred At | Milestone |
|----------|------|--------|-------------|-----------|
| iOS release setup | Set `DEVELOPMENT_TEAM`, deploy CloudKit schema Development→Production, finalize bundle id (04-HUMAN-UAT Part A) | Done — team and bundle id `app.openendo.ios` are set in `project.yml`, and the app is live on the App Store. The CloudKit Production deployment happened in the CloudKit console and is unverified from the repo (the tool for it is `CloudKitSchemaInitializer.swift`). It has to be repeated after every model change. | 04-03 | v1.0 |
| iOS device-UAT | DATA-02/03/04 multi-device sync on ≥2 iCloud devices (04-HUMAN-UAT Part B) + P-1 sign-out acknowledgement | Unverified — no record of a two-device run in the repo. Still open. | 04-03 | v1.0 |
| iOS review | Paste the 5.1.3(ii) review note into App Store Connect | Overtaken — the app passed App Review for 1.0.0, 1.0.1 and 1.1.0. Whether the note was pasted is unverified. | 04-03 | v1.0 |
| iOS device checks | v1.0/v1.1 on-device feel/legibility/VoiceOver checks + host-flaky `ReportFlowUITests` re-run | Unverified — released without a recorded device pass. Open accessibility and PDF findings are issues #43 and #48; four UI tests failed on `main` at 1.1.0 (see `261212-deu` summary). | v1.1 close | v1.1 |
| Android release | Play org account + D-U-N-S, hosted privacy-policy URL, app-identity placeholders, Console forms, pre-launch report on Android 13-/14+ devices (`docs/release/RELEASE-CHECKLIST.md`) | Partly done. App identity is final in code (`app.openendo.android`, label "OpenEndo", 1.1.0/110). The hosted policy URL `https://hansur94.github.io/endo-app/privacy` is set in `PrivacyPolicyText.PRIVACY_POLICY_URL` by branch `fix/docs-site-planning` (a placeholder before that). Still pending user: org account + D-U-N-S, release signing (issues #53, #55), Console forms, pre-launch report. Android is not on Google Play. | v2.0 close | v2.0 |
| German legal review | Review of the nine German legal catalog entries (consent, privacy policy, disclaimer) by a qualified person | Pending human (issue #57); shipped unreviewed in 1.1.0 | 261212-deu | v2.1 |

## Quick Tasks Completed

| ID | Task | Status | Date |
|----|------|--------|------|
| 260610-sng | Wire the "Bloom" app icon into the iOS app | complete ✓ | 2026-06-10 |
| 260615-erj | Accessible human-silhouette body map on iOS (commit `b535f6c`) | complete ✓ (verified) | 2026-06-15 |
| 260708-u6d | Android port plan doc (`.planning/research/ANDROID-PORT-PLAN.md`) | complete ✓ | 2026-07-08 |
| 261211-myi | Dark-mode support: adaptive Bloom palette (light unchanged) | complete ✓ (verified in Simulator) | 2026-12-11 |
| 261212-dar | User-feedback round: climbing, completed days + streaks, finer body map, feelings, affirmations, companions | complete ✓ (verified in Simulator) | 2026-12-12 |
| 261212-spo | Thirteen more sports on iOS and Android, chip picker, own types for Health imports | complete ✓ (verified in Simulator) | 2026-12-12 |
| 261212-deu | German on iOS: string catalog, German insight sentences and honesty gate, catalog tests (legal texts are a draft) | complete ✓ (verified in Simulator) | 2026-12-12 |
| 261212-cmp | The seven companions that were waiting (squirrel, pig, donkey, otter, alpaca, capybara, unicorn), drawn by hand; 24 in the app | complete ✓ (verified in Simulator) | 2026-12-12 |
| 261212-rel | Release 1.1.0 (iOS 104, Android 110), homepage section "New in 1.1", what's-new store copy, privacy parity check fixed | complete ✓ (App Store upload not part of it) | 2026-12-12 |
| 261219-doc | Docs and site: honest Android copy, one hosted privacy policy for both apps, static German page, changelog and roadmap pages, German legal review pack, this planning refresh (issues #56, #57, #59, policy URL of #53) | complete ✓ (legal review itself is open; Jekyll pages not rendered locally) | 2026-12-19 |
| 261224-emu | Test emulator starts on the Mac mini with little free disk (PR 83) | complete ✓ | 2026-12-24 |
| 261224-and | Android leftovers of #51: Home as on iOS, the word for bleeding, plurals (PR 84) | complete ✓ (not seen on a device) | 2026-12-24 |
| 261224-ins | Insights leftovers of #27 and #30: dependent days, weekends, clots card (PR 85) | complete ✓ | 2026-12-24 |
| 261224-iui | iOS leftovers of #43, #46, #49: widget, reminder action, large text, iPad (PR 86) | complete ✓ (not run on a device) | 2026-12-24 |

## Session Continuity

Last session: 2026-12-19
Stopped at: Planning record refreshed (issue #59); review findings in work on six `fix/*` branches
Resume file: None

## Operator Next Steps

- Review the six `fix/*` pull requests for issues #26–#59.
- Confirm or change the v2.1 re-plan proposed in ROADMAP.md (German on Android first, then the message contract, then French and Spanish; in-app picker as an open decision).
- Arrange the German legal review (issue #57).
- Decide about Google Play: organisation account + D-U-N-S and a stable signing key (issues #53, #55).
- After any merged SwiftData model change: re-run the CloudKit schema initialiser and deploy the schema to Production before the next App Store release.

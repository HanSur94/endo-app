# Requirements: Endo-App

**Defined:** 2026-10-31
**Core Value:** Turn everyday self-tracking into understanding — correlations, cycle/trend patterns, flare warnings, and personalized recommendations that help people with endometriosis make sense of their condition.

## v2.1 Requirements — Multilingual

Languages: English (source), German, French, Spanish. Platforms: Android (`android/`) and iOS. Research: [research/SUMMARY.md](research/SUMMARY.md).

**State as of 2026-12-19.** German shipped on iOS in 1.1.0 through quick task `261212-deu` (String Catalog, language follows the device, no in-app picker). Android is English only (no `values-de`, no `strings.xml` catalog). French and Spanish have not started on either platform (only the claims policies and the glossary from phase 26 exist). A box stays unchecked unless the requirement is met in full; "Partly met" lines below name what exists and the evidence. See the status table under Traceability.

### Language selection

- [ ] **LANG-01**: User can pick the app language (System default / English / Deutsch / Français / Español, shown as endonyms) in Settings on Android
  - _Status 2026-12-19:_ Not met. Android has no language setting and no translated resources (`android/app/src/main/res/` holds only `values/`).
- [ ] **LANG-02**: User can pick the app language in Settings on iOS (in-app override; fallback to a Settings deep-link only if the Phase-30 spike fails — then this requirement is re-worded)
  - _Status 2026-12-19:_ Not met as worded. iOS has no in-app picker; the app follows the device language or the per-app language in iOS Settings (`261212-deu`, "Deviations"). The Phase-30 spike never ran. Open decision: build the picker, or re-word this requirement to the system setting.
- [ ] **LANG-03**: On first launch the app follows the system language (base language, e.g. de-AT → German) and falls back to English for unsupported languages
  - _Status 2026-12-19:_ Partly met — iOS, German only: the app is German when the device or per-app language is German and English otherwise (`Sources/EndoApp/Resources/Localizable.xcstrings`, `261212-deu`). Android: not met.
- [ ] **LANG-04**: Switching language applies immediately without an app restart and without losing an in-progress check-in, day-editor or body-map entry
  - _Status 2026-12-19:_ Not met. There is no in-app switch on either platform. A language change in iOS Settings relaunches the app (platform behaviour; draft survival unverified).
- [ ] **LANG-05**: The chosen language survives app restarts and device reboots on Android 8–16 and iOS 18+
  - _Status 2026-12-19:_ Partly met — iOS only, by construction: the language is the system setting, so nothing is stored by the app. Android: not met.
- [ ] **LANG-06**: On Android 13+ the app appears under system Settings → App languages, and that setting and the in-app picker always show the same choice
  - _Status 2026-12-19:_ Not met (no `localeConfig`, no `LocaleManager` use in `android/app/src/main`).

### Claims safety & glossary

- [x] **SAFE-01**: Every German, French and Spanish string the app can show is checked against a curated forbidden list for that language (diagnostic, causal, imperative, alarmist, gendered terms), and the build fails on a hit
- [x] **SAFE-02**: Each language's check has an allow-list for harmless words that contain a forbidden substring (e.g. "Behandlungsteam", "entraînement"), and seeded bad sentences per language must make the check fail (red-capable)
- [x] **SAFE-03**: One shared glossary defines the approved term per concept in all 4 languages (incl. register: DE "du", FR "vous", ES "tú"), and both platforms' tests fail when a translation uses a banned variant
- [x] **SAFE-04**: The existing English claims audit, HonestyGate and drift guards keep passing unchanged

### Insight sentences

- [ ] **INSL-01**: User sees every insight sentence (trends, correlations, recommendations, flare hint, cycle phase) in the chosen language, with correct grammar, gender and plurals
  - _Status 2026-12-19:_ Partly met — iOS, German only: `EndoInsights/Sources/EndoInsights/InsightLanguage.swift` and the engines write German; tested by `EndoInsights/Tests/EndoInsightsTests/GermanCopyTests.swift` and `Tests/EndoAppTests/L10nCatalogTests.swift`. Android and French/Spanish: not met.
- [ ] **INSL-02**: Insight results are identical in every language — only wording changes, never which insights appear, their numbers, or their confidence
  - _Status 2026-12-19:_ Partly met — iOS, English vs German: `GermanCopyTests` asserts German changes wording only, never which insights survive. Not by the planned route (no language-neutral message contract; the engine takes a language). Android: trivially English only.
- [ ] **INSL-03**: After switching language, previously computed insights show in the new language without logging new data
  - _Status 2026-12-19:_ Partly met — iOS: stored insights carry their language and are rebuilt after a language change (`Sources/EndoApp/Features/Insights/InsightFingerprint.swift`; test `fingerprint_changesWithTheLanguage_andEnglishIsUnchanged`). This is a recompute, not the re-render the roadmap planned. Android: not applicable yet.
- [ ] **INSL-04**: Insight sentences for the same data are word-for-word identical on Android and iOS in each language
  - _Status 2026-12-19:_ Not met. The Kotlin engine is English only, so there is no German to compare; English parity is the existing parity suite.

### UI translation

- [ ] **TRNS-01**: User sees every screen of the Android app (onboarding, consent, log, check-in, day editor, body map, insights, explore, report, export/import, settings, Health Connect) in the chosen language
  - _Status 2026-12-19:_ Not met. Android copy is still in Kotlin objects, English only (issue #52).
- [ ] **TRNS-02**: User sees every screen of the iOS app in the chosen language, including the Apple Health permission rationale texts
  - _Status 2026-12-19:_ Partly met — German only: every catalog key has German (`Localizable.xcstrings`; the two Apple Health permission texts in `InfoPlist.xcstrings`). French and Spanish: not met.
- [ ] **TRNS-03**: No screen shows a leftover English string in DE/FR/ES — a missing translation fails the build instead of falling back silently
  - _Status 2026-12-19:_ Partly met — iOS German: `L10nCatalogTests.everyKey_hasGerman_andNothingIsPending` fails the tests on a missing or stale German entry, and `scripts/l10n-sync.sh` checks extracted strings against the catalog. Android, French, Spanish: not met.
- [ ] **TRNS-04**: German, French and Spanish text fits every screen (chips, tabs, cards, buttons) at default and largest font size without clipping
  - _Status 2026-12-19:_ Unverified. `261212-deu` records a Simulator pass in German at default size with one truncation fixed; no largest-font-size pass and no screenshot test are recorded.
- [ ] **TRNS-05**: Reminder notifications (title, text, channel name) appear in the currently chosen language, including after a language change
  - _Status 2026-12-19:_ Not met as worded. iOS: reminder text is localised but keeps the language it was scheduled in until it is rescheduled (`261212-deu`, "Known limits"). Android: English only.

### Formats & report

- [ ] **FMT-01**: Dates, numbers and decimals display in the chosen language's format, with week start and 12/24-hour time following the device region
  - _Status 2026-12-19:_ Partly met — iOS: decimals follow the language in the app, the insight sentences and the PDF (`261212-deu`, "Numbers"); dates use system formatters. Week start and 12/24-hour behaviour against the device region: unverified. Android: not met.
- [ ] **FMT-02**: User gets the PDF doctor report in the app language, with the "self-tracked, not diagnostic" notice fully visible in every language
  - _Status 2026-12-19:_ Partly met — iOS, German: the PDF is in the app language (`261212-deu` Simulator check). The worst-case "notice fully visible" test does not exist, and the PDF chart placement defect is open (issue #48). Android: English only.
- [ ] **FMT-03**: User can choose a separate report language in the report builder (e.g. app in German, report in English)
  - _Status 2026-12-19:_ Not met (no report-language choice on either platform).
- [ ] **FMT-04**: Free text the user typed (notes, medication names) appears verbatim in every language and in the report, never translated
  - _Status 2026-12-19:_ Unverified. Nothing translates user text by design; no test pins it per language.

### Data portability

- [ ] **PORT-01**: An encrypted export made in one language imports unchanged on a device set to another language; the export file contains no translated text and stays language- and platform-neutral (written 2026-10-31, when iOS had no export/import; see the status line)
  - _Status 2026-12-19:_ Partly met, and the wording is outdated: iOS has an encrypted backup and restore in the Android file format since commit `644f8c9` (issue #31; `Sources/EndoApp/Persistence/Backup/`). `Tests/EndoAppTests/BackupTests.swift` opens the committed Android golden file on iOS. Import under a different app language is untested on both platforms. Needs re-wording to include iOS.

### Legal & store

- [ ] **LEGL-01**: Consent screen and privacy policy are available in all 4 languages, and the app records which consent text version and language the user accepted
  - _Status 2026-12-19:_ Partly met — iOS, German: consent screen and privacy policy exist in German as an **unreviewed draft** (nine catalog entries marked "Legal text: have it reviewed", issue #57). The app does not record which consent text version or language was accepted (no such field found in `Sources/` or `android/app/src/main`). Android, French, Spanish: not met.
- [ ] **LEGL-02**: Play Store and App Store listings (title, descriptions, keywords, release notes) exist in all 4 languages and pass the same per-language claims check
  - _Status 2026-12-19:_ Partly met — App Store copy exists in English and German (`docs/store/app-store-copy.md`); Play copy exists in English only (`android/.../content/StoreListingCopy.kt`, audited by `CopyAuditTest`). No per-language claims test covers the German App Store copy (unverified by test). French, Spanish: not met.
- [ ] **LEGL-03**: The release checklist requires a named native-speaker review and a legal review per language before release; no test or doc marks this done automatically
  - _Status 2026-12-19:_ Not met. `docs/release/RELEASE-CHECKLIST.md` has no per-language reviewer items. A review pack for the German legal texts is prepared on branch `fix/docs-site-planning` (issue #57); the review itself is a human step and is open.

## Future Requirements

- Localized store screenshots per language
- Clinician terms in parentheses in the PDF report (e.g. "Schmerzen beim Sex (Dyspareunie)")
- More languages (Italian, Portuguese, Dutch, Polish) and regional variants (de-CH, es-419, fr-CA)
- Right-to-left languages
- Removing the legacy English `headline`/`detail` fields from the insight engines once all surfaces render from messages

## Out of Scope

| Feature | Reason |
|---------|--------|
| Runtime / machine / cloud translation | Breaks the no-INTERNET invariant and bypasses the claims audit |
| Translating user-entered notes | User's own words stay verbatim; translating them would also put them through a network service |
| Language-dependent insight logic | Same data must give the same insights in every language (honesty + parity) |
| Bundle swizzling / private API language hacks on iOS | Fragile, App Review risk |
| Forced language selection on first launch | Friction; system language is the right default |
| Literal translation of the English forbidden list | Produces both misses and false positives; lists are curated per language |

## Open Decisions

- **Binding legal language** for privacy policy and consent (all equal vs German vs English) — needs legal advice; decided in Phase 33. Since 1.1.0 the German texts are in users' hands as an unreviewed draft, so this should not wait for Phase 33 (issue #57).
- **iOS in-app override vs Settings deep-link** — was to be decided by the Phase-30 spike (see LANG-02). The spike did not run; 1.1.0 shipped with the language following iOS (device or per-app setting). Decide: keep that and re-word LANG-02/LANG-04, or build the picker.
- **PORT-01 wording** — include the iOS backup/restore (issue #31) or keep it Android-only.

## Traceability

| Requirement | Phase | Status |
|-------------|-------|--------|
| LANG-01 | Phase 28 | Not met |
| LANG-02 | Phase 30 | Not met as worded — decision needed (system setting shipped instead of a picker) |
| LANG-03 | Phase 30 | Partly met (iOS German, `261212-deu`) |
| LANG-04 | Phase 30 | Not met |
| LANG-05 | Phase 30 | Partly met (iOS, system setting) |
| LANG-06 | Phase 28 | Not met |
| SAFE-01 | Phase 26 | Complete on both platforms (Android 26-02/03, iOS 26-04/05) |
| SAFE-02 | Phase 26 | Complete on both platforms (Android 26-02/03, iOS 26-04/05) |
| SAFE-03 | Phase 26 | Complete on both platforms (Android 26-02/03, iOS 26-04/05) |
| SAFE-04 | Phase 26 | Complete on both platforms (Android 26-02/03, iOS 26-04/05) |
| INSL-01 | Phase 32 | Partly met (iOS German, `261212-deu`) |
| INSL-02 | Phase 27 | Partly met (iOS EN/DE, `GermanCopyTests`; other route than planned) |
| INSL-03 | Phase 27 | Partly met (iOS, rebuild on language change) |
| INSL-04 | Phase 32 | Not met |
| TRNS-01 | Phase 29 | Not met (issue #52) |
| TRNS-02 | Phase 30 | Partly met (German complete; FR/ES not started) |
| TRNS-03 | Phase 32 | Partly met (iOS German, `L10nCatalogTests`) |
| TRNS-04 | Phase 32 | Unverified |
| TRNS-05 | Phase 30 | Not met as worded (iOS reminders keep the old language until rescheduled) |
| FMT-01 | Phase 31 | Partly met (iOS decimals; region rules unverified) |
| FMT-02 | Phase 31 | Partly met (iOS German PDF; no worst-case test; issue #48) |
| FMT-03 | Phase 31 | Not met |
| FMT-04 | Phase 31 | Unverified |
| PORT-01 | Phase 29 | Partly met — re-word (iOS backup exists since `644f8c9`) |
| LEGL-01 | Phase 33 | Partly met (iOS German draft, unreviewed — issue #57; no consent version/language record) |
| LEGL-02 | Phase 33 | Partly met (App Store EN+DE copy; Play EN only) |
| LEGL-03 | Phase 33 | Not met (review pack prepared, review open — issue #57) |

**Coverage:**
- v2.1 requirements: 27 total
- Mapped to phases: 27 ✓
- Unmapped: 0
- Status 2026-12-19: 4 complete (SAFE-01..04), 12 partly met, 9 not met (two of them "not met as worded"), 2 unverified. Every "partly met" is the iOS-German slice delivered by quick task `261212-deu` or the iOS backup from issue #31; none of them closes a requirement, because each requirement also names Android and/or French and Spanish.

**Traceability notes:**
- **Cross-platform ownership:** LANG-03, LANG-04, LANG-05 and TRNS-05 cover both platforms. Phase 28 builds the Android half and Phase 30 (owner) builds the iOS half. They close on Phase 30 completion, which must confirm the Android half already passed Phase 28 verification. If Phase 30 ever completes before Phase 28 verifies, re-open them.
- **PORT-01:** re-worded 2026-10-31 — iOS has no encrypted export/import, so the requirement covers Android cross-language import plus format neutrality (checked against the committed golden fixture). An iOS importer is out of scope.
- **LANG-02 / LANG-04:** if the Phase 30 spike adopts the Settings deep-link fallback, LANG-02 and the iOS clause of LANG-04 are re-worded in Phase 30.

---
*Requirements defined: 2026-10-31*
*Last updated: 2026-12-19 — status per requirement after the 1.0.0, 1.0.1 and 1.1.0 releases and quick task 261212-deu (issue #59). Previous: 2026-10-31 after v2.1 roadmap creation (traceability filled, 27/27 mapped)*

---
phase: quick-261219-ids
plan: 1
status: complete
subsystem: ios-persistence
tags: [schema, cloudkit, day-keys, health-import, consent, no-cycle-mode, refactor]
key-files:
  created:
    - Sources/EndoApp/Persistence/SchemaV7.swift
    - Sources/EndoApp/Persistence/Frozen/DoNotEdit.swift
    - Sources/EndoApp/Persistence/LocalStore.swift
    - Sources/EndoApp/Persistence/DayForm.swift
    - Sources/EndoApp/Persistence/Models+Day.swift
    - Sources/EndoApp/Domain/DayKey.swift
    - Sources/EndoApp/Health/HealthDayAggregation.swift
    - Sources/EndoApp/App/SyncConsent.swift
    - Sources/EndoApp/App/LaunchOptions.swift
    - Sources/EndoApp/App/UITestSeeds.swift
    - Sources/EndoApp/Features/Settings/NoCycleSection.swift
    - Tests/EndoAppTests/Fixtures/shipped-1.1.0-v6.store
  modified:
    - Sources/EndoApp/Persistence/Repository.swift
    - Sources/EndoApp/Persistence/MigrationPlan.swift
    - Sources/EndoApp/Health/HealthImportService.swift
    - Sources/EndoApp/App/AppDependencies.swift
    - Sources/EndoApp/App/EndoAppApp.swift
    - Sources/EndoApp/Features/Insights/InsightsCoordinator.swift
---

# Quick 261219-ids Summary: iOS data and sync

Issues #50, #35, #36, #41, #40, #34 and the app side of #28 (with the medication names of #30), on
`fix/ios-data-sync`. The insights branch (`fix/insights-engine`) is merged in, so the app calls the
new engine API.

## What changed

- **Schema V7 (#35, #36).** The models that shipped are frozen in `Persistence/Frozen`; the live models
  are `SchemaV7`'s own classes (`CurrentSchema`). V7 adds one optional field, `dayKey`, to six models.
  V6 -> V7 is lightweight. A store written by the 1.1.0 definitions is opened in the tests.
- **Day keys (#36).** A logged day is `yyyy-MM-dd`, written next to the old date on every save and
  backfilled for old rows. Lookups, buckets, duplicate folding, CSV and backup use the key.
- **Local store (#41).** `OpenEndoLocal.store` (never synced) holds the insight cache and the imported
  Health days. The synced rows 1.1.0 left are deleted once.
- **Health import (#40).** One row per day and domain, sleep merged across sources and counted for the
  wake-up day, affected days only, anchor kept on errors, refresh at launch and on return (15 minutes).
- **Consent (#34).** The store is mirrored to iCloud only while consent is given.
- **No-cycle periods (#28).** Derived from the existing `TreatmentState` history; passed to the engine
  as periods; Settings can move the current start and remove earlier periods.
- **Refactor (#50).** Debug-only seeds and launch arguments, split composition root and repository,
  one day form for the check-in and the day editor.

## CloudKit schema to deploy before release

New field `CD_dayKey` (String) on `CD_DayEntry`, `CD_BleedingEvent`, `CD_SymptomReading`,
`CD_PainPoint`, `CD_FactorReading`, `CD_TreatmentState`. No new record type. `CD_CachedInsight` and
`CD_ImportedSample` are no longer written; they must stay in the schema while 1.1.0 is in use.

## Not verified here

CloudKit behaviour (the migration under mirroring, the reopen on consent change, the upload after
"withdraw and erase") and HealthKit on a device cannot be exercised in the Simulator.

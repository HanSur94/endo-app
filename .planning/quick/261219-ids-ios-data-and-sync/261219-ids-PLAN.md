---
phase: quick-261219-ids
plan: 1
type: quick
---

# Quick 261219-ids: iOS data and sync

Issues #50, #35, #36, #41, #40, #34 and the app side of #28 from the December 2026 code review, in one
branch (`fix/ios-data-sync`), because they all change the same persistence layer.

## Constraint above all others

People who use 1.1.0 from the App Store keep their data and their iCloud sync. Every schema step is
additive and lightweight, CloudKit record type names do not change, and a test opens a store that the
1.1.0 model definitions wrote.

## What is done

1. **#50 refactor first.** UI-test seeds and `-uitest-*` launch arguments are Debug-only. `AppDependencies`
   and `Repository` are split into focused files. The check-in and the day editor share one day form.
2. **#35 frozen schema history.** The model classes that shipped stay untouched in `Persistence/Frozen`;
   the live models are `SchemaV7`'s own classes; `CurrentSchema` names the live schema.
3. **#36 day keys.** An optional `dayKey` (`yyyy-MM-dd`) next to the existing date on every day-scoped
   model, written on every save, backfilled at launch, used for every lookup and bucket.
4. **#41 local store.** The insight cache and the imported Health data move to a second store that is
   never synced; the rows 1.1.0 left in the synced store are deleted once.
5. **#40 Health import.** One row per day and domain, sleep merged across sources and counted for the
   wake-up day, only affected days re-read, anchor kept on errors, refresh at launch and on return.
6. **#34 consent and sync.** The store is mirrored to iCloud only while consent is given.
7. **#28 app side.** No-cycle mode is a period of time derived from the existing `TreatmentState`
   history; Settings can move the start of the current period and remove earlier ones.

## Not in scope

`EndoInsights/`, `android/`, workflows, and the screens of the iOS UI stream. The engine side of #28 is
the insights stream's; this branch feeds it per-day flags until that branch can be merged.

## Done when

- App unit tests and the `EndoInsights` package tests pass.
- `scripts/l10n-sync.sh` leaves the catalog unchanged and `scripts/sync-privacy.sh --check` passes.
- The pull request lists every CloudKit schema change that has to be deployed.

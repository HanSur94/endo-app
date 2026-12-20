# Shared golden vectors for the insights engines

These files hold the two insights engines to one behaviour (GitHub issue #54):

- Swift: `EndoInsights/` (the reference; it writes the vectors)
- Kotlin: `android/insights/` (reads the same files and has to produce the same insights)

All data here is synthetic demo data from a seeded generator. No real person's entries.

## Files

Each scenario is a pair:

| File | Content |
|------|---------|
| `<name>.input.json` | `today` (`yyyy-MM-dd`), `dismissed` signal keys, `days` (one object per logged day), and an optional `context` (`suppression` periods with inclusive `start` / optional `end`, `medicationNames` by lower-case UUID) |
| `<name>.expected.json` | The insights the engine returns, in order, in English: `id`, `kind`, `window`, `signalKey`, `headline`, `detail`, `confidence` (`none`/`low`/`medium`/`high`), `sampleSize`, `isInsufficiencyNotice`, and a summary of the chart `points` (`count`, `first`, `last`, `sum` with six decimals) |

In a day object, a key with its default value is left out: no `flow` means no bleeding logged, no
`severity` means logged without a severity, no `suppressed` means `false`, and so on. Enum values are the
raw values both engines share (`SnapshotEnums.swift` / `SnapshotEnums.kt`). Every run uses a Gregorian
UTC calendar.

## Scenarios

| Name | What it holds |
|------|---------------|
| `natural-cycle-rich` | 200 days with regular cycles and several real associations |
| `first-three-weeks` | 18 days of sparse logging: early overview cards, no tested finding |
| `rising-week` | A steady history and a clearly higher last week (flare card) |
| `next-day-food` | A symptom that is higher the day after a food tag, not on the day itself (lag) |
| `medication-regions-sleep` | Medications first logged mid-history, pain regions, sleep hours and activity minutes; medication names in the run context |
| `all-days-suppressed-flag` | Every day carries the per-day suppressed flag (how the apps call the engine today) |
| `suppression-period-in-history` | Natural cycles, a suppression period passed in the run context, natural cycles again |
| `suppressed-now-after-natural-cycles` | Natural cycles, then an open-ended suppression period |

Each input file carries a longer `description`.

## Who reads them

- `EndoInsights/Tests/EndoInsightsTests/GoldenVectorTests.swift`
- `android/insights/src/test/kotlin/com/endoapp/insights/GoldenVectorTests.kt`

Both compare every field of every insight, in order.

## Changing engine behaviour

1. Change the Swift engine and the Kotlin engine.
2. Regenerate from the Swift side:
   `cd EndoInsights && ENDO_WRITE_GOLDEN=1 swift test --filter Golden`
3. Read the diff of the `*.expected.json` files. Every changed line is a change a user would see.
4. Run both suites: `cd EndoInsights && swift test` and `cd android && ./gradlew :insights:test`.

The inputs come from `EndoInsights/Tests/EndoInsightsTests/GoldenScenarios.swift`. A test fails when a
committed input and the generator disagree, so add or change a scenario there and regenerate.

## The special-function goldens

`android/insights/src/test/resources/stats-goldens.json` pins the hand-written Kotlin `lgamma`, `erf`
and normal CDF against Apple's libm. Its generator is
`EndoInsights/Tests/EndoInsightsTests/StatsGoldensGeneratorTests.swift`: the same
`ENDO_WRITE_GOLDEN=1 swift test --filter Golden` run rewrites it, and a normal `swift test` fails when
the committed file no longer matches what libm returns.

## Continuous integration

A change under `EndoInsights/**` has to run the Android workflow as well as the iOS one, because the
Kotlin suite reads these files.

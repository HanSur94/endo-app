# Shared golden vectors for the insights engines

These files hold the two insights engines to one behaviour (GitHub issue #54):

- Swift: `EndoInsights/` (the reference; it writes the vectors)
- Kotlin: `android/insights/` (reads the same files and has to produce the same insights)

All data here is synthetic demo data from a seeded generator. No real person's entries.

## Files

Each scenario is three files:

| File | Content |
|------|---------|
| `<name>.input.json` | `today` (`yyyy-MM-dd`), `dismissed` signal keys, `days` (one object per logged day), and an optional `context` (`suppression` periods with inclusive `start` / optional `end`, `medicationNames` by lower-case UUID) |
| `<name>.expected.json` | The insights the engine returns, in order, in English: `id`, `kind`, `window`, `signalKey`, `headline`, `detail`, `confidence` (`none`/`low`/`medium`/`high`), `sampleSize`, `isInsufficiencyNotice`, and a summary of the chart `points` (`count`, `first`, `last`, `sum` with six decimals) |
| `<name>.expected.de.json` | The same run in German (`InsightLanguage.de`), in the same shape. Only `headline` and `detail` differ from the English file: the ids, signal keys, order, confidence, sample sizes and points are the same. Numbers are written with a decimal comma, a logged factor is named in quotes („Milchprodukte“) |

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
| `logged-more-often-and-two-days-later` | Something logged more often, less often or never on the days of a factor; a symptom that is higher two days after a food tag; a symptom by activity minutes |
| `recurring-harder-stretches` | 400 days with a harder stretch every 110 days and one in progress: the flare card with its look back at earlier occasions and a recently logged factor |
| `early-food-pattern` | 22 days: too few for a tested finding, enough for an early pattern |
| `logged-again-after-a-gap` | Five logged days with a gap: the notices that say there is not enough data yet |
| `weekends-and-slow-changes` | Alcohol and headache that share the weekend, dairy and fatigue that share stretches of weeks (both must NOT be findings), next to a real caffeine pattern that is one |
| `clots-since-suppression-ended` | Clots before, during and after a suppression period: the clots card counts the bleeding days since it ended |

`logged-more-often-and-two-days-later` to `logged-again-after-a-gap` were added together with the German files. They hold sentence kinds that the first eight
histories do not produce; a sentence that no history produces is compared by no golden test.

Each input file carries a longer `description`.

## Who reads them

- `EndoInsights/Tests/EndoInsightsTests/GoldenVectorTests.swift`
- `android/insights/src/test/kotlin/com/endoapp/insights/GoldenVectorTests.kt`

Both run every scenario once in English and once in German and compare every field of every insight, in
order, with the file of that language. So the German wording of the Kotlin engine has to equal the Swift
engine's byte for byte, and the same insights have to pass the German claims check on both sides (Swift:
`GermanForbiddenTerms`; Kotlin: the shared `l10n/claims-policy.de.json`). Both suites also check that a
German file differs from its English file in `headline` and `detail` only.

The histories do not name every body region, activity or food tag. The per-case label tables
(symptom, region, food, activity, phase and window names) are compared separately, in both languages, by
`android/insights/src/test/kotlin/com/endoapp/insights/GermanLabelDriftTests.kt`, which reads them from
the Swift source.

## Changing engine behaviour

1. Change the Swift engine and the Kotlin engine.
2. Regenerate from the Swift side:
   `cd EndoInsights && ENDO_WRITE_GOLDEN=1 swift test --filter Golden`
3. Read the diff of the `*.expected.json` and `*.expected.de.json` files. Every changed line is a change a
   user would see. A change of wording in one language must leave the files of the other language
   byte-identical.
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

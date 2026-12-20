# Contributing to OpenEndo

Bug reports, wording fixes, accessibility findings and platform-specific fixes are all welcome.
Please open an issue first for anything larger than a small fix — this is a one-person project and
an uncoordinated big PR is likely to be rewritten.

## The one hard rule

User-facing copy is audited by tests. Strings may not:

- claim a diagnosis, treatment, cure, or prediction presented as fact,
- use alarmist language ("danger", "warning: you will…"),
- assume gender in default copy.

The audits live in `Tests/EndoAppTests` (`ClaimsPolicy`, `Terminology`, copy-audit suites) and are
run in CI. If you add copy, add it to the auditable string lists. PRs that break the audit do not merge.

## Build and test

```bash
# iOS (the .xcodeproj is generated, never committed)
brew install xcodegen
xcodegen generate
# Use any iPhone simulator you have: list them with `xcrun simctl list devices available`
SIM="$(xcrun simctl list devices available | sed -n 's/^ *\(iPhone[^(]*\) (.*/\1/p' | head -1 | sed 's/ *$//')"
xcodebuild test -scheme EndoApp -destination "platform=iOS Simulator,name=$SIM" \
  CODE_SIGNING_ALLOWED=NO -skip-testing:EndoAppUITests

# Insights engine on its own (fast, no simulator)
swift test --package-path EndoInsights

# Android
cd android && ./gradlew :insights:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
```

The UI suites are slow. CI runs them every night and before a release; run them locally when you change
navigation or a screen's structure (drop `-skip-testing:EndoAppUITests`).

## Two engines, one behaviour

The insights engine exists twice: Swift in `EndoInsights/` and Kotlin in `android/insights/`. A change to
one must be mirrored in the other in the same pull request; `android/insights/PARITY.md` is the ledger, and
the Android workflow also runs when `EndoInsights/` changes.

## Translations

Read `l10n/README.md` before adding or changing translated text. In short:

- iOS strings live in `Sources/EndoApp/Resources/Localizable.xcstrings`; every new string needs English and
  German. `scripts/l10n-sync.sh` adds new keys to the catalog and marks unused ones; `L10nCatalogTests`
  fails until every key is translated.
- `l10n/claims-policy.<lang>.json` holds the terms a translation may not use and `l10n/glossary.json` the
  agreed vocabulary. Both platforms test against them, so a new language starts there.
- The privacy policy shown in the app is the source of `docs/privacy.md`: run `scripts/sync-privacy.sh`
  after editing it.

## Changelog

Add a line under "Unreleased" in `CHANGELOG.md` for anything a user would notice.

## Commits

`type(scope): summary`, types used here: `feat`, `fix`, `test`, `style`, `docs`, `refactor`, `chore`.
One logical change per commit. No generated files: `*.xcodeproj`, `build/`, `DerivedData`.

## Data handling

Never commit real health data, screenshots of real records, keystores, or credentials. Test
fixtures must be synthetic.

## Security

See [SECURITY.md](SECURITY.md) — do not open a public issue for anything touching health data.

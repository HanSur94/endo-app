## What and why

<!-- One or two sentences. Link the issue: "Closes #123" only if this fully resolves it. -->

## How it was checked

<!-- Commands you ran and their result, e.g. the iOS unit tests, `swift test` in EndoInsights,
     `./gradlew :insights:test :app:testDebugUnitTest :app:lintDebug` in android/. Say what you could not run. -->

## Checklist

- [ ] New or changed user-facing text passes the copy audits (no diagnosis, treatment or prediction claims)
- [ ] iOS strings have English and German entries; `scripts/l10n-sync.sh` is green
- [ ] Insights changes are mirrored in both engines (`EndoInsights/` and `android/insights/`)
- [ ] Fixtures, screenshots and logs contain synthetic data only
- [ ] Schema changes come with a migration test and a note on CloudKit deployment
- [ ] `CHANGELOG.md` has an entry under "Unreleased" for anything a user would notice

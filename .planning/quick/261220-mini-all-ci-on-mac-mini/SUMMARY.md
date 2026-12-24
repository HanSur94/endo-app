# Summary: run all CI on the Mac mini

**Pull requests:** #78 (merged, Android JVM jobs + docs check), #80 (iOS, emulator lane, rest of release).

## Result on the mini (`MacMini-openendo-1`)

| Job | Result |
|---|---|
| iOS build + test (simulator, iPhone 18 Pro, iOS 27.3) | 862 tests: 861 passed, 1 skipped, 0 failed |
| Android `:app` JVM tests + lint + assemble | 624 tests: 623 passed, 1 skipped |
| Android `:insights` JVM tests | 346 passed |
| Android emulator lane (ARM image, API 34) | passed; the test count is not in the log (6 `@Test` in `androidTest`) |
| Docs generated pages check | passed |

## Also fixed

- The iOS upload step looked for `build/*.xcresult`, which no step wrote, so iOS runs never uploaded
  results. `xcodebuild` now writes `build/TestResults.xcresult`.
- `ManifestPermissionsTest` read the unit-test variant's merged manifest on macOS (in #78).

## Not verified

- `release.yml` was not run: it needs the Android signing secrets, which do not exist yet.
- No pull request from a fork has run, so the fallback to GitHub's machines is untested in practice.
- The nightly iOS UI suite has not run on the mini yet (first nightly run after merge).

## Mini setup done by hand (not in the repository)

Runner `~/actions-runner-openendo-1`, Xcode 27.3 copied from the development Mac (owner ran the three
`sudo` steps), iOS 27.3 simulator runtime, XcodeGen 2.49.1, caches and idle runner work folders cleared.

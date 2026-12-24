# OpenEndo

<p align="center">
  <img src="docs/assets/video/openendo-ios.gif" width="720" alt="Short clip of OpenEndo on iPhone: daily check-in, patterns over time, privacy">
</p>

<p align="center">
  <img src="docs/screenshots/02-home.png" width="220" alt="OpenEndo home screen">
  <img src="docs/screenshots/05-insights.png" width="220" alt="OpenEndo insights screen">
  <img src="docs/screenshots/09-explore-lanes.png" width="220" alt="OpenEndo explore screen">
</p>


**A free, privacy-first endometriosis symptom tracker for iPhone and iPad, with an early Android version.**
No account, no backend, no analytics. Your data stays on your device; on iPhone and iPad it can also
sync through your own private iCloud.

**[Download OpenEndo on the App Store](https://apps.apple.com/app/id6830289220)** (free, iPhone & iPad) · [Website](https://hansur94.github.io/endo-app/) · [Deutsch](https://hansur94.github.io/endo-app/de/) · [Changelog](https://hansur94.github.io/endo-app/changelog) · [Roadmap](https://hansur94.github.io/endo-app/roadmap)

Android is not on Google Play. An early version, behind the iOS app, is on the
[releases page](https://github.com/HanSur94/endo-app/releases) as an APK to install by hand.

[![ios](https://github.com/HanSur94/endo-app/actions/workflows/ios.yml/badge.svg)](https://github.com/HanSur94/endo-app/actions/workflows/ios.yml)
[![android](https://github.com/HanSur94/endo-app/actions/workflows/android.yml/badge.svg)](https://github.com/HanSur94/endo-app/actions/workflows/android.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![App Store](https://img.shields.io/itunes/v/6830289220?label=App%20Store&logo=apple)](https://apps.apple.com/app/id6830289220)

<img src="design/exports/AppIcon-1024.png" width="120" alt="OpenEndo app icon">

## What it is

Logging symptoms for years should tell you something. OpenEndo turns daily self-tracking into
charts you can actually read: trends, cycle-phase patterns, factor-vs-factor comparisons, and
descriptive insights that never pretend to diagnose anything.

Built by one person, free for everyone, open source. It is a **wellness self-tracking tool, not a
medical device** — it does not diagnose, treat, or replace medical advice.

## What it does

- **Fast daily check-in** — pain areas on a body map, severity, bleeding, fatigue, mood, GI/"endo belly",
  food tags, activity and sleep. Prefilled with yesterday's meds/sleep/activity, never with symptoms.
- **Cycle tracking** that tolerates irregular or hormonally suppressed cycles.
- **Apple Health / Health Connect import** (read-only, optional) so you don't log twice.
- **Insights** — trend charts with scrub-to-read, cycle-phase mapping, correlations, flare
  early warning, and a "possible association" card you can open into the days behind it.
- **Doctor-ready PDF** — a shareable summary with per-source labels and prominent
  "self-tracked, not diagnostic" framing. No silent upload; it goes through the system share sheet.
- **Private iCloud sync** across *your* devices (iOS only). There is no account because there is no server.
- **Completed days and companions** — a week strip and a month calendar of logged days, days in a row,
  and 24 illustrated companions that join as logged days add up. One that has joined stays.

**What the Android version does not have today:** iCloud or any other sync, and some newer iOS features
such as the app lock, CSV export and Shortcuts. Its health database is deliberately kept out of
Android backup and device transfer; the way to keep a copy or move to a new phone is the encrypted
export in Settings.

This describes the code on `main`. The Android APK of release 1.1.0 is older: it is in English only and has no
dark mode, companions, completed-days calendar or days in a row.

Hard rules the code enforces (and its tests audit): absence is never rendered as zero, no dual-axis
charts, no fitted lines or r-values, no alarmist or diagnostic copy.

## Privacy

Everything is stored on-device. On iOS, sync, if you enable it, goes only to your private CloudKit
database — a backend that only you can read. The Android version has no sync and no network
permission at all. There is no tracking SDK, no advertising, no third-party sharing.

Full policy: [docs/privacy.md](docs/privacy.md), hosted at <https://hansur94.github.io/endo-app/privacy>,
with one section per app. Each section is the text that app shows in-app
(`Sources/EndoApp/Content/PrivacyPolicyText.swift` and
`android/app/src/main/kotlin/com/endoapp/app/content/PrivacyPolicyText.kt`); `scripts/sync-privacy.sh`
generates the page and its `--check` mode fails when they differ.

## Build it

**iOS** (Xcode 26+, iOS 18+):

```bash
brew install xcodegen        # the .xcodeproj is generated, never committed
xcodegen generate
open EndoApp.xcodeproj
```

Tests, headless:

```bash
xcodegen generate
xcodebuild test -scheme EndoApp -destination 'platform=iOS Simulator,name=iPhone 17'
```

HealthKit and CloudKit stay inert on the Simulator and without a paid Apple Developer team.

**Android** (JDK 21):

```bash
cd android
./gradlew :app:assembleDebug     # APK at app/build/outputs/apk/debug/
./gradlew test                   # JVM unit tests (insights engine + app)
```

Health Connect is read-only, optional, and needs a physical device (Android 14+) or the Health
Connect app on older versions.

## Repository layout

| Path | What |
|---|---|
| `Sources/EndoApp` | iOS app (SwiftUI, SwiftData, HealthKit, CloudKit) |
| `EndoInsights` | Foundation-only insights engine as a local Swift package — zero dependencies |
| `android/` | Native Android app (Kotlin, Compose, Room, Health Connect) |
| `Tests/` | iOS unit + UI tests, including the copy-audit suite |
| `docs/` | The website (GitHub Pages). `docs/de/index.html` is generated by `scripts/build-german-site.sh`, `docs/privacy.md` by `scripts/sync-privacy.sh`, `docs/changelog.md` by `scripts/sync-changelog.sh` |
| `design/exports` | App icon sources |
| `.planning/` | The design and decision record — requirements, phases, milestone audits |

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md). The one non-negotiable: user-facing copy must pass the
claims/forbidden-verb audit tests. This is a health app for a condition people are routinely
gaslit about; the wording rules are the product, not a style preference.

## Status

- iOS: live on the [App Store](https://apps.apple.com/app/id6830289220); app version 1.1.0 — English and German, following the device language.
- Android: native port, behind iOS (see above) — English and German, following the device language. Not on
  Google Play; a sideload APK is attached to each [GitHub release](https://github.com/HanSur94/endo-app/releases)
  (the 1.1.0 APK is still English only).
- French and Spanish are planned with the multilingual milestone and not started.
- What changed and what is planned: [changelog](https://hansur94.github.io/endo-app/changelog) ·
  [roadmap](https://hansur94.github.io/endo-app/roadmap).

## License

[MIT](LICENSE) © 2026 Hannes Suhr. Not affiliated with any other app of a similar name.

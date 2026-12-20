# Changelog

What changed in OpenEndo, for people who use it. Newest first. Versions are the public app versions;
the format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The Android app is behind the iOS app: an entry applies to iOS unless it says Android.

## Unreleased

### Added
- iOS: optional app lock with Face ID, Touch ID or the device passcode (Settings). The app's content is
  covered in the app switcher, lock or not.
- iOS: the PDF report comes in A4 or US Letter. The size follows the region and can be switched in the
  report builder.
- iOS: "Send feedback" in Settings.
- iOS: Shortcuts and Siri actions "Log today" and "Log pain level", and a "Log now" action on the daily
  reminder.
- iPad: a sidebar instead of the tab bar at full width, two columns in Insights and Explore, and forms at
  a comfortable reading width.

### Changed
- iOS: Home has one main action, "Log today", a greeting for the time of day, and a menu on each day in the
  history to edit or delete it. With very irregular cycles it says that there is no estimated window yet
  instead of showing one that spans several weeks.
- iOS: better support for VoiceOver, large text sizes, Increase Contrast and Differentiate Without Colour.
- Android sideload builds are now signed with one persistent key, so a newer build installs over an older
  one. Builds up to and including v1.1.0 were each signed with a different key: to move from one of those,
  export your data in the app first (Settings, encrypted export), uninstall, install the new build, then
  import. See `docs/release/SIDELOAD-NOTES.md`.
- The Android release build is shrunk with R8.

### Fixed
- iOS: the trend chart in the PDF report was drawn upside down and reached into the symptom table.

## 1.1.0 (2026-12-12)

### Added
- Completed days: a week strip and a month calendar show which days are logged, with the current and the
  longest run of days in a row.
- Companions: 24 illustrated animals for the home screen. More join as logged days add up.
- 19 kinds of movement instead of five. Workouts from Apple Health arrive as their own kind.
- A finer body map with more and smaller areas.
- Feelings can be logged next to symptoms.
- A short thought for the day on the home screen.
- German: the app follows the language of the device.

### Notes
- Android carries the version number 1.1.0 but does not have these features yet; it is at the 1.0 feature
  level and English only.

## 1.0.1 (2026-12-11)

### Added
- Dark mode.

## 1.0.0 (2026-11-01)

First public release: daily check-in for symptoms, cycle, food, sleep, movement and medication; import
from Apple Health; trends, cycle view and associations in your own data; PDF report for an appointment;
private iCloud sync on iOS; encrypted export and import on Android (sideload build).

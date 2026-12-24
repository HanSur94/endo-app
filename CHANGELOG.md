# Changelog

What changed in OpenEndo, for people who use it. Newest first. Versions are the public app versions;
the format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The Android app is behind the iOS app: an entry applies to iOS unless it says Android.

## 1.2.0 (not released yet)

### Added
- iOS: an encrypted backup file you can create and restore yourself, in the same file format the
  Android version uses.
- iOS: export of your entries as CSV, and "erase all data" in Settings.
- iOS: the Insights screen opens with the strongest patterns and folds the rest.
- Insights: early patterns and overview cards for the first weeks of logging.
- Insights: on how many of your last bleeding days you logged clots.
- Android: German, following the device or per-app language, and dark mode.
- Android: your week, a month calendar of logged days, days in a row, a daily affirmation and 24 companions.
- Android: feelings in the check-in and the day editor.
- Android: choose how the app refers to bleeding (bleeding, period or menstruation) in Settings.
- iOS: optional app lock with Face ID, Touch ID or the device passcode (Settings). The app's content is
  covered in the app switcher, lock or not.
- iOS: the PDF report comes in A4 or US Letter. The size follows the region and can be switched in the
  report builder.
- iOS: "Send feedback" in Settings.
- iOS: Shortcuts and Siri actions "Log today" and "Log pain level", and a "Log now" action on the daily
  reminder.
- iOS: a small Home Screen widget shows if today is logged and how many days in a row you have logged. A tap
  opens the check-in.
- iOS: "Same as yesterday" on the daily reminder copies yesterday's medication, sleep and activity. Symptoms,
  bleeding and feelings are never copied, and nothing you already logged today is changed.
- iPad: a sidebar instead of the tab bar at full width, two columns in Insights and Explore, and forms at
  a comfortable reading width.

### Changed
- Insights: the note about a harder stretch says what it compares with and how often the pattern
  held in your own entries, and needs a rise above your own weekly range before it shows.
- Insights: wording follows the direction of a pattern; pairs that say nothing are left out.
- Insights: patterns are stricter about coincidence. They now take into account that one day often resembles
  the next and that weekends differ from weekdays. Some patterns appear later or are no longer shown.
- iOS: faster day editor, check-in and history with long logs.
- iOS: Home has one main action, "Log today", a greeting for the time of day, and a menu on each day in the
  history to edit or delete it. With very irregular cycles it says that there is no estimated window yet
  instead of showing one that spans several weeks.
- iPad: charts in Explore stay in view while you choose what to show.
- iOS: better support for VoiceOver, large text sizes, Increase Contrast and Differentiate Without Colour.
- Android: Home has one main action, "Log today", a greeting for the time of day, and a summary of each day in
  the history, with edit and delete by touch and hold.
- Android: with very irregular cycles, Home and the PDF report say that there is no estimated window yet instead
  of showing one that spans several weeks.
- Android sideload builds are now signed with one persistent key, so a newer build installs over an older
  one. Builds up to and including v1.1.0 were each signed with a different key: to move from one of those,
  export your data in the app first (Settings, encrypted export), uninstall, install the new build, then
  import. See `docs/release/SIDELOAD-NOTES.md`.
- The Android release build is shrunk with R8.

### Fixed
- iOS: Home refreshes after a change that arrived through iCloud.
- iOS: insights are recomputed after an edit to an existing day and when the date changes.
- iOS: no reminder on a day that is already logged; withdrawing consent turns reminders off.
- iOS: duplicate rows created by two devices are folded into one.
- iOS: a store that cannot be read is kept and reported instead of being replaced.
- iOS: the trend chart in the PDF report was drawn upside down and reached into the symptom table.
- iOS: with large text, sentences on the Home screen are no longer cut off, and the check-in title is shown in
  full.
- iOS: the run of days is counted by the calendar day you logged, also after changing time zones.
- Android: an app left open over midnight showed, and logged to, the day before.
- Android: the chart in the PDF report says which symptom it shows, for which dates, and has a scale.
- A day you forgot to log during your period no longer counts as the start of a new cycle on the Home screen
  and in the PDF report (iOS and Android).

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

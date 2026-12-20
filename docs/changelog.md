---
title: Changelog
description: What changed in each version of OpenEndo.
layout: page
permalink: /changelog/
---

<!-- Interim text. As soon as CHANGELOG.md exists in the repo root, run scripts/sync-changelog.sh: this page is then generated from that file and must not be edited by hand. -->

What changed in each version of OpenEndo. Versions and dates are those of the iPhone and iPad app on
the App Store. The Android version is an early build that is behind the iOS app; it is not on
Google Play and is attached to the [GitHub releases](https://github.com/HanSur94/endo-app/releases)
as an APK.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Unreleased

Changes that are in the source code and not yet in an App Store version.

### Added

- iOS: an encrypted backup file you can create and restore yourself, in the same file format the
  Android version uses.
- iOS: export of your entries as CSV, and "erase all data" in Settings.
- iOS: the Insights screen opens with the strongest patterns and folds the rest.
- Insights: early patterns and overview cards for the first weeks of logging.
- Android: feelings in the check-in and the day editor.

### Changed

- Insights: the note about a harder stretch says what it compares with and how often the pattern
  held in your own entries, and needs a rise above your own weekly range before it shows.
- Insights: wording follows the direction of a pattern; pairs that say nothing are left out.
- iOS: faster day editor, check-in and history with long logs.

### Fixed

- iOS: Home refreshes after a change that arrived through iCloud.
- iOS: insights are recomputed after an edit to an existing day and when the date changes.
- iOS: no reminder on a day that is already logged; withdrawing consent turns reminders off.
- iOS: duplicate rows created by two devices are folded into one.
- iOS: a store that cannot be read is kept and reported instead of being replaced.

## 1.1.0 (2026-12-12)

### Added

- Completed days: a week strip and a month calendar show which days you have logged, with your
  current and your longest run of days in a row.
- Companions: 24 illustrated animals for the home screen. More join as logged days add up, and one
  that has joined stays.
- 19 kinds of movement instead of five. Workouts from Apple Health arrive as their own kind.
- A finer body map with more and smaller areas.
- Feelings can be logged next to symptoms.
- A short thought for the day on the home screen.
- German: the app follows the language of the device.

## 1.0.1 (2026-12-11)

### Added

- Dark mode.

## 1.0.0 (2026-11-01)

First version on the App Store: daily check-in, body map, cycle phases next to symptoms, trend
charts, insights that describe patterns in your own entries, Explore, a PDF report for an
appointment, optional read-only import from Apple Health, and optional sync through your own private
iCloud.

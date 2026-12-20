---
phase: quick-261219-iui
plan: 1
type: quick
---

# Quick 261219-iui: iOS UI and privacy

Issues #44, #43, #48, #42, #47, #49 and a first slice of #46 from the December 2026 code review, in one
branch (`fix/ios-ui-privacy`). The branch starts from `fix/ios-data-sync` (PR #65, which contains
PR #64) and is merged after both.

## Constraints

- No change to the SwiftData schema (V7 is the schema). Everything this branch has to remember is a
  device-local setting in `UserDefaults`: the app-lock switch, the report paper size, the feedback
  switch, the version that last asked for a rating.
- No new target, no dependency, no account, no network call.
- Every new string in English and German; the claims-policy scans cover the new copy.
- The iPhone layout does not change.

## What is done

1. **#44 Home.** One primary action ("Log today" opens the check-in); the detailed editor is a link
   under it. A next-bleeding window wider than 14 days is not shown; the card says that there are not
   enough regular cycles yet. History rows have a menu (Edit, Delete) with the app's delete
   confirmation. The greeting follows the time of day, with an injected clock.
2. **#43 accessibility.** Bloom headings scale with Dynamic Type; fixed font sizes are gone except the
   ones a test lists with a reason. The severity control is adjustable with VoiceOver and speaks its
   value. Selection has an outline under Differentiate Without Colour; the muted colours darken under
   Increase Contrast. Rows of choices stack at the accessibility text sizes.
3. **#48 report.** Paper size from the region (US Letter where CLDR says so, A4 elsewhere) with a
   switch in the report builder. The chart is drawn with the vertical flip `ImageRenderer` needs; the
   renderer reports where it placed the table and the chart, and a test checks both and the page size.
4. **#42 privacy.** Optional app lock behind a protocol (`LocalAuthentication`, device owner, so the
   passcode is the fallback), off by default; a cover window for the app switcher and the lock;
   `completeUntilFirstUserAuthentication` on both stores, `complete` on the report PDF; the PDF is
   deleted when the report screen is left and at launch.
5. **#47 feedback.** "Send feedback" in Settings: mail composer, `mailto:` fallback, nothing attached,
   the two version lines behind a switch. One source for the address (`PrivacyPolicyText.contactEmail`);
   while it is the 1.1.0 placeholder the screen leads to the public issue page. A rating prompt after a
   check-in that completes a week of logging, not on a hard day, once per version.
6. **#49 iPad.** A sidebar at regular width on iPad, two-column Insights and Explore when the content
   area is wide enough, a reading width for forms and long text.
7. **#46 first slice.** App Intents "Log today" and "Log pain level N" with an `AppShortcutsProvider`
   (English and German phrases), and a "Log now" action on the daily reminder.

## Not in scope

The Home Screen widget (needs a widget extension, an App Group and the store moved into the group
container: a migration of users' data, its own change), "same as yesterday", iPad store screenshots,
`EndoInsights/`, `android/`, workflows, `docs/`.

## Done when

`xcodegen generate`, the app unit tests and the UI tests for Home, check-in, consent, report, app lock
and feedback pass on the iPhone simulator; a Release simulator build succeeds; `scripts/l10n-sync.sh`
and `scripts/sync-privacy.sh --check` are clean; the changed screens have been looked at in light and
dark, English and German, at the largest text size, and on the iPad simulator in both orientations and
in Split View.

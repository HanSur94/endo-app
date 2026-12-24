---
phase: quick-261224-alk
plan: 1
status: complete
subsystem: android
tags: [android, l10n, large-text]
---

# Quick 261224-alk Summary: look at the new Android screens

Looked at on an emulator: onboarding, Home, check-in, Settings (top part), Insights and Explore without data.
Home in English/light and German/dark, and at 1.3 and 2.0 text size.

**Fixed**
- Tab names, the Explore mode switch and its range switch kept the old language after a language change while
  the app was running. They were read once, when the enum was built. Test: `GermanCopyTest`.
- Week card at large text: the day number was clipped and "eingetragen" broke inside the word.

**Found, needs the owner**
- The Android texts still call the app "Endo-App", the name of the official German prescription app. iOS and the
  Android launcher say OpenEndo. Part of it is legal and store wording (consent, disclaimer, privacy policy).

**Not looked at:** a real phone, TalkBack, charts with data, the PDF report, companions and progress screens.

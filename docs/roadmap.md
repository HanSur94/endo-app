---
title: Roadmap
description: What is being worked on in OpenEndo, what may come later, and what is not planned.
layout: page
permalink: /roadmap/
---

OpenEndo is built by one person in spare time and is free. This page says what is being worked on
and what may come later. **It carries no dates and no promises**: an item can move, change or be
dropped. Nothing here is a statement about health outcomes — OpenEndo is a self-tracking tool, not
a medical device, and it does not diagnose or treat anything.

What has shipped is in the [changelog](https://hansur94.github.io/endo-app/changelog/).

## Where things stand

- **iPhone and iPad:** on the App Store, in English and German.
- **Android:** an early version, behind the iOS app. It is not on Google Play; an APK is attached to
  the [GitHub releases](https://github.com/HanSur94/endo-app/releases). It has no sync. German, dark
  mode, companions and days in a row are in the source code, but not yet in the current APK (1.1.0).

## Being worked on

- **Fixes from a code review in December 2026.** The review looked at the insights, data and sync,
  privacy, accessibility, the Android version and the release process. Its findings are public as
  [issues on GitHub](https://github.com/HanSur94/endo-app/issues).
- **A review of the German legal texts** (privacy policy and consent) by someone qualified. The
  German texts in the app are a translation that has not had that review.
- **Bringing the Android version closer to the iOS app.** Still missing there, among other things: the
  app lock, CSV export, and a list of past periods without a natural cycle.

## Considered for later

- **French and Spanish.** Planned together with German as a "multilingual" step; German on iOS came
  first, French and Spanish are not started.
- **Android on Google Play.** Needs, among other things, a developer account of the kind Google
  requires for health apps, release signing and checks on real devices. Until then the APK stays a
  manual install.
- **A language choice inside the app.** Today the iOS app follows the language of the device.

## Not planned

- Accounts, a server of our own, analytics, advertising, or selling data.
- Diagnosis, treatment advice, or any claim that the app predicts or prevents symptoms.
- Translation by an online service: all texts ship inside the app.

## Have a say

Ideas and problems: [open an issue](https://github.com/HanSur94/endo-app/issues). The detailed
planning record is in the repository under
[`.planning/`](https://github.com/HanSur94/endo-app/tree/main/.planning).

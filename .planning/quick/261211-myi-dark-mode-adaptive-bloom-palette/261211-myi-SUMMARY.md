---
phase: quick-261211-myi
plan: 1
status: complete
subsystem: ios-design-system
tags: [dark-mode, bloom, accessibility]
key-files:
  modified:
    - Sources/EndoApp/DesignSystem/BloomColors.swift
    - Sources/EndoApp/DesignSystem/BloomComponents.swift
    - Sources/EndoApp/DesignSystem/BloomTabBar.swift
    - Sources/EndoApp/Features/Home/HomeView.swift
    - Sources/EndoApp/Features/DayLog/DayLogEditorView.swift
    - Sources/EndoApp/Features/DayLog/SeverityControl.swift
    - Sources/EndoApp/Features/DayLog/BodyMapView.swift
---

# Quick 261211-myi Summary: dark-mode support for the Bloom palette

All Bloom color tokens are now appearance-adaptive. Light values are unchanged, so light mode looks as before.
The dark variants use warm plum-black surfaces, light ink and an orchid accent.

- New tokens: `plumFill` (fills behind white text), `heroStart`/`heroEnd` (Home cycle-card gradient), and
  matching `UIColor.bloom*` statics for UIKit appearance proxies.
- Call sites that put white text on plum now use `plumFill`.
- Verified on the iPhone 17 Pro simulator (iOS 26.5) in dark: onboarding/consent, Home, Insights (cards and
  trend charts), Explore, the day-log editor and Settings all read cleanly. Light-mode Settings was
  spot-checked and the live light/dark switch works.
- `EndoAppTests`: 318 tests in 45 suites passed. UI tests were not run.

Known, accepted: grouped `List`/`Form` rows use iOS's neutral dark cell color (not warm plum). They're readable
and match the system. Tinting them would mean a `.listRowBackground` on about 80 sections, so that is left as an
optional polish follow-up.

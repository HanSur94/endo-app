---
phase: quick-261212-cmp
plan: 1
status: complete
subsystem: ios-wellbeing
tags: [companions, artwork, avatars]
key-files:
  created:
    - design/companions/draw-seven.py
    - design/companions/svg/{squirrel,pig,donkey,otter,alpaca,capybara,unicorn}.svg
    - Sources/EndoApp/Resources/Assets.xcassets/Companions/companion-{squirrel,pig,donkey,otter,alpaca,capybara,unicorn}.imageset
  modified:
    - Sources/EndoApp/Domain/Avatar.swift
    - Sources/EndoApp/Features/Progress/AvatarViews.swift
    - Sources/EndoApp/Resources/Localizable.xcstrings
    - Tests/EndoAppTests/AvatarTests.swift
    - design/companions/README.md
---

# Quick 261212-cmp Summary: the seven companions that were waiting

All 24 companions are in the app. Squirrel, pig, donkey, otter, alpaca, capybara and unicorn were drawn by
hand as vector artwork to the style brief of the generated seventeen, because the pen.dev plan still had no
generations left and the user asked for them to be drawn directly.

## What changed

- **Artwork.** `design/companions/draw-seven.py` writes the seven SVGs (176 × 176, transparent). The PNGs in
  the asset catalog are 528 × 528 renders of those SVGs.
- **Ladder.** The seven cases sit on the rungs 261212-dar had kept free. No existing requirement moved. The
  unicorn is the last rung at 180 logged days.
- **German.** Eichhörnchen, Schwein, Esel, Otter, Alpaka, Capybara, Einhorn. The catalog has 467 keys.
- **Picker.** A companion name stays on one line and shrinks a little when it is long ("Eichhörnchen").
  Before, a hyphenated name made its tile taller than the others in its row.

## Checks

- `EndoAppTests`: 388 tests passed. `EndoInsightsTests`: 162 passed.
- Simulator (iPhone 17 Pro, iOS 26.5, German, dark): the picker lists all 24; the new seven show their
  picture, name, requirement and progress.
- The drawings were compared next to fox, horse, hamster, koala and sheep on the light and the dark badge.

## Limits

- The new seven were only seen locked (dimmed) in the app; unlocked colours were checked on the badge
  colours outside the app.
- The alpaca has a visible neck and a scarf so it does not read as a second sheep. It is still the closest
  pair in the set.
- The pen.dev board keeps its seven queued tiles. A generated drawing can replace a hand-drawn one later.
- UI tests were not re-run; none of them names a companion.

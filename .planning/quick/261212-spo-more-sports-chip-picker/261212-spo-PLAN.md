---
phase: quick-261212-spo
plan: 1
type: quick
---

# Quick 261212-spo: more sports

Follow-up to 261212-dar. The same user asked for more kinds of sport to choose from. 1.0.1 had five
(walking, cardio, strength, yoga / stretching, something else); 261212-dar added climbing.

## What is added

Thirteen activity types: running, cycling, swimming, hiking, pilates, pelvic floor exercises, dancing,
team sports, racket sports, martial arts, horse riding, skiing / snowboarding, rowing / paddling.

## Constraints

- **No schema change.** `ActivityType` is a raw string in an existing optional column. New cases are appended,
  never reordered; 1.0.x decodes an unknown raw as `.other`.
- **Enum parity.** `ActivityType` is mirrored in `EndoInsights` (Swift) and `android/insights` (Kotlin) and
  pinned by `EnumRawValueParityTests` and `enum-raw-values.golden.json`. All three move in the same task.
- **Picker.** Nineteen entries do not fit a segmented control or a menu that hides the choice. Both the day
  editor and the check-in use one shared chip picker (`ActivityTypePicker`), in a fixed display order with
  "Something else" last. The display order is separate from the declaration order.
- **Health imports.** Workouts that had been folded into "cardio" (running, cycling, swimming, hiking, rowing)
  and "yoga / stretching" (pilates) now map to their own type, on Apple Health and on Health Connect. Pelvic
  floor exercises have no workout type on either platform and are manual-only; horse riding has one on Apple
  Health (equestrian sports) and none on Health Connect.
- **Copy.** Labels pass the existing English copy audits; factor labels in the insight engine are added for
  every new type on both platforms.

## Tasks

1. iOS: enum cases, labels, display order, shared chip picker, Apple Health mapping, package mirror, tests.
2. Android: enum cases, labels, display order, Health Connect mapping, insights mirror, golden file, tests.

## Done when

- Unit tests pass on both platforms, including enum parity and the mapping tests.
- The picker shows all types in the day editor and the check-in, and a chosen type is saved and shown again.

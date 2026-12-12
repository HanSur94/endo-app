---
phase: quick-261212-cmp
plan: 1
type: quick
---

# Quick 261212-cmp: the seven companions that were waiting

Follow-up to 261212-dar. Seventeen of the twenty-four companions shipped with artwork; squirrel, pig,
donkey, otter, alpaca, capybara and unicorn waited because the pen.dev plan had no generations left.
The user asked for them to be in the app and to have them drawn directly, without the pen.dev generator.

## What is added

- Seven vector drawings to the same style brief as the generated set (`design/companions/README.md`),
  written by `design/companions/draw-seven.py`, with their PNG renders as image sets.
- The seven `Avatar` cases on the rungs that 261212-dar had left free: squirrel (5 days in a row), pig (21
  logged days), donkey (60), otter (75), alpaca (30 days in a row), capybara (105), unicorn (180).
- German names in the string catalog.

## Constraints

- **No existing requirement moves.** A companion somebody has unlocked stays unlocked.
- **Order.** The case order is the picker order; the new cases sit where the design board has them.
- **One family.** Same outline colour and weight, eyes, cheek blush and sitting pose as the generated set.

## Done when

`AvatarTests` passes with 24 companions (each has its picture and its own rung), the German catalog tests
pass, and the picker shows all 24 in the Simulator.

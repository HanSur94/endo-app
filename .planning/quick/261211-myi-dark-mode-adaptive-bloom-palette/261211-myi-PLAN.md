---
phase: quick-261211-myi
plan: 1
type: quick
---

# Quick 261211-myi: Dark-mode support for the Bloom palette

Open Endo 1.0.0 looked broken in dark mode: every Bloom token in `BloomColors.swift` was a fixed light sRGB
value, so the canvas, cards and petal chips stayed light while system text (`.primary`, list rows, toolbars)
turned white. The result was white-on-light text and mixed light/dark surfaces.

## Tasks

1. **Adaptive tokens.** Back every `Color.<token>` with a dynamic `UIColor` provider. Keep the light value
   byte-identical to the spec hex and add a warm plum-black dark variant tuned for AA text contrast.
2. **Split plum by role.** Keep `plum` for text, icons and tint (orchid `#E08BC0` in dark). Add `plumFill` for
   fills behind white text (primary CTA, Save pill, selected severity preset, body-map badge), which stays a
   deep plum (`#9A3A78`) in dark.
3. **Hero gradient.** Add `heroStart`/`heroEnd` (light: rose→plum unchanged; dark: deepened) for the Home cycle card.
4. **Tab bar.** `BloomTabBarAppearance` uses the dynamic `UIColor` tokens directly so the bar re-resolves on an
   appearance change.
5. **Verify.** Build for the simulator, screenshot onboarding/home/insights/explore/day-log/settings in dark,
   spot-check light, run the unit tests.

Out of scope: the PDF report (always printed on white paper by design).

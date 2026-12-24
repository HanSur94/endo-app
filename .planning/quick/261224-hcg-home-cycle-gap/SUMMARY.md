---
phase: quick-261224-hcg
plan: 1
status: complete
subsystem: cycle
tags: [ios, android, cycle]
---

# Quick 261224-hcg Summary: a forgotten day must not start a new cycle on Home

`CycleMath.periodRuns` split a period at every unlogged day, so the cycle day restarted and the estimate was
withheld on Home and in the PDF report. It now bridges up to two unlogged days and ignores bleeding that starts
fewer than 15 days after a period start, as the insights engine does. Mirrored tests on both platforms.

Still different from the engine: spotting counts as bleeding here, because the flow level is not passed in.

Also looked at on the emulator with this data: Insights, Explore lanes and scatter, the report builder and its
PDF. The trend chart in the Android PDF has no title and no scale.

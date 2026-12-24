---
phase: quick-261224-rcl
plan: 1
status: complete
subsystem: android
tags: [android, report]
---

# Quick 261224-rcl Summary: label the trend chart in the Android PDF report

The chart had no title and no scale. It now has a caption (symptom, "of 10", first and last date) and lines at
0, 5 and 10. Checked in `ReportRenderTest` and in a German PDF made on an emulator with made-up data.

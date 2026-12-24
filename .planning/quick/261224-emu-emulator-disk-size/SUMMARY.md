---
phase: quick-261224-emu
plan: 1
status: complete
subsystem: ci
tags: [ci, android, emulator, self-hosted]
---

# Quick 261224-emu Summary: emulator disk size

- `disk-size: 4096M` for the emulator in `android.yml` and `release.yml`; note in `SELF-HOSTED-RUNNER.md`.
- Verified: manual run 51610324982 of `android.yml` on the Mac mini, all three jobs passed, emulator job
  included. The log shows `disk.dataPartition.size=4096M` in the emulator's configuration.
- Limit: a run on `main` without this change also passed shortly before (51610092610), so the mini's free
  space moves around the 12 GB line. The passing run does not show how much was free. `release.yml` was not run.

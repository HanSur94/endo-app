# Quick task: emulator starts on the Mac mini with little free disk

**Date:** 2026-12-24

The emulator job on `main` failed (run 51606086667): "Not enough space to create userdata partition.
Available: 11292.36 MB, need 12288.00 MB". The action then waited ten minutes and reported a boot timeout.

1. Set `disk-size: 4096M` for the emulator in `android.yml` and `release.yml`.
2. Note it in `docs/release/SELF-HOSTED-RUNNER.md`.
3. Done when a manual run of `android.yml` on the branch passes the emulator job on the mini.

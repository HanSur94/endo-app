# Quick task: run all CI on the Mac mini

**Date:** 2026-12-20
**Asked by the owner:** "make sure all CI are running on mac mini", later "can we move all to mac mini?"

## Goal

Every job of `android.yml`, `docs.yml`, `ios.yml` and `release.yml` runs on the self-hosted runner
`MacMini-openendo-1` (label `openendo`). Pull requests from forks keep running on GitHub's machines.

## Steps

1. Part one (pull request #78, merged): runner registered, Android JVM jobs and the docs check moved,
   repository setting "require approval for all external contributors" switched on.
2. Part two (this change): Xcode 27.3 and an iOS simulator runtime on the mini, XcodeGen from Homebrew.
3. `ios.yml` build-test, the iOS jobs of `release.yml`, both emulator jobs and the release
   preflight/publish jobs point at the mini.
4. Build products of iOS jobs go to `$RUNNER_TEMP/DerivedData` so the small disk does not fill up.
5. Emulator jobs pick the ARM system image on the mini (`runner.arch`), KVM setup only on Linux.

## Done when

The job records of this pull request's runs name `MacMini-openendo-1` for the iOS job, and a manual run of
`android.yml` on the branch shows the emulator job on the mini. What could not be run is listed in SUMMARY.md.

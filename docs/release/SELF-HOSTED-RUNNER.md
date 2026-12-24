# CI on the Mac mini (self-hosted runner)

Since 2026-12-20 every job of this repository's workflows runs on a self-hosted runner on the project's
Mac mini instead of GitHub's machines. Only GitHub Pages' own build and deployment still runs at GitHub.

## What runs where

| Job | Where |
|---|---|
| `android.yml`: `:insights` tests, `:app` tests + lint + assemble, emulator tests | Mac mini |
| `docs.yml`: generated pages check | Mac mini |
| `ios.yml`: build, unit tests, nightly UI tests | Mac mini |
| `release.yml`: every job | Mac mini |
| any of the above for a pull request from a fork | GitHub (`ubuntu-latest` / `macos-latest`) |
| GitHub Pages build and deployment | GitHub (its own service) |

## Safety on a public repository

A pull request from a fork must never run code on the mini. Two things ensure that:

1. The jobs choose their machine with an expression: a `pull_request` from a fork gets `ubuntu-latest`,
   everything else gets `[self-hosted, macOS, openendo]`.
2. The repository setting Actions, "Require approval for all external contributors" is on. A fork could
   edit the workflow file in its own pull request, so the expression alone is not enough; with the setting,
   nothing from an outside contributor runs until the owner has read the change and approved the run.

Do not relax the setting while a self-hosted runner is registered.

## The runner

- Name `MacMini-openendo-1`, labels `self-hosted, macOS, ARM64, openendo`, folder
  `~/actions-runner-openendo-1` on the mini, installed as a launch agent (`./svc.sh status|stop|start`).
- `.env` in that folder sets `ANDROID_HOME` / `ANDROID_SDK_ROOT` to `~/Library/Android/sdk`.
- Java comes from `actions/setup-java` in each job; the Android platform and build-tools are installed by
  the Android Gradle plugin on first use (the SDK licences are accepted on the mini).
- The Gradle daemon is off (`GRADLE_OPTS`) so no build process stays in memory after a job.
- One runner means jobs run one after another.
- The emulator jobs set a 4 GB data partition (`disk-size`). Without it the emulator refuses to start below
  12 GB of free disk, and the job only reports "Timeout waiting for emulator to boot".

## iOS on the mini

- Xcode is at `/Applications/Xcode.app` (copied from the development Mac, licence accepted, `xcode-select`
  points at it) with one iOS simulator runtime; XcodeGen comes from Homebrew.
- Build products go to `$RUNNER_TEMP/DerivedData`, which the runner empties after every job, so nothing
  accumulates on the mini's small disk. The price is a full build per run.
- An Xcode update means: update the app on the mini, run `sudo xcodebuild -runFirstLaunch`, and download the
  matching simulator runtime (`xcodebuild -downloadPlatform iOS`).
- The emulator lane uses the ARM system image on the mini (`arch` is chosen from `runner.arch`).

## Removing the runner

On the mini: `cd ~/actions-runner-openendo-1 && ./svc.sh stop && ./svc.sh uninstall`, then remove it under
repository Settings, Actions, Runners, and set the jobs back to `ubuntu-latest`.

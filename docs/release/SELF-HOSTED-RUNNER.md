# CI on the Mac mini (self-hosted runner)

Since 2026-12-20 the Android and docs jobs run on a self-hosted runner on the project's Mac mini instead of
GitHub's machines. The iOS jobs still run on GitHub (`macos-latest`) until Xcode is installed on the mini.

## What runs where

| Job | Where |
|---|---|
| `android.yml`: `:insights` tests, `:app` tests + lint + assemble | Mac mini |
| `docs.yml`: generated pages check | Mac mini |
| `release.yml`: Android tests, signed Android build | Mac mini |
| `android.yml` / `release.yml`: emulator tests | GitHub, Linux (needs KVM) |
| `ios.yml`, iOS jobs of `release.yml` | GitHub, macOS (no Xcode on the mini yet) |
| `release.yml`: preflight, publish | GitHub, Linux |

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

## Moving the iOS jobs later

Needs on the mini: about 50 to 60 GB free disk, Xcode with an iOS simulator runtime, `xcode-select` pointing
at it, and `brew install xcodegen`. Then change `runs-on` of the iOS jobs the same way.

## Removing the runner

On the mini: `cd ~/actions-runner-openendo-1 && ./svc.sh stop && ./svc.sh uninstall`, then remove it under
repository Settings, Actions, Runners, and set the jobs back to `ubuntu-latest`.

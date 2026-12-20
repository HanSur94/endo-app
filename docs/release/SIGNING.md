# Android release signing: one-time setup

The release workflow (`.github/workflows/release.yml`) signs the APK and the app bundle with **one
persistent key** taken from repository secrets. It never generates a key, and it stops before building if
the secrets are missing. Nobody but the repository owner can do the steps below.

Why it matters: Android only installs an update over an existing app when both carry the same certificate.
The health database is excluded from Android backup on purpose, so a user who has to uninstall loses their
data unless they exported first.

## 1. Create the key (once, on your own machine)

Run this outside the repository folder. Choose your own passwords when asked; do not put them on the
command line, in a file in the repo, or in a chat.

```bash
keytool -genkeypair -v -keystore openendo-release.jks -alias openendo -keyalg RSA -keysize 4096 -validity 10000
```

Keep `openendo-release.jks` and both passwords in a password manager, plus one offline copy. If this key is
lost, sideload users cannot update without the export, uninstall, import route again. `*.jks` and
`*.keystore` are in `.gitignore`; never commit one.

## 2. Store it as repository secrets

Repository, Settings, Secrets and variables, Actions, "New repository secret":

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | output of `base64 -i openendo-release.jks` (one line) |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `openendo` (or the alias you chose) |
| `ANDROID_KEY_PASSWORD` | the key password |

With the GitHub CLI, each command asks for the value instead of taking it as an argument:

```bash
base64 -i openendo-release.jks | gh secret set ANDROID_KEYSTORE_BASE64 --repo HanSur94/endo-app
```

```bash
gh secret set ANDROID_KEYSTORE_PASSWORD --repo HanSur94/endo-app
```

```bash
gh secret set ANDROID_KEY_ALIAS --repo HanSur94/endo-app
```

```bash
gh secret set ANDROID_KEY_PASSWORD --repo HanSur94/endo-app
```

## 3. Pin the certificate (recommended)

Print the fingerprint:

```bash
keytool -list -v -keystore openendo-release.jks -alias openendo | grep 'SHA256:'
```

Save it as a repository **variable** (not a secret, a fingerprint is public) named
`ANDROID_SIGNING_CERT_SHA256`. The workflow then refuses to publish an APK signed with any other key. Without
the variable it only prints a warning with the fingerprint it saw.

## 4. Google Play

For Play, enrol in **Play App Signing** when creating the app and register this key as the **upload key**
(or let Play generate the app signing key and upload this certificate). The workflow uploads the bundle as
the workflow artifact `android-play-bundle`; it is not attached to the GitHub release. A Play install and a
sideload install then carry different certificates (Play re-signs), so a user cannot switch between them
without the export, uninstall, import route. Say so on the download page when the Play listing goes live.

## 5. Building a signed release locally (optional)

Gradle reads four environment variables: `OPENENDO_KEYSTORE_FILE` (absolute path), `OPENENDO_KEYSTORE_PASSWORD`,
`OPENENDO_KEY_ALIAS` and `OPENENDO_KEY_PASSWORD`. Set the passwords with `read -s` so they do not end up in
the shell history, export all four, then run `./gradlew :app:assembleRelease` in `android/`.

Without these variables `assembleRelease` produces `app-release-unsigned.apk`, which cannot be installed.

## Existing sideload users

Builds up to and including v1.1.0 were each signed with a different throwaway key. They cannot be updated in
place by any build. The release notes (`docs/release/SIDELOAD-NOTES.md`) tell those users to export, uninstall,
install and import, once.

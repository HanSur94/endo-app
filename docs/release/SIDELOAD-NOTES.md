**OpenEndo sideload builds.** These are not store builds. The iOS app in the App Store is the
recommended way to install on iPhone and iPad: <https://apps.apple.com/app/open-endo/id6830289220>.

**Android.** Install the APK with the file manager or `adb install -r`. From this release on, every APK is
signed with the same key, so a newer build installs over an older one and your data stays.

**Updating from v1.1.0 or older on Android.** Those builds were each signed with a different one-off key.
Android refuses to install a build with a different key over them; it does not install side by side.
Your health data is deliberately left out of Android backup, so uninstalling removes it. To keep it:

1. In the old build: Settings, then the encrypted export. Save the file and remember the passphrase.
2. Uninstall the old build.
3. Install this APK.
4. Settings, then import, and choose the file from step 1.

This is needed once. Later updates install directly.

**iOS.** The archive is unsigned and will not install as it is. Sign it with your own Apple ID
(Sideloadly, AltStore, or Xcode's "Sign to Run Locally") before putting it on a device.

The Android app is behind the iOS app and has no sync. It is in English and German and follows the
language of the phone. It is not on Google Play yet.

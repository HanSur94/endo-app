# Release 1.2.0: what is left, in order

iOS 1.2.0 (105), Android 1.2.0 (120). The code, the changelog and the store texts are ready. The steps
below need the owner's accounts or keys.

## Android (GitHub release)

1. Create the signing key and set the four repository secrets: [`SIGNING.md`](SIGNING.md).
2. Run the `release` workflow with the tag `v1.2.0`. Without the secrets it stops at the first check.
3. Then update the sentences that describe the 1.1.0 APK as the current one: `README.md`, `docs/roadmap.md`,
   `docs/store-listing.md`, `docs/index.html` and `docs/_i18n/de.json`, `PLAY-LISTING.md`.

## iOS (App Store)

1. **CloudKit first.** This version adds the field `CD_dayKey` to six record types (`CD_DayEntry`,
   `CD_BleedingEvent`, `CD_SymptomReading`, `CD_PainPoint`, `CD_FactorReading`, `CD_TreatmentState`).
   - Create the Development schema: run a Debug build with the launch argument `-initialize-cloudkit-schema`
     on a device or simulator that is signed in to iCloud.
   - In the CloudKit Console, check the fields, then deploy the schema changes to Production.
   - Without this, sync fails silently for people who update.
2. **Developer portal.** Register the App Group `group.app.openendo.ios`, enable it for `app.openendo.ios`,
   and register the App ID `app.openendo.ios.widget` with the same group. Automatic signing may do this.
3. Archive and upload build 105. The widget must be inside and carry the same version numbers.
4. Check on two devices with iCloud: an entry arrives on the other one, withdrawing consent stops sync
   (issues #34 and #41), and an update from 1.1.0 keeps all entries.
5. Look at the widget and the reminder's "Same as yesterday" on a real iPhone.
6. App Store Connect: texts from `docs/store/app-store-copy.md`, screenshots from `docs/store/app-store/`. The
   iPhone screenshots still show the old check-in header.
7. Once it is live: "New in 1.1" and "Version 1.1 is on the App Store" on the website, and the date in
   `CHANGELOG.md` (then `scripts/sync-changelog.sh`).

The German legal texts have not been reviewed by someone qualified (issue #57). They already ship in 1.1.0.

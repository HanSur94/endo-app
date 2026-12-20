# PRIVACY-POLICY.md — the hosted privacy policy (Android view)

> **The policy is hosted.** One public page serves both apps:
> **https://hansur94.github.io/endo-app/privacy**. Its source is `docs/privacy.md`, which is
> **generated** by `scripts/sync-privacy.sh` and has a section "iPhone and iPad" and a section
> "Android". The Android section is `PrivacyPolicyText.body` from
> `android/app/src/main/kotlin/com/endoapp/app/content/PrivacyPolicyText.kt` word for word — the
> same text the in-app Health Connect permissions-rationale surface
> (`PermissionsRationaleActivity`) renders. **Single source, no hand-kept mirror:** to change the
> policy, change `PrivacyPolicyText.body`, run `scripts/sync-privacy.sh`, and commit both.
> `scripts/sync-privacy.sh --check` fails when the page and the in-app text differ.

## Hosting requirements (VERIFIED Play policy)

The hosted page must be at an **active, publicly accessible, non-geofenced HTTPS URL**,
**not a PDF**, and **non-editable**, applying specifically to this app
[VERIFIED: support.google.com — store listing / User Data policy]. The **same** URL
must appear in (a) Play Console (store listing + Data safety), (b) the in-app rationale
surface, and (c) the hosted website.

- **Privacy policy URL:** `https://hansur94.github.io/endo-app/privacy`
  — the value of `PrivacyPolicyText.PRIVACY_POLICY_URL` and the URL the App Store listing uses.
  Enter exactly this URL in Play Console. `PrivacyPolicyUrlConsistencyTest` guards that the
  constant is a well-formed https URL, not a PDF, not the old `replace-me` placeholder, and the
  only https literal in the content package.
- **Contact address:** the `PrivacyPolicyText.contactEmail` constant (the data controller's contact).
- **Still a human check:** open the URL in a browser before submission and confirm the page is live
  and shows the Android section. No test in this repo fetches a live URL.

## Policy text

Not repeated here, so it cannot drift: read the "Android" section of
[`docs/privacy.md`](../privacy.md) or the hosted page.

Known open point, not changed here because it is legal wording: the Android policy text and the
Play listing copy call the app "Endo-App", while the launcher label and the website say "OpenEndo".

---

## Health Connect note for the hosted page

Play's Health apps / User Data policy requires that Health Connect data be **described
in the privacy policy**. This app reads Health Connect data **read-only** and processes
it **on the device only** — the "Where your data lives" and "No third-party sharing"
sections above already cover this. When you host the page, you may add a short sentence
naming the Health Connect data types read (menstruation, sleep, exercise, nutrition,
and health-data history) if you want the description to be explicit; keep it consistent
with `HEALTH-APPS-DECLARATION.md`.

---
phase: quick-261219-doc
plan: 1
status: complete
subsystem: docs
tags: [docs, site, privacy, l10n, planning]
key-files:
  modified:
    - docs/index.html
    - docs/privacy.md
    - docs/_config.yml
    - docs/store-listing.md
    - docs/store/app-store-copy.md
    - docs/release/PLAY-LISTING.md
    - docs/release/PRIVACY-POLICY.md
    - README.md
    - scripts/sync-privacy.sh
    - android/app/src/main/kotlin/com/endoapp/app/content/PrivacyPolicyText.kt
    - android/app/src/test/kotlin/com/endoapp/app/content/PrivacyPolicyUrlConsistencyTest.kt
    - .planning/STATE.md
    - .planning/ROADMAP.md
    - .planning/REQUIREMENTS.md
  created:
    - docs/de/index.html
    - docs/_i18n/de.json
    - docs/changelog.md
    - docs/roadmap.md
    - scripts/build-german-site.sh
    - scripts/sync-changelog.sh
    - .planning/legal/german-legal-review.md
---

# Quick 261219-doc Summary: docs, site and planning record

## #56 Website and store copy

- **Already done on `main` before this task** (PR #13, PR #61): App Store link on the homepage,
  canonical URL, absolute `og:image`, structured data (`MobileApplication`, free, iOS, no ratings).
- **Android copy.** The backup sentence is replaced by one line per platform. A new section "Get the
  app" says Android is not on Google Play, is an early English-only APK on GitHub, and lists what
  it lacks (sync, German, companions, days in a row, dark mode). README, `store-listing.md`,
  `PLAY-LISTING.md` and `app-store-copy.md` say the same. Checked against the code: no `values-de`,
  no dark colour scheme, no companion or streak code in `android/app/src/main`; the health database
  is excluded in `data_extraction_rules.xml` and `full_backup_content.xml`; the export is AES-GCM
  (`ExportCodec.kt`). Feelings exist on Android on `main`, so they are not in the list.
- **Play description.** `store-listing.md` no longer says "same body as the Apple description". The
  Play text is the one in `StoreListingCopy.kt`, mirrored in `PLAY-LISTING.md`; a script run
  confirmed every Kotlin string is in the document verbatim. No Kotlin store string was changed.
- **Privacy policy.** `docs/privacy.md` has a section "iPhone and iPad" and a section "Android",
  each the in-app text word for word. `PRIVACY_POLICY_URL` is
  `https://hansur94.github.io/endo-app/privacy`; the test also rejects the old placeholder.
- **SEO.** `docs/de/index.html` is a static German page with its own title, description, canonical
  URL and `hreflang` links both ways; `og:locale` on both pages. `_config.yml` limits the header of
  the Markdown pages to privacy, changelog and roadmap and keeps the store working papers out of
  the sitemap.
- **Changelog and roadmap** pages, linked from the footer of both homepages and the README.

## #57 German legal texts

`.planning/legal/german-legal-review.md`: the nine entries with key, English and German, where each
is shown, the differences found between the two languages (marked as not legal advice), open
questions, a checklist, a sign-off table and the steps to remove the notes. Nothing in the catalog
was changed. **The review is not done.**

## #59 Planning record

`STATE.md`, `ROADMAP.md` and `REQUIREMENTS.md` refreshed to 2026-12-19; requirement statuses carry
their evidence; what could not be proven from the repo is marked "unverified". The re-plan of v2.1
and the placement of the review findings are written as proposals for the owner to confirm.

## Verified

- `./scripts/sync-privacy.sh --check`, `./scripts/build-german-site.sh --check`,
  `./scripts/sync-changelog.sh --check`: pass. The changelog script was also run against a
  temporary `CHANGELOG.md` (check fails before the sync, passes after).
- Android unit tests: see the pull request for the count.
- Browser, local static server: English and German homepage at 1280 px and 375 px wide; language
  links, images, the new section, the footer; no horizontal overflow.

## Not verified, left open

- The Markdown pages (privacy, changelog, roadmap) and the `_config.yml` changes were **not
  rendered**: Jekyll is not installed here. Look at them once after the Pages build.
- After the CI stream's `CHANGELOG.md` is on `main`: run `scripts/sync-changelog.sh`, commit
  `docs/changelog.md`. The three `--check` commands are not in a workflow yet (`.github/` belongs to
  the CI stream); `ios.yml` runs the privacy check only when iOS paths change, not when the Android
  policy text changes.
- The Android policy text and Play copy still say "Endo-App"; the launcher label says "OpenEndo".
- Neither policy text names Apple Health or Health Connect data; Play expects that for Health
  Connect. This is legal wording and was not changed.
- `MILESTONES.md` and the "Current State" block of `PROJECT.md` still describe 2026-10-31.

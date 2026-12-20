---
phase: quick-261219-doc
plan: 1
type: quick
---

# Quick 261219-doc: docs, site and planning record

One of six work streams on the findings of the December 2026 code review. Branch
`fix/docs-site-planning`. Issues: #56 (website and store copy), #57 (German legal texts), #59
(planning record), and the privacy-policy URL of #53.

## Scope

- **#56** Public texts must not describe iOS behaviour as if Android had it. Play gets its own
  description. One hosted privacy policy with a section per app. A static German page with
  `hreflang`. A changelog and a roadmap page.
- **#53, URL only** `PrivacyPolicyText.PRIVACY_POLICY_URL` on Android stops being a placeholder.
- **#57** A review pack for the nine German legal entries. The review itself needs a qualified
  person and is not done here; the notes in the catalog stay.
- **#59** `STATE.md`, `ROADMAP.md` and `REQUIREMENTS.md` say what is true on 2026-12-19.

## Decisions

- **Privacy page:** `scripts/sync-privacy.sh` renders both in-app texts into `docs/privacy.md`, one
  section each. The legal wording is copied, not edited.
- **German page:** generated. `scripts/build-german-site.sh` builds `docs/de/index.html` from
  `docs/index.html` and `docs/_i18n/de.json`; a missing or unused German entry stops it. The
  client-side language swap is gone; the language buttons are links.
- **Changelog:** GitHub Pages cannot include a file from outside `docs/`, so
  `scripts/sync-changelog.sh` copies the root `CHANGELOG.md` (added by the CI stream) into
  `docs/changelog.md`. Until that file exists the page carries an interim text and the check passes.
- **Legal review pack** lives in `.planning/legal/`, not `docs/`: everything in `docs/` becomes a
  page of the product website.
- **Out of scope:** `.github/`, `CHANGELOG.md`, `CONTRIBUTING.md`, the three release documents the
  CI stream edits, Swift code, Android code other than the one constant and its test.

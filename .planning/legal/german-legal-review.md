# German legal texts: review pack (issue #57)

**Status: NOT reviewed.** No qualified person has reviewed the German consent, privacy and disclaimer
texts. They shipped with iOS 1.1.0 as a draft translation (see
`.planning/quick/261212-deu-german-ios/261212-deu-SUMMARY.md`, "Known limits").

**Purpose.** Give a reviewer everything needed in one place: the nine catalog entries that carry the
note "Legal text: have it reviewed before release.", the English source next to the German text, where
each text is shown, the differences found when comparing the two, open questions, a checklist, a place
to record the review, and the steps to remove the notes afterwards.

**What this is not.** The comparison in section 3 is an editorial, sentence-by-sentence comparison
made by a software tool that is not a lawyer. It is input for the reviewer. It is **not legal advice**
and it does not replace the review. Nothing in this file may be read as a statement that the texts are
legally sufficient.

**Why this file is here and not under `docs/`.** GitHub Pages publishes every Markdown file in `docs/`
as a page of the product website. A working paper with open discrepancies does not belong on that
site. The repository itself is public either way, so this file is not confidential.

Compared on 2026-12-19 against `origin/main` (`1f3b700`).

---

## 1. Scope

In scope: the nine entries in `Sources/EndoApp/Resources/Localizable.xcstrings` whose `comment`
contains "Legal text: have it reviewed before release." (found by reading the catalog as JSON; the
count is **nine**, as the issue says). Two of them also carry the prefix `l10n:legal-exempt`, which
excludes them from the forbidden-terms scan because a disclaimer has to name what the app does not do.

Related texts that carry **no** review note but that a reviewer should see (section 4, Q7):

- `Sources/EndoApp/Resources/InfoPlist.xcstrings`: the two Apple Health permission texts
  (`NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription`), English and German.
- The hosted policy `docs/privacy.md` (https://hansur94.github.io/endo-app/privacy): **English only**.
  It is generated from the English in-app text by `scripts/sync-privacy.sh`.
- The Android policy text `android/app/src/main/kotlin/com/endoapp/app/content/PrivacyPolicyText.kt`:
  **English only**, and a different text (data on the device only, no iCloud, no sync). The Android
  app has no German.

## 2. The nine entries

The English source is the catalog key. `%@` is a placeholder filled in at run time.

### E1. Onboarding title

- **Shown:** first onboarding screen, title (`Features/Onboarding/OnboardingView.swift:30`).
- **English:** Welcome to OpenEndo
- **German:** Willkommen bei OpenEndo

### E2. Onboarding introduction

- **Shown:** first onboarding screen, below the title (`OnboardingView.swift:35`). The two
  placeholders are the user's chosen words for bleeding and cycle (`TerminologyPreference`).
- **English:** A calm, private place to track your %@, symptoms, and %@ — and to slowly make sense of
  your own patterns, at your own pace.
- **German:** Ein ruhiger, privater Ort, um deine %1$@, deine Symptome und deinen %2$@ festzuhalten –
  und nach und nach deine eigenen Muster zu verstehen, in deinem eigenen Tempo.

### E3. Link to the privacy policy

- **Shown:** first onboarding screen, link that opens the in-app policy (`OnboardingView.swift:53`).
- **English:** Read how your data stays private
- **German:** So bleiben deine Daten privat

### E4. Disclaimer (`l10n:legal-exempt`)

- **Shown:** `Content/Disclaimer.swift` (`Disclaimer.text`): banner in onboarding before the consent
  step, pinned at the top of Insights, and the boxed band at the top of page 1 of the PDF report
  (`Features/Report/ReportPDFRenderer.swift:168`).
- **English:** OpenEndo is an informational self-tracking tool. It is not medical advice and not a
  medical device. It does not diagnose, treat, cure, or prevent any condition. The patterns it surfaces
  come from your own data and are meant to help you understand your body and have better conversations
  with your clinician — not to replace professional care.
- **German:** OpenEndo ist ein informatives Werkzeug zur Selbstbeobachtung. Es ist keine medizinische
  Beratung und kein Medizinprodukt. Es diagnostiziert, behandelt, heilt und verhindert keine
  Erkrankung. Die Muster, die es zeigt, stammen aus deinen eigenen Daten und sollen dir helfen, deinen
  Körper zu verstehen und bessere Gespräche mit deinem Behandlungsteam zu führen – nicht,
  professionelle Versorgung zu ersetzen.

### E5. Consent screen title

- **Shown:** consent step, title (`Features/Onboarding/ConsentView.swift:14`).
- **English:** Ready when you are
- **German:** Wenn du so weit bist

### E6. Consent text

- **Shown:** consent step, the text above the button (`ConsentView.swift:18`). This is the text the
  user consents to.
- **English:** To use OpenEndo, you consent to it processing the health information you log on this
  device, and — if you turn on sync — in your own private iCloud. Nothing is processed until you tap
  the button below, and you can withdraw your consent at any time in Settings.
- **German:** Um OpenEndo zu nutzen, willigst du ein, dass die App die Gesundheitsdaten, die du
  einträgst, auf diesem Gerät verarbeitet und – wenn du die Synchronisierung einschaltest – in deiner
  eigenen privaten iCloud. Es wird nichts verarbeitet, bis du auf die Schaltfläche unten tippst, und du
  kannst deine Einwilligung jederzeit in den Einstellungen widerrufen.

### E7. Consent button

- **Shown:** consent step, the only control that grants consent (`ConsentView.swift:27`).
- **English:** I consent
- **German:** Ich willige ein

### E8. Privacy policy

- **Shown:** `Content/PrivacyPolicyText.swift` (`PrivacyPolicyText.body`), rendered by
  `Features/Privacy/PrivacyPolicyView.swift`; reachable from onboarding and from Settings. `%@` is the
  contact address in `PrivacyPolicyText`.
- **English:**

  > Your privacy is the whole point.
  >
  > Where your data lives
  > Everything you log in OpenEndo is stored on-device. If you turn on sync, your data is kept only in
  > your own private iCloud account — the same private storage your iPhone backups use. Apple cannot
  > read it, and neither can we.
  >
  > No servers, no accounts
  > OpenEndo has no servers of its own. There is no account to create and no login. Your health data
  > never travels to any backend we operate, because we do not operate one.
  >
  > No third-party sharing, no analytics
  > There is no third-party sharing of your data and no third-party analytics or advertising. We do not
  > embed tracking SDKs. We do not sell, rent, or share your information with anyone.
  >
  > Who is responsible
  > This app is built by an independent developer, who is the data controller for the purposes of
  > data-protection law. You can get in touch at %@.
  >
  > Your control
  > You give explicit consent before any health data is processed, and you can withdraw that consent at
  > any time in Settings. Because your data lives on your device and in your private iCloud, you stay
  > in control of it.

- **German:**

  > Deine Privatsphäre steht im Mittelpunkt.
  >
  > Wo deine Daten liegen
  > Alles, was du in OpenEndo einträgst, wird auf deinem Gerät gespeichert. Wenn du die
  > Synchronisierung einschaltest, liegen deine Daten ausschließlich in deinem eigenen privaten
  > iCloud-Account – demselben privaten Speicher, den auch deine iPhone-Backups nutzen. Apple kann sie
  > nicht lesen, und wir auch nicht.
  >
  > Keine Server, keine Konten
  > OpenEndo hat keine eigenen Server. Es gibt kein Konto zum Anlegen und keine Anmeldung. Deine
  > Gesundheitsdaten gelangen nie zu einem von uns betriebenen Backend, denn wir betreiben keines.
  >
  > Keine Weitergabe an Dritte, keine Analysedienste
  > Deine Daten werden nicht an Dritte weitergegeben, und es gibt keine Analyse- oder Werbedienste von
  > Dritten. Wir binden keine Tracking-SDKs ein. Wir verkaufen und vermieten deine Informationen nicht
  > und teilen sie mit niemandem.
  >
  > Wer verantwortlich ist
  > Diese App wird von einer unabhängigen Einzelperson entwickelt. Sie ist im Sinne des
  > Datenschutzrechts die für die Datenverarbeitung verantwortliche Stelle. Du erreichst sie unter %@.
  >
  > Deine Kontrolle
  > Du gibst deine ausdrückliche Einwilligung, bevor Gesundheitsdaten verarbeitet werden, und du kannst
  > diese Einwilligung jederzeit in den Einstellungen widerrufen. Da deine Daten auf deinem Gerät und
  > in deiner privaten iCloud liegen, behältst du die Kontrolle darüber.

### E9. PDF report footer (`l10n:legal-exempt`)

- **Shown:** footer of every page of the PDF report (`Features/Report/ReportCopy.swift:146`, drawn in
  `ReportPDFRenderer.swift:431`).
- **English:** Self-tracked, not diagnostic · OpenEndo
- **German:** Selbstbeobachtung, keine Diagnose · OpenEndo

## 3. German compared with English (editorial, not legal advice)

All nine German texts use "du", as the glossary requires (`l10n/glossary.json`, register DE "du").
No entry switches to "Sie".

| Entry | Finding |
|---|---|
| E1 | No difference found. |
| E2 | **D1.** "to slowly make sense of your own patterns" became "nach und nach deine eigenen Muster zu **verstehen**". "Make sense of" is an attempt; "verstehen" states the result. Slightly stronger in German. **D2.** German fixes the grammatical gender of the two placeholders ("deine %1$@", "deinen %2$@"). That is correct only if every German bleeding word is feminine or plural and every cycle word is masculine. Check the German terminology options in the catalog; this is a grammar point, not a legal one. |
| E3 | **D3.** English is an invitation ("Read how your data stays private"); German is a statement ("So bleiben deine Daten privat"). The meaning is close; the German reads as an assertion that the data stays private. |
| E4 | **D4.** "informational" became "informatives". In German "informativ" means "rich in information"; the English means "for information only". A closer wording would be along the lines of "dient nur der Information". The reviewer decides. **D5.** "It is not medical advice" became "Es ist keine medizinische Beratung" (close; "ersetzt keine ärztliche Beratung" is the more common German formula, but it says something slightly different). **D6.** "does not diagnose, treat, cure, or prevent any condition" became "diagnostiziert, behandelt, heilt und verhindert keine Erkrankung": "or" became "und" (same meaning under the negation) and "condition" became "Erkrankung" (disease), which is narrower than "condition". **D7.** "your clinician" became "deinem Behandlungsteam" (glossary-approved, neutral); "professional care" became "professionelle Versorgung". No change of meaning found. "Medizinprodukt" is the correct legal term for "medical device". |
| E5 | No difference found (German is a sentence fragment, as in English). |
| E6 | **D8.** English "you consent to **it** processing" became "dass **die App** ... verarbeitet": same meaning. **D9.** The clause "und – wenn du die Synchronisierung einschaltest – in deiner eigenen privaten iCloud" has no verb of its own, as in English; it reads as "processes ... in your iCloud". Neither language says "stored" or "synchronised" there. Same in both, so not a translation gap, but the reviewer may want it clearer in both. **D10.** Terms: "consent" is "einwilligen / Einwilligung", "withdraw" is "widerrufen". These are the GDPR terms (Art. 7). **D11.** "health information" became "Gesundheitsdaten" (the GDPR term, Art. 9). No omission found. |
| E7 | No difference found. "Ich willige ein" is the explicit first-person form. |
| E8 | **D12.** Opening line: "Your privacy is the whole point." became "Deine Privatsphäre steht im Mittelpunkt." Weaker rhetoric, no legal content. **D13.** "stored on-device" became "auf **deinem** Gerät gespeichert": same. **D14.** "kept **only** in your own private iCloud account" became "liegen ... **ausschließlich** in deinem ... iCloud-Account". Faithful, but in **both** languages the sentence can be read as "only in iCloud and no longer on the device", while the data is on the device as well. Applies to both languages. **D15.** "This app is built by an independent **developer**" became "von einer unabhängigen **Einzelperson** entwickelt". German adds that the developer is a single natural person; English does not say that. **D16.** "data controller" became "die für die Datenverarbeitung verantwortliche Stelle". The term of the German GDPR text is "Verantwortlicher"; "verantwortliche Stelle" is the wording of the old Federal Data Protection Act. Meaning is the same, the term is dated. **D17.** "You can get in touch at %@" became "Du erreichst sie unter %@": same. **D18.** "We do not sell, rent, or share your information with anyone" became "Wir verkaufen und vermieten deine Informationen nicht und teilen sie mit niemandem": same. **D19.** "no third-party analytics or advertising" became "keine Analyse- oder Werbedienste von Dritten": same. **D20.** Section headings: "No third-party sharing, no analytics" became "Keine Weitergabe an Dritte, keine Analysedienste": same. No omitted or added section; both have the same six blocks in the same order. |
| E9 | **D21.** "Self-tracked" (how the data came about) became "Selbstbeobachtung" (a noun, "self-observation"); "not diagnostic" became "keine Diagnose" ("no diagnosis"). The store copy in `docs/store/app-store-copy.md` uses "selbst erfasst, nicht diagnostisch" for the same notice. Two German wordings for one notice. |

Summary: no German text omits a statement of the English one, and none adds a promise about data
handling. The differences are of wording (D4, D6, D16, D21), of one added fact (D15), of strength (D1,
D3), and of two points that are unclear in both languages (D9, D14).

## 4. Open questions for the reviewer (not translation issues)

- **Q1. Binding language.** Which version governs if English and German differ: both equal, German,
  or English? Open since the milestone was planned (`.planning/REQUIREMENTS.md`, "Open Decisions").
  Neither text says so today.
- **Q2. Identity of the controller.** Both policies name "an independent developer" and a contact
  address, but no name and no postal address. GDPR Art. 13(1)(a) asks for the identity and contact
  details of the controller. Is the current wording enough?
- **Q3. Imprint.** Does the app, its website or its App Store page need an imprint under German law
  (Impressum, § 5 DDG), and if so where?
- **Q4. Art. 13 content.** The policy has no section on: purposes and legal basis (explicit consent,
  Art. 9(2)(a) and Art. 6(1)(a) GDPR), storage period and deletion, the data subject rights (access,
  rectification, erasure, restriction, portability), the right to complain to a supervisory authority,
  and the effect of withdrawing consent on earlier processing. Which of these are required for an app
  whose developer never receives the data?
- **Q5. Apple as a recipient.** With sync on, data is stored in the user's private iCloud database,
  which Apple operates. The policy says "Apple cannot read it". Is that statement accurate as written
  for a CloudKit private database when the user has not turned on Advanced Data Protection, and does
  Apple have to be named as processor or recipient, including transfer to a third country? This is a
  question of fact as much as of law and applies to English and German alike.
- **Q6. Apple Health.** The app can read cycle, sleep, workout and nutrition data from Apple Health
  (read-only, optional). Neither policy text names Apple Health or these data types. The consent text
  speaks of "the health information you log", which does not obviously cover imported data. Should
  both be extended?
- **Q7. Apple Health permission texts.** The two German texts in `InfoPlist.xcstrings` make privacy
  statements ("bleiben auf deinem Gerät und in deiner privaten iCloud") but carry no review note.
  Should they be part of the review? Suggested: yes.
- **Q8. Record of the consent.** Requirement LEGL-01 says the app records which consent text version
  and language the user accepted. **The code does not do that.** `Sources/EndoApp/Consent/ConsentStore.swift`
  stores one value, the date of consent (`consent.grantedAt` in `UserDefaults`), and deletes it on
  withdrawal. There is no text version, no language, and no record of a withdrawal. Is a version and
  language record needed to demonstrate consent (Art. 7(1) GDPR), and must users consent again when
  the text changes?
- **Q9. What withdrawal does.** The texts say consent can be withdrawn in Settings. They do not say
  what happens to the data already stored on the device and in iCloud. Should they?
- **Q10. Age.** Neither text mentions a minimum age or consent by a holder of parental
  responsibility (Art. 8 GDPR; the App Store rating is 12+).
- **Q11. Hosted policy.** The hosted policy is English only, and it is the URL given to the App Store.
  Does a German hosted version have to exist once the app is offered in German?
- **Q12. Android.** The Android text is separate, English only, and says "Endo-App" where the app is
  called OpenEndo. It needs its own review before a Play release and before any German Android
  version.
- **Q13. Disclaimer.** Is the German disclaimer (E4) sufficient to support the position that the app
  is not a medical device under the MDR, given what the app shows (patterns, associations, a notice
  when recent entries resemble earlier harder weeks)? That is a regulatory question beyond wording.

## 5. Reviewer checklist

- [ ] Read E1 to E9 in German next to the English source.
- [ ] Decide each numbered difference D1 to D21: accept as is, or give the new German wording.
- [ ] Where a point applies to both languages (D9, D14), give the English wording too.
- [ ] Answer Q1 to Q13, or mark which are outside the scope of this review.
- [ ] Confirm the GDPR terms: Einwilligung, Widerruf, Gesundheitsdaten, Verantwortlicher,
      Medizinprodukt.
- [ ] Confirm the consent text (E6) and button (E7) meet "explicit" consent for health data.
- [ ] Confirm the disclaimer (E4) and the report footer (E9) in German.
- [ ] Decide whether the Apple Health permission texts are in scope (Q7) and review them if so.
- [ ] State the scope of the review in the table below (which entries, which questions).
- [ ] Fill in the sign-off table yourself.

## 6. Review record

To be filled in by the reviewer. A name is entered by the reviewer themself, never on their behalf.
An empty table means: not reviewed.

| Reviewer (name, entered by the reviewer) | Role and qualification | Date | Scope (entries, questions) | Result (approved / approved with changes / not approved) | Notes |
|---|---|---|---|---|---|
| | | | | | |

Native-speaker review of the German wording (separate from the legal review, LEGL-03):

| Reviewer (name, entered by the reviewer) | Date | Scope | Result |
|---|---|---|---|
| | | | |

## 7. After the review: removing the notes

Only after section 6 holds a completed legal review that covers an entry:

1. Apply the wording changes the reviewer asked for, in
   `Sources/EndoApp/Resources/Localizable.xcstrings` (German `value` of the entry). If the English
   changes too, the English text is the catalog key and lives in the Swift source
   (`ConsentView.swift`, `OnboardingView.swift`, `Disclaimer.swift`, `PrivacyPolicyText.swift`,
   `ReportCopy.swift`): change it there, then run `./scripts/l10n-sync.sh` (it builds the app and
   lets `xcstringstool sync` add the new key and mark the old one stale; optional argument: a
   simulator destination), move the German text and the comment to the new key and delete the stale
   one. Rules: `l10n/README.md`.
2. If the English policy text changed, run `./scripts/sync-privacy.sh` and commit `docs/privacy.md`.
3. Edit the `comment` of each reviewed entry in the catalog:
   - E1, E2, E3, E5, E6, E7, E8: the comment is exactly
     `Legal text: have it reviewed before release.` Replace it with a note that records the review,
     for example `Legal text: reviewed <date>, see .planning/legal/german-legal-review.md.`
   - E4 and E9: the comment starts with `l10n:legal-exempt: ...` and ends with
     `Legal text: have it reviewed before release.` Replace only that last sentence. **Keep the
     `l10n:legal-exempt` prefix**: `L10nCatalogTests` relies on it to skip these two entries in the
     forbidden-terms scan.
   Entries the review did not cover keep their note.
4. Check that no note is left by mistake:
   `grep -c "have it reviewed" Sources/EndoApp/Resources/Localizable.xcstrings` (0 when all nine are
   done).
5. Run `./scripts/l10n-sync.sh` (the catalog must show no new and no stale key) and
   `./scripts/sync-privacy.sh --check`.
6. Run the iOS unit tests: `xcodegen generate`, then
   `xcodebuild test -scheme EndoApp -destination 'platform=iOS Simulator,name=<simulator>' CODE_SIGNING_ALLOWED=NO -skip-testing:EndoAppUITests`
   (`L10nCatalogTests`, `PrivacyPolicyTests` and the copy audit must pass).
7. Update this file: status line at the top, section 6, and what was changed. Update the "Known
   limits" entry in `.planning/quick/261212-deu-german-ios/261212-deu-SUMMARY.md` ("Legal texts are a
   draft") and the matching rows in `.planning/STATE.md` and `.planning/REQUIREMENTS.md` (LEGL-01,
   LEGL-03).
8. Only then can issue #57 be closed. Changed consent or policy wording ships with the next app
   release; whether users have to consent again is Q8.

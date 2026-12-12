// Quick 261212-dar — positive affirmations.
//
// A small, curated set of first-person statements, one shown per day on Home.
//
// WHAT THESE ARE NOT (the medical-device line, Pitfall 5): not advice, not a promise, not a claim
// about health. Each line is something a person may say to themself — acknowledging pain, permission
// to rest, self-worth that does not depend on output. None tells the reader what to do, none says a
// symptom gets better, none names a condition. `WellbeingCopyAuditTests` enforces that against ALL
// four `ClaimsPolicy` lists (medical-purpose verbs, gendered tokens, imperatives, alarmist terms).
// Those are case-insensitive SUBSTRING scans, so ordinary words are off the table here too: "there",
// "other", "together" (contain "her"), "because", "pause" (contain "use"), "finished" (contains
// "she"), "still" is fine but "willing" is not (contains "will").
//
// SELECTION: deterministic by calendar day — the same line all day, a different one tomorrow, no
// stored state. "Show a different one" steps through the list for the current view only.
import Foundation

enum Affirmations {
    /// The curated lines. Order matters only in that the day index walks it.
    static let all: [String] = [
        String(localized: "My pain is real, and so am I."),
        String(localized: "Resting is a way of caring for my body."),
        String(localized: "I am allowed to go slowly today."),
        String(localized: "My worth is not measured by what I get done."),
        String(localized: "I know my body better than anyone."),
        String(localized: "My small steps still count."),
        String(localized: "It is okay for me to ask for help."),
        String(localized: "I can be gentle with myself today."),
        String(localized: "This moment is hard, and it is not all of me."),
        String(localized: "I am more than my symptoms."),
        String(localized: "My feelings make sense."),
        String(localized: "I am doing what I can with the energy I have."),
        String(localized: "Saying no is one way I care for myself."),
        String(localized: "I am patient with my body as it finds its rhythm."),
        String(localized: "A slow day is still a day I lived."),
        String(localized: "I deserve comfort and kindness."),
        String(localized: "My body and I are on the same side."),
        String(localized: "I am learning what helps me, one day at a time."),
        String(localized: "My today can look different from my yesterday."),
        String(localized: "I am not alone in this."),
        String(localized: "My needs matter."),
        String(localized: "I notice the good moments, however small."),
        String(localized: "I trust myself to know when to rest."),
        String(localized: "Being kind to myself is never wasted."),
        String(localized: "I am proud of how I carry on."),
        String(localized: "Today I am listening to my body."),
        String(localized: "I can hold both the hard and the hopeful."),
        String(localized: "Every check-in is a small act of care for myself."),
        String(localized: "I am enough, exactly as I am today."),
        String(localized: "Breathing in, breathing out: that is plenty for me now."),
        String(localized: "Good days and hard days both belong to me."),
        String(localized: "I give myself permission to feel what I feel."),
    ]

    /// The line for the calendar day containing `date`, optionally stepped on by `offset`
    /// ("Show a different one"). Stable within a day; total over any `date`/`offset`.
    static func line(for date: Date, offset: Int = 0, calendar: Calendar = .current) -> String {
        let dayNumber = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let count = all.count
        let index = ((dayNumber + offset) % count + count) % count
        return all[index]
    }
}

/// The affirmation card's copy + its preference key.
enum AffirmationCopy {
    static let eyebrow = String(localized: "A thought for today")
    static let showAnother = String(localized: "Show a different one")
    static let settingsToggle = String(localized: "Daily affirmation")
    static let settingsFooter = String(localized: "Shows one short, kind sentence on Home each day.")
    /// `UserDefaults` key for the Home card switch (default: shown).
    static let enabledKey = "affirmations.enabled"

    static var auditableStrings: [String] {
        [eyebrow, showAnother, settingsToggle, settingsFooter]
    }
}

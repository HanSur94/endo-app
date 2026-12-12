// Quick 261212-dar — "more to log for the psyche": the feelings a day can carry.
//
// Pure value type: Foundation only — NO `import SwiftData`, NO `import SwiftUI` (portable + testable).
//
// Backing convention: persisted as `valueRaw` on a `FactorReading` whose `kindRaw` is
// `FactorKind.emotion` — MANY per day, one row per tag, exactly like the food tags. No schema change:
// both columns are the optional strings 1.0 already ships, and a 1.0.x install decodes the unknown
// kind defensively as `.other` and skips the row.
//
// Scope: this sits NEXT TO the 1–5 "overall mood" scale and the "Low mood" symptom, it does not
// replace them. A feeling is a plain word the person picks, never a score and never an assessment —
// there is deliberately no clinical vocabulary here (no "depressed", no "panic").
//
// Copy posture (D-21): every `plainLabel` is audited against the `ClaimsPolicy` substring lists by
// `WellbeingCopyAuditTests`. The audit is a SUBSTRING scan, so e.g. "Insecure" (contains "cure") and
// "Refreshed" (contains "she") are not usable words here.
import Foundation

/// A feeling logged for a day (multi-select). String-backed, CloudKit-safe.
enum EmotionTag: String, CaseIterable, Sendable {
    // Weighing on me
    case sad
    case tearful
    case anxious
    case worried
    case irritable
    case angry
    case frustrated
    case overwhelmed
    case lonely
    case hopeless
    case numb
    case drained
    case selfConscious
    // Lifting me up
    case calm
    case content
    case happy
    case grateful
    case hopeful
    case proud
    case energetic
    case connected
    case relieved

    /// The two groups the picker shows. A grouping for layout only — nothing is scored or summed.
    enum Group: String, CaseIterable, Sendable {
        case heavy
        case light

        var title: String {
            switch self {
            case .heavy: return "Weighing on me"
            case .light: return "Lifting me up"
            }
        }
    }

    var group: Group {
        switch self {
        case .sad, .tearful, .anxious, .worried, .irritable, .angry, .frustrated,
             .overwhelmed, .lonely, .hopeless, .numb, .drained, .selfConscious:
            return .heavy
        case .calm, .content, .happy, .grateful, .hopeful, .proud, .energetic, .connected, .relieved:
            return .light
        }
    }

    /// Short, plain-language label. Audited by `WellbeingCopyAuditTests`.
    var plainLabel: String {
        switch self {
        case .sad:           return "Sad"
        case .tearful:       return "Tearful"
        case .anxious:       return "Anxious"
        case .worried:       return "Worried"
        case .irritable:     return "Irritable"
        case .angry:         return "Angry"
        case .frustrated:    return "Frustrated"
        case .overwhelmed:   return "Overwhelmed"
        case .lonely:        return "Lonely"
        case .hopeless:      return "Hopeless"
        case .numb:          return "Numb / empty"
        case .drained:       return "Emotionally drained"
        case .selfConscious: return "Self-conscious"
        case .calm:          return "Calm"
        case .content:       return "Content"
        case .happy:         return "Happy"
        case .grateful:      return "Grateful"
        case .hopeful:       return "Hopeful"
        case .proud:         return "Proud"
        case .energetic:     return "Energetic"
        case .connected:     return "Connected / supported"
        case .relieved:      return "Relieved"
        }
    }

    /// The tags of one group, in declaration order.
    static func tags(in group: Group) -> [EmotionTag] {
        allCases.filter { $0.group == group }
    }

    /// Defensive decode: an unknown or `nil` raw returns `nil`. There is no catch-all feeling to map
    /// it to, and inventing one would put a word in the person's log they never chose — so a tag from
    /// a newer app version is simply not shown on this one.
    init?(raw: String?) {
        guard let raw, let value = EmotionTag(rawValue: raw) else { return nil }
        self = value
    }
}

/// User-facing copy for the feelings section, shared by the check-in and the day editor.
enum EmotionCopy {
    static let sectionTitle = "Feelings"
    static let footer = "Pick as many as fit. Feelings are logged as they are, with no score."

    static var auditableStrings: [String] {
        [sectionTitle, footer] + EmotionTag.Group.allCases.map(\.title) + EmotionTag.allCases.map(\.plainLabel)
    }
}

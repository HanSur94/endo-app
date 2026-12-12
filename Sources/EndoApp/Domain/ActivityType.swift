// Requirement: LIFE-02 — physical activity logging: type + duration + perceived intensity (D-04).
//
// Pure value type: Foundation only — NO `import SwiftData`, NO `import SwiftUI` (portable + testable).
//
// Activity (LIFE-02) is a small TYPE set + duration (minutes) + intensity (low/med/high). HealthKit
// workouts import later (Phase 9). This enum is just the type axis; minutes + intensity ride
// alongside on the same `.activity` FactorReading.
//
// Copy posture (D-21): neutral, non-diagnostic labels audited by CopyAuditTests.
//
// Robustness (T-03-02): `init(raw:)` decodes defensively — an unknown/corrupt raw maps to `.other`.
import Foundation

/// The small curated set of activity types (D-04). String-backed, CloudKit-safe.
enum ActivityType: String, CaseIterable, Sendable {
    case walking
    case cardio
    case strength
    case yogaStretching
    case other
    /// Climbing / bouldering (quick 261212-dar). Appended after `.other` so the declaration order of the
    /// 1.0 cases — which the Kotlin parity test pins — is untouched.
    case climbing
    // More sports (quick 261212-spo). Appended in this order; the Kotlin enum and its golden file mirror it.
    case running
    case cycling
    case swimming
    case hiking
    case pilates
    case pelvicFloor
    case dancing
    case teamSports
    case racketSports
    case martialArts
    case horseRiding
    case winterSports
    case waterSports

    /// Short, plain-language, non-diagnostic label. Audited by CopyAuditTests.
    var plainLabel: String {
        switch self {
        case .walking:        return String(localized: "Walking")
        case .cardio:         return String(localized: "Cardio")
        case .strength:       return String(localized: "Strength")
        case .yogaStretching: return String(localized: "Yoga / stretching")
        case .other:          return String(localized: "Something else")
        case .climbing:       return String(localized: "Climbing / bouldering")
        case .running:        return String(localized: "Running")
        case .cycling:        return String(localized: "Cycling")
        case .swimming:       return String(localized: "Swimming")
        case .hiking:         return String(localized: "Hiking")
        case .pilates:        return String(localized: "Pilates")
        case .pelvicFloor:    return String(localized: "Pelvic floor exercises")
        case .dancing:        return String(localized: "Dancing")
        case .teamSports:     return String(localized: "Team sports")
        case .racketSports:   return String(localized: "Racket sports")
        case .martialArts:    return String(localized: "Martial arts")
        case .horseRiding:    return String(localized: "Horse riding")
        case .winterSports:   return String(localized: "Skiing / snowboarding")
        case .waterSports:    return String(localized: "Rowing / paddling")
        }
    }

    /// The order the pickers show: everyday movement first, then gym and studio, then sports, and
    /// "Something else" last. `allCases` keeps the persisted declaration order, where every case added
    /// after 1.0 had to be appended after `.other`. A unit test checks that this is a permutation of
    /// `allCases`, so a new case cannot be forgotten here.
    static let pickerOrder: [ActivityType] = [
        .walking, .hiking, .running, .cycling, .swimming,
        .cardio, .strength, .yogaStretching, .pilates, .pelvicFloor,
        .dancing, .climbing, .teamSports, .racketSports, .martialArts,
        .horseRiding, .winterSports, .waterSports,
        .other,
    ]

    /// Defensive decode (T-03-02): an unknown or `nil` raw maps to `.other`, never crashes.
    init(raw: String?) {
        if let raw, let value = ActivityType(rawValue: raw) {
            self = value
        } else {
            self = .other
        }
    }
}

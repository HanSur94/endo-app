// Quick 261212-dar — a companion avatar to choose, with more to unlock.
//
// Pure value type: Foundation only — NO `import SwiftData`, NO `import SwiftUI` (portable + testable).
//
// UNLOCKING IS DERIVED, NOT STORED: an avatar is unlocked when the person's `LoggingProgress` meets
// its requirement. Requirements use only figures that never go down through NOT logging — the total
// number of logged days and the LONGEST run — so a rest day, or a rough week, never takes a
// companion away again. (Deleting logged days can lower the total; `resolved` then falls back to the
// starter instead of showing a companion that is no longer unlocked.)
//
// The only thing persisted is the CHOICE (`AvatarPreference`, device-local `UserDefaults`, like the
// reminder and terminology preferences) — it is a display preference, not health data.
//
// The picture is the platform emoji: no bundled artwork, no licence to track, and it renders in the
// system's own style in light and dark.
import Foundation

/// A selectable companion. String-backed for the stored preference.
enum Avatar: String, CaseIterable, Sendable, Identifiable {
    case sheep
    case goat
    case cow
    case chicken
    case duck
    case rabbit
    case pig
    case cat
    case dog
    case horse
    case donkey
    case alpaca
    case hedgehog
    case fox
    case owl
    case unicorn

    var id: String { rawValue }

    /// What unlocks an avatar.
    enum Requirement: Equatable, Sendable {
        /// Available from the first launch.
        case starter
        /// A number of logged days in total.
        case totalDays(Int)
        /// A longest run of consecutive logged days.
        case streak(Int)
    }

    /// The companion everyone starts with — and the fallback for a missing or locked choice.
    static let starter: Avatar = .sheep

    var emoji: String {
        switch self {
        case .sheep:    return "🐑"
        case .goat:     return "🐐"
        case .cow:      return "🐄"
        case .chicken:  return "🐔"
        case .duck:     return "🦆"
        case .rabbit:   return "🐇"
        case .pig:      return "🐖"
        case .cat:      return "🐈"
        case .dog:      return "🐕"
        case .horse:    return "🐎"
        case .donkey:   return "🫏"
        case .alpaca:   return "🦙"
        case .hedgehog: return "🦔"
        case .fox:      return "🦊"
        case .owl:      return "🦉"
        case .unicorn:  return "🦄"
        }
    }

    var name: String {
        switch self {
        case .sheep:    return "Sheep"
        case .goat:     return "Goat"
        case .cow:      return "Cow"
        case .chicken:  return "Chicken"
        case .duck:     return "Duck"
        case .rabbit:   return "Rabbit"
        case .pig:      return "Pig"
        case .cat:      return "Cat"
        case .dog:      return "Dog"
        case .horse:    return "Horse"
        case .donkey:   return "Donkey"
        case .alpaca:   return "Alpaca"
        case .hedgehog: return "Hedgehog"
        case .fox:      return "Fox"
        case .owl:      return "Owl"
        case .unicorn:  return "Unicorn"
        }
    }

    /// The ladder. Totals carry it (they only ever grow with logging); a few rungs reward a longer run.
    var requirement: Requirement {
        switch self {
        case .sheep:    return .starter
        case .goat:     return .totalDays(3)
        case .cow:      return .totalDays(7)
        case .chicken:  return .streak(3)
        case .duck:     return .totalDays(14)
        case .rabbit:   return .streak(7)
        case .pig:      return .totalDays(21)
        case .cat:      return .totalDays(30)
        case .dog:      return .streak(14)
        case .horse:    return .totalDays(45)
        case .donkey:   return .totalDays(60)
        case .alpaca:   return .streak(30)
        case .hedgehog: return .totalDays(90)
        case .fox:      return .totalDays(120)
        case .owl:      return .streak(60)
        case .unicorn:  return .totalDays(180)
        }
    }

    func isUnlocked(with progress: LoggingProgress) -> Bool {
        switch requirement {
        case .starter:              return true
        case .totalDays(let days):  return progress.totalDays >= days
        case .streak(let days):     return progress.longestStreak >= days
        }
    }

    /// How far along the requirement is, as (reached, needed). `nil` for the starter.
    func progressCount(with progress: LoggingProgress) -> (reached: Int, needed: Int)? {
        switch requirement {
        case .starter:              return nil
        case .totalDays(let days):  return (min(progress.totalDays, days), days)
        case .streak(let days):     return (min(progress.longestStreak, days), days)
        }
    }

    /// The requirement in words, e.g. "7 logged days" / "7 days in a row".
    var requirementText: String {
        switch requirement {
        case .starter:              return AvatarCopy.starter
        case .totalDays(let days):  return "\(days) logged days"
        case .streak(let days):     return "\(days) days in a row"
        }
    }

    /// Every avatar the progress unlocks, in ladder order.
    static func unlocked(with progress: LoggingProgress) -> [Avatar] {
        allCases.filter { $0.isUnlocked(with: progress) }
    }

    /// The avatar to SHOW for a stored choice: the choice when it decodes and is unlocked, otherwise
    /// the starter. Never returns a locked companion.
    static func resolved(storedRaw: String?, progress: LoggingProgress) -> Avatar {
        guard let storedRaw, let choice = Avatar(rawValue: storedRaw), choice.isUnlocked(with: progress)
        else { return starter }
        return choice
    }
}

/// `UserDefaults` keys for the avatar preference (device-local display preference, not synced).
enum AvatarPreference {
    /// The chosen `Avatar.rawValue`.
    static let selectedKey = "avatar.selected"
    /// How many unlocked avatars the person has already seen in the picker — drives the
    /// "New companion" hint. Starts at 1 (the starter).
    static let seenUnlockedCountKey = "avatar.seenUnlockedCount"
}

/// User-facing avatar copy. Audited by `WellbeingCopyAuditTests`.
enum AvatarCopy {
    static let pickerTitle = "Companions"
    static let starter = "With you from day one"
    static let selected = "selected"
    static let locked = "locked"
    static let intro =
        "Pick a companion for your home screen. More join as your logged days add up — and one that has joined stays."

    /// "3 of 7" progress toward a locked companion.
    static func progress(reached: Int, needed: Int) -> String { "\(reached) of \(needed)" }

    static var auditableStrings: [String] {
        [pickerTitle, starter, selected, locked, intro, progress(reached: 3, needed: 7)]
            + Avatar.allCases.map(\.requirementText)
    }
}

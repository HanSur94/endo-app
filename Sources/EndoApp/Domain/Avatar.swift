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
// The picture is a bundled illustration (`imageName`, one image set per companion in
// `Assets.xcassets/Companions`). The artwork was drawn on a pen.dev board from one shared style
// prompt (`design/companions/README.md`; vector masters in `design/companions/svg`), so the set
// reads as one family and sits well on the petal badge in light and dark.
import Foundation

/// A selectable companion. String-backed for the stored preference.
///
/// Only companions whose illustration is in the asset catalog are cases. Seven more are laid out on
/// the design board and wait for their artwork: squirrel (5 days in a row), pig (21 logged days),
/// donkey (60), otter (75), alpaca (30 days in a row), capybara (105) and unicorn (180). The ladder
/// below already leaves their rungs free, so adding them later moves no existing requirement.
enum Avatar: String, CaseIterable, Sendable, Identifiable {
    case sheep
    case goat
    case chick
    case cow
    case chicken
    case hamster
    case duck
    case rabbit
    case cat
    case dog
    case deer
    case horse
    case redPanda
    case hedgehog
    case fox
    case owl
    case koala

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

    /// The image set that pictures this companion (`Assets.xcassets/Companions`).
    var imageName: String { "companion-\(rawValue)" }

    var name: String {
        switch self {
        case .sheep:    return String(localized: "Sheep")
        case .goat:     return String(localized: "Goat")
        case .chick:    return String(localized: "Chick")
        case .cow:      return String(localized: "Cow")
        case .chicken:  return String(localized: "Chicken")
        case .hamster:  return String(localized: "Hamster")
        case .duck:     return String(localized: "Duck")
        case .rabbit:   return String(localized: "Rabbit")
        case .cat:      return String(localized: "Cat")
        case .dog:      return String(localized: "Dog")
        case .deer:     return String(localized: "Fawn")
        case .horse:    return String(localized: "Horse")
        case .redPanda: return String(localized: "Red panda")
        case .hedgehog: return String(localized: "Hedgehog")
        case .fox:      return String(localized: "Fox")
        case .owl:      return String(localized: "Owl")
        case .koala:    return String(localized: "Koala")
        }
    }

    /// The ladder. Totals carry it (they only ever grow with logging); a few rungs reward a longer run.
    var requirement: Requirement {
        switch self {
        case .sheep:    return .starter
        case .goat:     return .totalDays(3)
        case .chick:    return .totalDays(5)
        case .cow:      return .totalDays(7)
        case .chicken:  return .streak(3)
        case .hamster:  return .totalDays(10)
        case .duck:     return .totalDays(14)
        case .rabbit:   return .streak(7)
        case .cat:      return .totalDays(30)
        case .dog:      return .streak(14)
        case .deer:     return .totalDays(38)
        case .horse:    return .totalDays(45)
        case .redPanda: return .streak(21)
        case .hedgehog: return .totalDays(90)
        case .fox:      return .totalDays(120)
        case .owl:      return .streak(60)
        case .koala:    return .totalDays(150)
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
        case .totalDays(let days):  return String(localized: "\(days) logged days")
        case .streak(let days):     return String(localized: "\(days) days in a row")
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
    static let pickerTitle = String(localized: "Companions")
    static let starter = String(localized: "With you from day one")
    static let selected = String(localized: "selected")
    static let locked = String(localized: "locked")
    static let intro = String(
        localized: "Pick a companion for your home screen. More join as your logged days add up — and one that has joined stays.")

    /// "3 of 7" progress toward a locked companion.
    static func progress(reached: Int, needed: Int) -> String {
        String(localized: "\(reached) of \(needed)")
    }

    static var auditableStrings: [String] {
        [pickerTitle, starter, selected, locked, intro, progress(reached: 3, needed: 7)]
            + Avatar.allCases.map(\.requirementText)
    }
}

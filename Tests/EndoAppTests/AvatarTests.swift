// Quick 261212-dar — companion avatars: the unlock ladder and the resolved display choice.
import Testing
import Foundation
import UIKit
@testable import EndoApp

@Suite("Companion avatars")
struct AvatarTests {

    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private var today: Date { utc.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12))! }

    /// `count` consecutive logged days ending today.
    private func run(_ count: Int) -> LoggingProgress {
        let dates = (0..<count).compactMap { utc.date(byAdding: .day, value: -$0, to: today) }
        return LoggingProgress(dates: dates, today: today, calendar: utc)
    }

    /// `count` logged days, every OTHER day — a total without any run longer than 1.
    private func scattered(_ count: Int) -> LoggingProgress {
        let dates = (0..<count).compactMap { utc.date(byAdding: .day, value: -2 * $0, to: today) }
        return LoggingProgress(dates: dates, today: today, calendar: utc)
    }

    @Test func aNewInstall_hasExactlyTheStarter() {
        #expect(Avatar.unlocked(with: .empty) == [.sheep])
        #expect(Avatar.starter == .sheep)
        #expect(Avatar.sheep.requirement == .starter)
    }

    @Test func totals_unlockWithoutAnyRun() {
        let progress = scattered(7)
        #expect(progress.longestStreak == 1)
        #expect(Avatar.goat.isUnlocked(with: progress))      // 3 logged days
        #expect(Avatar.cow.isUnlocked(with: progress))       // 7 logged days
        #expect(!Avatar.chicken.isUnlocked(with: progress))  // needs a 3-day run
        #expect(!Avatar.duck.isUnlocked(with: progress))     // needs 14 logged days
    }

    @Test func aRun_unlocksTheRunCompanions() {
        #expect(!Avatar.chicken.isUnlocked(with: run(2)))
        #expect(Avatar.chicken.isUnlocked(with: run(3)))
        #expect(Avatar.rabbit.isUnlocked(with: run(7)))
        #expect(!Avatar.dog.isUnlocked(with: run(13)))
        #expect(Avatar.dog.isUnlocked(with: run(14)))
        #expect(!Avatar.squirrel.isUnlocked(with: run(4)))
        #expect(Avatar.squirrel.isUnlocked(with: run(5)))
        #expect(!Avatar.alpaca.isUnlocked(with: run(29)))
        #expect(Avatar.alpaca.isUnlocked(with: run(30)))
    }

    /// The last rung: a companion that needs every one of 180 logged days.
    @Test func theLastCompanion_joinsAt180LoggedDays() {
        #expect(!Avatar.unicorn.isUnlocked(with: scattered(179)))
        #expect(Avatar.unicorn.isUnlocked(with: scattered(180)))
        #expect(Avatar.allCases.last == .unicorn)
    }

    // The requirement is the LONGEST run, so a companion earned by a run stays after the run ends.
    @Test func aCompanionEarnedByARun_staysWhenTheRunEnds() {
        let old = (10..<17).compactMap { utc.date(byAdding: .day, value: -$0, to: today) }   // 7-day run, long over
        let progress = LoggingProgress(dates: old, today: today, calendar: utc)
        #expect(progress.currentStreak == 0)
        #expect(Avatar.rabbit.isUnlocked(with: progress))
    }

    @Test func everyCompanionIsReachable_andTheLadderOnlyGrows() {
        #expect(Avatar.unlocked(with: run(180)).count == Avatar.allCases.count)
        var previous: Set<Avatar> = []
        for days in 0...180 {
            let now = Set(Avatar.unlocked(with: run(days)))
            #expect(previous.isSubset(of: now), "Logging one more day must never lock a companion (day \(days)).")
            previous = now
        }
    }

    @Test func resolved_neverShowsALockedOrUnknownCompanion() {
        #expect(Avatar.resolved(storedRaw: nil, progress: .empty) == .sheep)
        #expect(Avatar.resolved(storedRaw: "dragon", progress: run(180)) == .sheep)
        #expect(Avatar.resolved(storedRaw: Avatar.cow.rawValue, progress: run(2)) == .sheep)   // not unlocked (yet / any more)
        #expect(Avatar.resolved(storedRaw: Avatar.cow.rawValue, progress: run(7)) == .cow)
    }

    @Test func progressCount_isClampedToTheRequirement() {
        #expect(Avatar.sheep.progressCount(with: run(5)) == nil)
        let cow = Avatar.cow.progressCount(with: run(3))
        #expect(cow?.reached == 3 && cow?.needed == 7)
        let goat = Avatar.goat.progressCount(with: run(50))
        #expect(goat?.reached == 3 && goat?.needed == 3)
    }

    @Test func names_areDistinctAndNonEmpty() {
        #expect(Avatar.allCases.count == 24)
        #expect(Set(Avatar.allCases.map(\.name)).count == Avatar.allCases.count)
        for avatar in Avatar.allCases {
            #expect(!avatar.name.isEmpty && !avatar.requirementText.isEmpty)
        }
    }

    /// Every companion has its illustration in the asset catalog — a missing image set would show an
    /// empty badge.
    @Test func everyCompanion_hasItsIllustration() {
        for avatar in Avatar.allCases {
            #expect(UIImage(named: avatar.imageName) != nil, "Missing image set \(avatar.imageName)")
        }
    }

    /// No two companions share a requirement, so each rung of the ladder brings exactly one.
    @Test func requirements_areDistinct() {
        let described = Avatar.allCases.map(\.requirementText)
        #expect(Set(described).count == described.count)
    }
}

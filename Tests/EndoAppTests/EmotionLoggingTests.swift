// Quick 261212-dar — feelings round-trip through the Repository on the EXISTING FactorReading model
// (no schema change), stay out of the insights snapshot, and go when the day is deleted.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("Feelings logging")
struct EmotionLoggingTests {

    private func makeRepo() throws -> (SwiftDataRepository, ModelContext) {
        let container = try makeModelContainer(inMemory: true)
        let ctx = ModelContext(container)
        return (SwiftDataRepository(context: ctx), ctx)
    }

    private let day = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func feelings_roundTrip_inDeclarationOrder() throws {
        let (repo, _) = try makeRepo()
        try repo.setEmotions([.hopeful, .sad, .anxious], on: day)

        let fd = try #require(try repo.factorDays().first)
        #expect(fd.emotions == [.sad, .anxious, .hopeful])
    }

    @Test func reSaving_replaces_andDuplicatesCollapse() throws {
        let (repo, ctx) = try makeRepo()
        try repo.setEmotions([.sad, .tearful], on: day)
        try repo.setEmotions([.calm, .calm, .calm], on: day)

        let fd = try #require(try repo.factorDays().first)
        #expect(fd.emotions == [.calm])
        let rows = try ctx.fetch(FetchDescriptor<CurrentSchema.FactorReading>())
        #expect(rows.count == 1, "One row per distinct feeling — a re-save must not accumulate.")
        #expect(rows.first?.kindRaw == "emotion")
        #expect(rows.first?.valueRaw == "calm")
    }

    // Absence is honest: clearing leaves NO row, so the day carries no feelings at all.
    @Test func anEmptySelection_clears() throws {
        let (repo, ctx) = try makeRepo()
        try repo.setEmotions([.lonely], on: day)
        try repo.setEmotions([], on: day)

        #expect(try ctx.fetch(FetchDescriptor<CurrentSchema.FactorReading>()).isEmpty)
        #expect(try repo.factorDays().isEmpty)
    }

    @Test func feelings_doNotDisturbTheOtherFactors() throws {
        let (repo, _) = try makeRepo()
        try repo.setMood(2, on: day)
        try repo.setFood(tags: [.caffeine], freeText: nil, on: day)
        try repo.setEmotions([.overwhelmed], on: day)
        try repo.setEmotions([.relieved], on: day)

        let fd = try #require(try repo.factorDays().first)
        #expect(fd.mood == 2)
        #expect(fd.foodTags == [.caffeine])
        #expect(fd.emotions == [.relieved])
    }

    // A tag written by a NEWER app version is not shown — and never mapped onto another feeling.
    @Test func anUnknownTag_isDropped_notRemapped() throws {
        let (repo, ctx) = try makeRepo()
        ctx.insert(CurrentSchema.FactorReading(occurredOn: day, kindRaw: "emotion", valueRaw: "a_feeling_from_the_future"))
        ctx.insert(CurrentSchema.FactorReading(occurredOn: day, kindRaw: "emotion", valueRaw: "proud"))
        try ctx.save()

        let fd = try #require(try repo.factorDays().first)
        #expect(fd.emotions == [.proud])
        #expect(EmotionTag(raw: "a_feeling_from_the_future") == nil)
        #expect(EmotionTag(raw: nil) == nil)
    }

    // The insights snapshot carries no feelings: a feelings-only day adds NO DaySnapshot, and feelings
    // on a day with other data leave that day's snapshot count unchanged.
    @Test func feelings_stayOutOfTheInsightsSnapshot() throws {
        let (repo, _) = try makeRepo()
        try repo.setEmotions([.sad], on: day)
        #expect(try repo.daySnapshots().isEmpty)

        try repo.setStress(4, on: day)
        #expect(try repo.daySnapshots().count == 1)
    }

    // DATA-04: deleting a day leaves no orphaned feelings behind.
    @Test func deletingTheDay_removesItsFeelings() throws {
        let (repo, ctx) = try makeRepo()
        try repo.setEmotions([.angry, .frustrated], on: day)
        try repo.checkInMarker(on: day)
        try repo.deleteDay(day)

        #expect(try ctx.fetch(FetchDescriptor<CurrentSchema.FactorReading>()).isEmpty)
        #expect(try ctx.fetch(FetchDescriptor<CurrentSchema.DayEntry>()).isEmpty)
    }

    @Test func everyFeeling_hasALabel_andBelongsToOneGroup() {
        let grouped = EmotionTag.Group.allCases.flatMap { EmotionTag.tags(in: $0) }
        #expect(Set(grouped) == Set(EmotionTag.allCases))
        #expect(grouped.count == EmotionTag.allCases.count)
        #expect(Set(EmotionTag.allCases.map(\.plainLabel)).count == EmotionTag.allCases.count)
    }
}

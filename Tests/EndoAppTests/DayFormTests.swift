// Issue #50 — the one day form the check-in and the day editor share: what is stored is read back,
// and what is cleared in the form is removed from the store.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("Day form: one read and one write for the check-in and the day editor")
struct DayFormTests {

    private let day = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeRepo() throws -> SwiftDataRepository {
        SwiftDataRepository(context: ModelContext(try makeModelContainer(inMemory: true)))
    }

    @Test func anUntouchedDayIsAnEmptyForm() throws {
        let form = try makeRepo().dayForm(on: day)
        #expect(form == DayForm())
        #expect(!form.hasExistingLog)
    }

    @Test func aFormRoundTripsThroughTheStore() throws {
        let repo = try makeRepo()
        let medication = try repo.addMedication(name: "Ibuprofen", note: nil)
        var form = DayForm()
        form.severities = [.pelvicPain: 7, .fatigue: 3]
        form.painSeverities = [.lowerAbdomenPelvis: 5]
        form.flow = .heavy
        form.clots = true
        form.foodTags = [.dairy]
        form.foodNote = "cheese"
        form.activityType = .walking
        form.activityMinutes = 25
        form.activityIntensity = .low
        form.sleepHours = 0            // a logged zero stays a zero
        form.sleepHoursSet = true
        form.sleepQuality = .poor
        form.medsTaken = [medication]
        form.tookPRN = true
        form.loggingStress = true
        form.stress = 0
        form.mood = 2
        form.emotions = [.sad]

        try repo.saveTogether {
            try repo.write(form, medications: [medication], on: day)
            try repo.setNote("note", on: day)
        }

        var expected = form
        expected.note = "note"
        expected.hasExistingLog = true
        #expect(try repo.dayForm(on: day) == expected)
    }

    @Test func clearingTheFormRemovesWhatWasStored() throws {
        let repo = try makeRepo()
        let medication = try repo.addMedication(name: "Ibuprofen", note: nil)
        var form = DayForm()
        form.severities = [.pelvicPain: 7]
        form.flow = .light
        form.medsTaken = [medication]
        form.loggingStress = true
        form.stress = 4
        try repo.saveTogether { try repo.write(form, medications: [medication], on: day) }
        #expect(try repo.dayForm(on: day).hasExistingLog)

        try repo.saveTogether { try repo.write(DayForm(), medications: [medication], on: day) }
        let cleared = try repo.dayForm(on: day)
        #expect(cleared == DayForm())
        #expect(try repo.daySnapshots().isEmpty)
    }

    @Test func aStressValueWithoutTheOptInIsNotStored() throws {
        let repo = try makeRepo()
        var form = DayForm()
        form.stress = 8               // the slider has a value but the user never opened it
        form.loggingStress = false
        try repo.saveTogether { try repo.write(form, medications: [], on: day) }
        #expect(try repo.dayForm(on: day).stress == nil)
    }
}

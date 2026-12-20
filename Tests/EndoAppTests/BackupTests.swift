// GitHub issue #31 — the encrypted backup: the container opens what the Android app wrote, refuses
// what it should, and a store survives the trip into a file and back.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("#31 encrypted backup, shared format with Android")
struct BackupTests {

    /// Few key-derivation rounds, so the tests that are not about the round count run quickly.
    private let fastRounds = 1_000

    private func sampleEnvelope() -> BackupEnvelope {
        var envelope = BackupEnvelope(exportedAt: "2026-12-15T10:00:00.000Z")
        envelope.dayEntries = [.init(id: "0a000000-0000-4000-8000-000000000001", day: "2026-12-01", note: "first day")]
        envelope.symptomReadings = [
            .init(id: "0a000000-0000-4000-8000-000000000002", day: "2026-12-01", typeRaw: "pelvicPain", severity: 4, note: nil),
            .init(id: "0a000000-0000-4000-8000-000000000003", day: "2026-12-02", typeRaw: "fatigue", severity: nil, note: nil),
        ]
        envelope.factorReadings = [.init(id: "0a000000-0000-4000-8000-000000000004", day: "2026-12-01", kindRaw: "sleep", valueRaw: "good", amount: 7.5, level: nil, note: nil)]
        return envelope
    }

    // MARK: - Container

    @Test func encodeThenDecode_givesTheSameEnvelope_andTwoFilesDiffer() throws {
        let envelope = sampleEnvelope()
        let first = try BackupCodec.encode(envelope, passphrase: "correct horse", iterations: fastRounds)
        let second = try BackupCodec.encode(envelope, passphrase: "correct horse", iterations: fastRounds)
        #expect(first != second, "A fresh salt and nonce per file.")
        #expect(first.prefix(4) == Data("ENDO".utf8))
        #expect(BackupCodec.decode(first, passphrase: "correct horse") == .success(envelope))
        #expect(BackupCodec.decode(second, passphrase: "correct horse") == .success(envelope))
        // The payload is not readable in the file.
        #expect(first.range(of: Data("pelvicPain".utf8)) == nil)
    }

    @Test func defaultRoundCount_isWrittenIntoTheHeader() throws {
        let data = try BackupCodec.encode(sampleEnvelope(), passphrase: "p")
        let length = data[5..<9].reduce(0) { ($0 << 8) | Int($1) }
        let header = try JSONDecoder().decode(BackupCodec.Header.self, from: data[9..<(9 + length)])
        #expect(header.kdf.iterations == 600_000)
        #expect(header.kdf.alg == "PBKDF2WithHmacSHA256")
        #expect(header.magic == "ENDOEXPORT")
        #expect(BackupCodec.dataFromBase64(header.kdf.saltBase64)?.count == 16)
        #expect(BackupCodec.dataFromBase64(header.ivBase64)?.count == 12)
        #expect(!header.kdf.saltBase64.contains("="))
    }

    /// The file the Android tests pin (`GoldenFixtureTest`): written by the Android codec, committed.
    @Test func theAndroidGoldenFile_opensOnIOS() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("android/app/src/test/resources/golden/endo-export-golden-v1.enc")
        let data = try Data(contentsOf: url)
        let envelope = try BackupCodec.decode(data, passphrase: "endo-golden-fixture-v1-known-passphrase").get()

        // The same values as `GoldenFixture.knownEnvelope()` on the Android side.
        var expected = BackupEnvelope(exportedAt: "2026-07-09T12:00:00Z")
        expected.dayEntries = [
            .init(id: "golden-day-1", day: "2026-07-01", note: "first golden day"),
            .init(id: "golden-day-2", day: "2026-07-02", note: nil),
        ]
        expected.symptomReadings = [
            .init(id: "golden-sym-1", day: "2026-07-01", typeRaw: "cramps", severity: 3, note: nil),
            .init(id: "golden-sym-2", day: "2026-07-02", typeRaw: "fatigue", severity: nil, note: nil),
        ]
        expected.bleedingEvents = [.init(id: "golden-bleed-1", day: "2026-07-01", flowRaw: "medium", note: nil, clots: nil)]
        expected.medications = [.init(id: "golden-med-1", name: "Ibuprofen", note: nil, createdAt: "2026-06-01T08:00:00Z", isArchived: false)]
        #expect(envelope == expected)
    }

    @Test func failures_areToldApart() throws {
        let good = try BackupCodec.encode(sampleEnvelope(), passphrase: "right", iterations: fastRounds)
        let headerLength = good[5..<9].reduce(0) { ($0 << 8) | Int($1) }

        #expect(BackupCodec.decode(good, passphrase: "wrong") == .failure(.wrongPassphrase))

        var tampered = good
        tampered[tampered.count - 20] ^= 0x01
        #expect(BackupCodec.decode(tampered, passphrase: "right") == .failure(.wrongPassphrase))
        #expect(BackupCodec.decode(good.dropLast(3), passphrase: "right") == .failure(.wrongPassphrase))

        #expect(BackupCodec.decode(Data("date,bleeding\n".utf8), passphrase: "right") == .failure(.notAnExport))
        #expect(BackupCodec.decode(Data(), passphrase: "right") == .failure(.notAnExport))
        #expect(BackupCodec.decode(good.prefix(8), passphrase: "right") == .failure(.notAnExport))

        var hugeHeader = good
        hugeHeader.replaceSubrange(5..<9, with: [0x7f, 0xff, 0xff, 0xff])
        #expect(BackupCodec.decode(hugeHeader, passphrase: "right") == .failure(.notAnExport))

        var brokenHeader = good
        brokenHeader[9] = UInt8(ascii: "!")
        #expect(BackupCodec.decode(brokenHeader, passphrase: "right") == .failure(.notAnExport))

        var newerContainer = good
        newerContainer[4] = 2
        #expect(BackupCodec.decode(newerContainer, passphrase: "right") == .failure(.unsupported))

        // A header from a newer version, and one asking for an absurd number of rounds.
        func withHeader(_ change: (inout [String: Any]) -> Void) throws -> Data {
            var json = try #require(JSONSerialization.jsonObject(with: good[9..<(9 + headerLength)]) as? [String: Any])
            change(&json)
            let header = try JSONSerialization.data(withJSONObject: json)
            var out = Data(good.prefix(5))
            out.append(contentsOf: withUnsafeBytes(of: UInt32(header.count).bigEndian) { Array($0) })
            out.append(header)
            out.append(good[(9 + headerLength)...])
            return out
        }
        #expect(BackupCodec.decode(try withHeader { $0["formatVersion"] = 2 }, passphrase: "right") == .failure(.unsupported))
        #expect(BackupCodec.decode(try withHeader { $0["magic"] = "SOMETHING" }, passphrase: "right") == .failure(.notAnExport))
        #expect(BackupCodec.decode(try withHeader {
            var kdf = $0["kdf"] as? [String: Any] ?? [:]
            kdf["iterations"] = 2_000_000_000
            $0["kdf"] = kdf
        }, passphrase: "right") == .failure(.unsupported))

        var newerSchema = sampleEnvelope()
        newerSchema.schemaVersion = 2
        let newer = try BackupCodec.encode(newerSchema, passphrase: "right", iterations: fastRounds)
        #expect(BackupCodec.decode(newer, passphrase: "right") == .failure(.unsupported))
    }

    @Test func gzip_roundTrips_andChecksItsTrailer() throws {
        // The standard check value of CRC-32.
        #expect(BackupCodec.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
        let text = Data(String(repeating: "pelvicPain,4;", count: 500).utf8)
        let packed = try BackupCodec.gzip(text)
        #expect(packed.count < text.count / 4)
        #expect(try BackupCodec.gunzip(packed) == text)
        var damaged = packed
        damaged[damaged.count - 6] ^= 0xff   // a byte of the stored checksum
        #expect(throws: BackupError.self) { try BackupCodec.gunzip(damaged) }
    }

    @Test func passphrase_withAccents_givesTheSameKeyInEitherUnicodeForm() throws {
        let composed = "caf\u{00E9}-schl\u{00FC}ssel"
        let decomposed = "cafe\u{0301}-schlu\u{0308}ssel"
        let data = try BackupCodec.encode(sampleEnvelope(), passphrase: composed, iterations: fastRounds)
        #expect(BackupCodec.decode(data, passphrase: decomposed) == .success(sampleEnvelope()))
    }

    // MARK: - Units

    @Test func daysAndMoments_convertBothWays() throws {
        let day = try #require(BackupService.date(fromDay: "2026-03-29"))   // spring-forward day in Europe
        #expect(BackupService.dayString(day) == "2026-03-29")
        #expect(day == Calendar.current.startOfDay(for: day))
        #expect(BackupService.date(fromDay: "2026-02-31") == nil)
        #expect(BackupService.date(fromDay: "29.03.2026") == nil)
        #expect(BackupService.date(fromDay: "2026-3-29") == nil)

        let plain = try #require(BackupService.instant("2026-06-01T08:00:00Z"))
        let withMillis = try #require(BackupService.instant("2026-06-01T08:00:00.250Z"))
        #expect(withMillis.timeIntervalSince(plain) == 0.25)
        #expect(BackupService.instantString(withMillis) == "2026-06-01T08:00:00.250Z")
        #expect(BackupService.instantString(plain) == "2026-06-01T08:00:00.000Z")
        // A moment with more than milliseconds is written the same way before and after a trip.
        let fine = plain.addingTimeInterval(0.1234567)
        let written = BackupService.instantString(fine)
        #expect(written == "2026-06-01T08:00:00.123Z")
        #expect(BackupService.instantString(try #require(BackupService.instant(written))) == written)
        #expect(BackupService.instant("yesterday") == nil)
    }

    @Test func ids_areLowercaseInTheFile_andAnyStringMapsToOneStableRowID() throws {
        let id = try #require(UUID(uuidString: "0A1B2C3D-0000-4000-8000-00000000ABCD"))
        #expect(BackupService.idString(id) == "0a1b2c3d-0000-4000-8000-00000000abcd")
        #expect(BackupService.uuid(fromID: "0a1b2c3d-0000-4000-8000-00000000abcd") == id)
        let derived = BackupService.uuid(fromID: "golden-day-1")
        #expect(derived == BackupService.uuid(fromID: "golden-day-1"))
        #expect(derived != BackupService.uuid(fromID: "golden-day-2"))
    }

    // MARK: - Store ⇄ file

    private func day(_ offset: Int) -> Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date(timeIntervalSince1970: 1_750_000_000)))!
    }

    /// A store with a bit of everything.
    private func seededContext() throws -> ModelContext {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let repo = SwiftDataRepository(context: context)
        let medID = try repo.addMedication(name: "Ibuprofen", note: "400 mg")
        for offset in -2...0 {
            try repo.upsertSymptom(type: .pelvicPain, severity: 3 + offset + 2, on: day(offset))
            try repo.setSleep(hours: 6.5, quality: .okay, on: day(offset))
            try repo.setNote(offset == 0 ? "today" : nil, on: day(offset))
        }
        try repo.setPainPoint(region: BodyRegion.allCases[0], severity: 5, on: day(0))
        try repo.setBleeding(intensity: .heavy, clots: true, on: day(-1))
        try repo.setFood(tags: [.caffeine, .dairy], freeText: "espresso", on: day(0))
        try repo.setMedicationTaken(medID: medID, taken: true, on: day(0))
        try repo.setPRN(true, on: day(-1))
        try repo.setStress(0, on: day(0))            // a logged zero must stay a zero
        try repo.setMood(2, on: day(0))
        try repo.setEmotions([.sad], on: day(0))
        try repo.setSuppressed(true)
        try repo.dismissInsight(signalKey: "correlation.food.caffeine.pelvicPain")
        let key = DayKey.key(for: day(-2))
        try repo.replaceImportedDays(domain: .sleep, in: key...key,
                                     with: [ImportedDayValue(dayKey: key, domain: .sleep, payload: .sleep(hours: 7.25))])
        return context
    }

    private func comparable(_ envelope: BackupEnvelope) -> BackupEnvelope {
        var copy = envelope
        copy.exportedAt = ""
        return copy
    }

    @Test func aStore_survivesTheTripThroughAFile() throws {
        let source = try seededContext()
        let envelope = try BackupService.makeEnvelope(context: source)
        #expect(envelope.symptomReadings.count == 3)
        #expect(envelope.factorReadings.contains { $0.kindRaw == "stress" && $0.level == 0 })
        #expect(envelope.symptomReadings.allSatisfy { $0.id == $0.id.lowercased() })

        let file = try BackupCodec.encode(envelope, passphrase: "a long passphrase", iterations: fastRounds)
        let opened = try BackupCodec.decode(file, passphrase: "a long passphrase").get()

        let target = ModelContext(try makeModelContainer(inMemory: true))
        let summary = try BackupService.restore(opened, into: target)
        #expect(summary.days == 3)
        #expect(summary.skipped == 0)
        let again = comparable(try BackupService.makeEnvelope(context: target))
        #expect(again.dayEntries == envelope.dayEntries)
        #expect(again.symptomReadings == envelope.symptomReadings)
        #expect(again.painPoints == envelope.painPoints)
        #expect(again.bleedingEvents == envelope.bleedingEvents)
        #expect(again.factorReadings == envelope.factorReadings)
        #expect(again.medications == envelope.medications)
        #expect(again.treatmentStates == envelope.treatmentStates)
        #expect(again.importedSamples == envelope.importedSamples)
        #expect(again.dismissedInsights == envelope.dismissedInsights)
        #expect(again == comparable(envelope))

        // What the app shows is the same too.
        // What the app shows is the same too. Rows of one day come back from the store in no fixed
        // order, so lists within a day are compared as sorted text.
        func shown(_ context: ModelContext) throws -> [String] {
            try SwiftDataRepository(context: context).daySnapshots().map { snap in
                [BackupService.dayString(snap.day),
                 snap.symptoms.map { "\($0.type.rawValue)=\($0.severity.map(String.init) ?? "-")" }.sorted().joined(separator: ","),
                 snap.pain.map { "\($0)" }.sorted().joined(separator: ","),
                 "\(String(describing: snap.flow)) \(snap.clots)",
                 snap.foodTags.map(\.rawValue).sorted().joined(separator: ","),
                 "\(String(describing: snap.sleepHours)) \(String(describing: snap.sleepQuality))",
                 "\(String(describing: snap.stress)) \(String(describing: snap.mood))",
                 snap.medicationsTaken.map(\.uuidString).sorted().joined(separator: ","),
                 "\(snap.tookPRN) \(snap.suppressed)"].joined(separator: " | ")
            }
        }
        #expect(try shown(source) == shown(target))
        #expect(try SwiftDataRepository(context: target).isSuppressed())
        #expect(try SwiftDataRepository(context: target).dismissedSignalKeys() == ["correlation.food.caffeine.pelvicPain"])
        #expect(try SwiftDataRepository(context: target).factorDay(on: day(0))?.medicationsTaken.count == 1)
    }

    @Test func restoringTheSameFileTwice_changesNothingTheSecondTime() throws {
        let envelope = try BackupService.makeEnvelope(context: try seededContext())
        let target = ModelContext(try makeModelContainer(inMemory: true))
        try BackupService.restore(envelope, into: target)
        let once = comparable(try BackupService.makeEnvelope(context: target))
        try BackupService.restore(envelope, into: target)
        #expect(comparable(try BackupService.makeEnvelope(context: target)) == once)
    }

    @Test func restoring_keepsWhatIsThere_andFoldsADayThatIsInBoth() throws {
        let envelope = try BackupService.makeEnvelope(context: try seededContext())
        let target = ModelContext(try makeModelContainer(inMemory: true))
        let repo = SwiftDataRepository(context: target)
        try repo.upsertSymptom(type: .fatigue, severity: 6, on: day(-9))        // only on this device
        try repo.upsertSymptom(type: .pelvicPain, severity: 5, on: day(0))      // the same day and symptom as the file

        try BackupService.restore(envelope, into: target)

        #expect(try repo.symptomReadings(on: day(-9)).map(\.severity) == [6])
        let today = try repo.symptomReadings(on: day(0)).filter { $0.typeRaw == "pelvicPain" }
        #expect(today.count == 1, "One reading per day and symptom after the import.")
    }

    @Test func rowsWithAnUnreadableDay_areLeftOut_andCounted() throws {
        var envelope = sampleEnvelope()
        envelope.symptomReadings.append(.init(id: "x", day: "not-a-day", typeRaw: "fatigue", severity: 99, note: nil))
        envelope.symptomReadings.append(.init(id: "y", day: "2026-12-03", typeRaw: "fatigue", severity: 99, note: String(repeating: "n", count: 900)))
        let target = ModelContext(try makeModelContainer(inMemory: true))
        let summary = try BackupService.restore(envelope, into: target)
        #expect(summary.skipped == 1)
        let rows = try target.fetch(FetchDescriptor<CurrentSchema.SymptomReading>())
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { ($0.severity ?? 0) <= 10 })
        #expect(rows.allSatisfy { ($0.note ?? "").count <= SwiftDataRepository.maxNoteLength })
    }

    // MARK: - A file for the Android tests

    /// What the Android test `IosGoldenFixtureTest` expects to read from the committed iOS file.
    static func iosGoldenEnvelope() -> BackupEnvelope {
        var envelope = BackupEnvelope(exportedAt: "2026-12-15T12:00:00.000Z")
        envelope.dayEntries = [
            .init(id: "1d000000-0000-4000-8000-000000000001", day: "2026-12-01", note: "written on iOS"),
            .init(id: "1d000000-0000-4000-8000-000000000002", day: "2026-12-02", note: nil),
        ]
        envelope.symptomReadings = [
            .init(id: "1d000000-0000-4000-8000-000000000003", day: "2026-12-01", typeRaw: "pelvicPain", severity: 6, note: nil),
            .init(id: "1d000000-0000-4000-8000-000000000004", day: "2026-12-02", typeRaw: "fatigue", severity: nil, note: nil),
        ]
        envelope.painPoints = [.init(id: "1d000000-0000-4000-8000-000000000005", day: "2026-12-01", regionRaw: "lowerAbdomen", severity: 4)]
        envelope.bleedingEvents = [.init(id: "1d000000-0000-4000-8000-000000000006", day: "2026-12-01", flowRaw: "heavy", note: nil, clots: true)]
        envelope.factorReadings = [
            .init(id: "1d000000-0000-4000-8000-000000000007", day: "2026-12-01", kindRaw: "sleep", valueRaw: "good", amount: 7.5, level: nil, note: nil),
            .init(id: "1d000000-0000-4000-8000-000000000008", day: "2026-12-01", kindRaw: "stress", valueRaw: nil, amount: nil, level: 0, note: nil),
            .init(id: "1d000000-0000-4000-8000-000000000009", day: "2026-12-01", kindRaw: "medication", valueRaw: "1d000000-0000-4000-8000-00000000000a", amount: nil, level: nil, note: nil),
        ]
        envelope.medications = [.init(id: "1d000000-0000-4000-8000-00000000000a", name: "Ibuprofen", note: "Größe: 400 mg", createdAt: "2026-11-01T08:00:00.000Z", isArchived: false)]
        envelope.treatmentStates = [.init(id: "1d000000-0000-4000-8000-00000000000b", startedAt: "2026-11-15T09:30:00.500Z", modeRaw: "suppressed")]
        envelope.importedSamples = [.init(id: "1d000000-0000-4000-8000-00000000000c", hcRecordId: "HK-SAMPLE-1", day: "2026-12-02", domainRaw: "sleep",
                                          flowRaw: nil, sleepHours: 7.25, sleepQualityRaw: nil, activityTypeRaw: nil, activityMinutes: nil,
                                          ateThatDay: nil, importedAt: "2026-12-02T06:00:00.000Z")]
        envelope.dismissedInsights = [.init(id: "1d000000-0000-4000-8000-00000000000d", signalKey: "summary.changes", dismissedAt: "2026-12-10T18:00:00.000Z")]
        return envelope
    }

    static let iosGoldenPassphrase = "endo-ios-golden-fixture-v1-known-passphrase"

    private static var iosGoldenURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("android/app/src/test/resources/golden/endo-export-ios-golden-v1.enc")
    }

    /// Writes the file once; run with `TEST_RUNNER_WRITE_IOS_GOLDEN=1`. Not run otherwise, because
    /// every encode differs (fresh salt and nonce) and the committed file must stay as it is.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WRITE_IOS_GOLDEN"] != nil))
    func writeTheIOSGoldenFile() throws {
        let data = try BackupCodec.encode(Self.iosGoldenEnvelope(), passphrase: Self.iosGoldenPassphrase)
        try data.write(to: Self.iosGoldenURL)
    }

    /// The committed iOS file still opens (the Android side reads the same file in `IosGoldenFixtureTest`).
    @Test func theIOSGoldenFile_stillOpens() throws {
        let data = try Data(contentsOf: Self.iosGoldenURL)
        #expect(BackupCodec.decode(data, passphrase: Self.iosGoldenPassphrase) == .success(Self.iosGoldenEnvelope()))
    }
}

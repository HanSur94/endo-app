// Quick 261212-dar — the finer-grained body map and the climbing activity type: the app enums, their
// `EndoInsights` mirrors and the hotspot placement stay in step.
import Testing
import Foundation
import SwiftUI
import SwiftData
import HealthKit
@testable import EndoApp
import EndoInsights

@Suite("Body regions + activity types (catalog)")
struct BodyRegionCatalogTests {

    // The app enum and the package mirror carry the SAME raws in the SAME order (the Kotlin parity
    // test pins the package side against Android; this pins the app side against the package).
    @Test func appAndPackageRegions_areIdentical() {
        #expect(EndoApp.BodyRegion.allCases.map(\.rawValue) == EndoInsights.BodyRegion.allCases.map(\.rawValue))
        for region in EndoApp.BodyRegion.allCases {
            #expect(EndoInsights.BodyRegion(raw: region.rawValue)?.displayName == region.plainLabel)
        }
    }

    @Test func appAndPackageActivityTypes_areIdentical() {
        #expect(EndoApp.ActivityType.allCases.map(\.rawValue) == EndoInsights.ActivityType.allCases.map(\.rawValue))
    }

    // The ten 1.0 raws are the first ten cases, untouched — data written by 1.0 still decodes.
    @Test func theOriginalTenRegions_keepTheirRawsAndOrder() {
        let original = ["lowerAbdomenPelvis", "lowerQuadrantLeft", "lowerQuadrantRight", "lowerBack", "hips",
                        "upperThighs", "rectalBowel", "bladder", "chestDiaphragm", "shoulder"]
        #expect(Array(EndoApp.BodyRegion.allCases.map(\.rawValue).prefix(10)) == original)
        #expect(Array(EndoApp.ActivityType.allCases.map(\.rawValue).prefix(5))
                == ["walking", "cardio", "strength", "yogaStretching", "other"])
    }

    @Test func labels_areDistinct() {
        let labels = EndoApp.BodyRegion.allCases.map(\.plainLabel)
        #expect(Set(labels).count == labels.count)
    }

    // The three coarse areas are replaced by left/right pairs: still decodable, no longer offered.
    @Test func supersededAreas_areNotOfferedForNewMarks() {
        let superseded = EndoApp.BodyRegion.allCases.filter(\.isSuperseded)
        #expect(Set(superseded) == [.shoulder, .hips, .upperThighs])
        #expect(EndoApp.BodyRegion.selectable.count == EndoApp.BodyRegion.allCases.count - 3)
        for region in superseded {
            #expect(EndoApp.BodyRegion(raw: region.rawValue) == region)
            #expect(!BodyMapView.frontRegions.contains(region) && !BodyMapView.backRegions.contains(region))
        }
    }

    // Every selectable area has exactly one hotspot, on exactly one side.
    @Test func everySelectableArea_isOnExactlyOneSide() {
        let front = BodyMapView.frontRegions, back = BodyMapView.backRegions
        #expect(Set(front).count == front.count && Set(back).count == back.count)
        #expect(Set(front).isDisjoint(with: back))
        #expect(Set(front + back) == Set(EndoApp.BodyRegion.selectable))
    }

    // Hotspots sit inside the silhouette box and keep their distance: at the ~1.4pt-per-unit scale of
    // a phone-width map, 26 view-box units keep two 44pt targets from swallowing each other's centre.
    @Test func hotspots_areInsideTheBox_andNotCrowded() {
        func point(_ region: EndoApp.BodyRegion) -> CGPoint {
            let unit = BodyMapView.hotspotCenter(for: region)
            return CGPoint(x: unit.x * 200, y: unit.y * 440)
        }
        for side in [BodyMapView.frontRegions, BodyMapView.backRegions] {
            for (index, a) in side.enumerated() {
                let pa = point(a)
                #expect((20...180).contains(pa.x) && (10...430).contains(pa.y), "\(a) is outside the silhouette box.")
                for b in side.dropFirst(index + 1) {
                    let pb = point(b)
                    let distance = hypot(pa.x - pb.x, pa.y - pb.y)
                    // 0.01 of slack: the centres round-trip through a normalized UnitPoint.
                    #expect(distance >= 25.99, "\(a) and \(b) are only \(distance) units apart.")
                }
            }
        }
    }

    // "Left" is the viewer's left on both sides; each left/right pair mirrors around the centre line.
    @Test func leftRightPairs_mirrorAroundTheCentreLine() {
        let pairs: [(EndoApp.BodyRegion, EndoApp.BodyRegion)] = [
            (.shoulderLeft, .shoulderRight), (.ribsLeft, .ribsRight), (.lowerQuadrantLeft, .lowerQuadrantRight),
            (.groinLeft, .groinRight), (.thighLeft, .thighRight), (.lowerLegLeft, .lowerLegRight),
            (.flankLeft, .flankRight), (.hipLeft, .hipRight), (.buttockLeft, .buttockRight),
            (.backThighLeft, .backThighRight),
        ]
        for (left, right) in pairs {
            let l = BodyMapView.hotspotCenter(for: left), r = BodyMapView.hotspotCenter(for: right)
            #expect(l.x < 0.5 && r.x > 0.5)
            #expect(abs((l.x + r.x) - 1.0) < 0.0001 && abs(l.y - r.y) < 0.0001)
        }
    }

    // A new area persists and reads back like any 1.0 area, and reaches the insights snapshot.
    /// The check-in reveals the map for every symptom that has a place on it — headache included now
    /// that the map offers head and neck.
    @Test func painLocationSymptoms_coverHeadAndPelvicPain() {
        let symptoms = DailyCheckInView.painLocationSymptoms
        #expect(symptoms.contains(.headache))
        #expect(symptoms.contains(.pelvicPain))
        #expect(symptoms.contains(.backLegPain))
        #expect(!symptoms.contains(.fatigue))
    }

    /// The severity a new mark shows is the moderate preset, so "Done" stores what was on screen.
    @Test func defaultSeverity_isTheModeratePreset() {
        #expect(BodyMapView.defaultSeverity == 6)
    }

    @Test func aNewArea_roundTrips_andReachesTheSnapshot() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        let day = Date(timeIntervalSince1970: 1_700_000_000)

        try repo.setPainPoint(region: .groinLeft, severity: 6, on: day)
        try repo.setPainPoint(region: .sacrumTailbone, severity: 3, on: day)

        let regions = Set(try repo.painPoints(on: day).compactMap { EndoApp.BodyRegion(raw: $0.regionRaw) })
        #expect(regions == [.groinLeft, .sacrumTailbone])
        let snapshot = try #require(try repo.daySnapshots().first)
        #expect(Set(snapshot.pain.map(\.region.rawValue)) == ["groinLeft", "sacrumTailbone"])
    }

    // MARK: - Climbing

    @Test func climbing_roundTrips_andIsOfferedBeforeSomethingElse() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        try repo.setActivity(type: .climbing, minutes: 90, intensity: .high, on: day)

        let fd = try #require(try repo.factorDays().first)
        #expect(fd.activityType == .climbing)
        #expect(fd.activityMinutes == 90)
        #expect(try repo.daySnapshots().first?.activityType == .climbing)

        #expect(EndoApp.ActivityType.pickerOrder.last == .other)
        #expect(Set(EndoApp.ActivityType.pickerOrder) == Set(EndoApp.ActivityType.allCases))
        #expect(EndoApp.ActivityType.pickerOrder.count == EndoApp.ActivityType.allCases.count)
    }

    @Test func healthKitClimbingWorkouts_mapToClimbing() {
        #expect(HealthSampleMapping.activityType(from: .climbing) == .climbing)
    }

    // MARK: - More sports (quick 261212-spo)

    /// The persisted declaration order: the 1.0 cases first, every later case appended. The Kotlin
    /// enum and `enum-raw-values.golden.json` pin the same list.
    @Test func activityTypes_keepTheirDeclarationOrder() {
        let expected = [
            "walking", "cardio", "strength", "yogaStretching", "other", "climbing",
            "running", "cycling", "swimming", "hiking", "pilates", "pelvicFloor", "dancing",
            "teamSports", "racketSports", "martialArts", "horseRiding", "winterSports", "waterSports",
        ]
        #expect(EndoApp.ActivityType.allCases.map(\.rawValue) == expected)
        #expect(EndoInsights.ActivityType.allCases.map(\.rawValue) == expected)
    }

    @Test func activityLabels_areDistinctAndNonEmpty() {
        let labels = EndoApp.ActivityType.allCases.map(\.plainLabel)
        #expect(labels.allSatisfy { !$0.isEmpty })
        #expect(Set(labels).count == labels.count)
    }

    @Test func everyNewSport_roundTripsThroughTheStore() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let types = EndoApp.ActivityType.allCases
        for (offset, type) in types.enumerated() {
            let day = start.addingTimeInterval(Double(offset) * 86_400)
            try repo.setActivity(type: type, minutes: 30, intensity: .medium, on: day)
        }
        let stored = try repo.factorDays().compactMap(\.activityType)
        #expect(Set(stored) == Set(types))
        let snapshots = try repo.daySnapshots().compactMap(\.activityType?.rawValue)
        #expect(Set(snapshots) == Set(types.map(\.rawValue)))
    }
}

// EndoInsights — the package-local snapshot-facing enums (Phase 5, Option D / D-18).
//
// Foundation only — NO SwiftData/SwiftUI/UIKit (SC1). These are package-local copies of the app's
// domain enums; the `String` raw values MATCH the app's verbatim so the app-side boundary map
// (Plan 03, `Repository.daySnapshots()`) is a same-raw-value passthrough (app-enum → package-enum).
//
// Why Option D (package owns its own copies) rather than moving the 7 app enums into the package:
// the app enums are referenced across 17 app files; relocating them is the highest-blast-radius
// change in the phase. Self-contained package copies keep SC1 true by construction and leave all
// 17 app files untouched. Drift risk (the Option-B trap) is mitigated by a Plan-03 round-trip test
// asserting every app-enum case maps to a package-enum case with the same raw value.
//
// Data-only: NO `plainLabel` UI copy — the snapshot enums carry data, not display strings. Insight
// copy is descriptive prose the app renders (Phase 8). Each enum carries the SAME defensive
// `init(raw:)` decode as its app counterpart (unknown/nil → `.other` for catalogs with an `.other`
// sink; `nil` for the optional ones) so corrupt stored data never crashes the projection.
import Foundation

/// The endo-specific symptom catalog (mirrors app `SymptomType`, raw values verbatim).
public enum SymptomType: String, CaseIterable, Sendable {
    case pelvicPain
    case dysmenorrhea
    case dyspareunia
    case giEndoBelly
    case urinary
    case fatigue
    case brainFog
    case lowMood
    case headache
    case backLegPain
    case other

    /// Human label for UI surfaces (Explore lane titles). Mirrors the app `SymptomType.plainLabel`
    /// verbatim so a lane never renders a camelCase raw value such as "backLegPain severity".
    public var displayName: String {
        switch self {
        case .pelvicPain:   return loc("Pelvic / abdominal pain", de: "Unterleibs- / Bauchschmerzen")
        case .dysmenorrhea: return loc("Pain during bleeding", de: "Schmerzen während der Blutung")
        case .dyspareunia:  return loc("Pain during intimacy", de: "Schmerzen bei Intimität")
        case .giEndoBelly:  return loc("Bloating / nausea / gut", de: "Blähbauch / Übelkeit / Darm")
        case .urinary:      return loc("Urinary discomfort", de: "Beschwerden beim Wasserlassen")
        case .fatigue:      return loc("Fatigue", de: "Erschöpfung")
        case .brainFog:     return loc("Brain fog", de: "Gehirnnebel")
        case .lowMood:      return loc("Low mood", de: "Gedrückte Stimmung")
        case .headache:     return loc("Headache", de: "Kopfschmerzen")
        case .backLegPain:  return loc("Back / leg pain", de: "Rücken- / Beinschmerzen")
        case .other:        return loc("Something else", de: "Etwas anderes")
        }
    }

    /// Defensive decode: an unknown or `nil` raw maps to `.other` (the free-text sink), never crashes.
    public init(raw: String?) {
        if let raw, let value = SymptomType(rawValue: raw) {
            self = value
        } else {
            self = .other
        }
    }
}

/// The curated named body-map regions (mirrors app `BodyRegion`, raw values verbatim).
public enum BodyRegion: String, CaseIterable, Sendable {
    case lowerAbdomenPelvis
    case lowerQuadrantLeft
    case lowerQuadrantRight
    case lowerBack
    case hips
    case upperThighs
    case rectalBowel
    case bladder
    case chestDiaphragm
    case shoulder
    case head
    case neck
    case shoulderLeft
    case shoulderRight
    case upperBack
    case midBack
    case ribsLeft
    case ribsRight
    case upperAbdomen
    case midAbdomen
    case flankLeft
    case flankRight
    case groinLeft
    case groinRight
    case pelvicFloor
    case sacrumTailbone
    case hipLeft
    case hipRight
    case buttockLeft
    case buttockRight
    case thighLeft
    case thighRight
    case backThighLeft
    case backThighRight
    case lowerLegLeft
    case lowerLegRight

    /// Human label for UI surfaces; mirrors the app `BodyRegion` label copy verbatim.
    public var displayName: String {
        switch self {
        case .lowerAbdomenPelvis: return loc("Lower abdomen / pelvis", de: "Unterbauch / Becken")
        case .lowerQuadrantLeft:  return loc("Lower left side", de: "Linker Unterbauch")
        case .lowerQuadrantRight: return loc("Lower right side", de: "Rechter Unterbauch")
        case .lowerBack:          return loc("Lower back", de: "Unterer Rücken")
        case .hips:               return loc("Hips", de: "Hüften")
        case .upperThighs:        return loc("Upper thighs", de: "Oberschenkel")
        case .rectalBowel:        return loc("Rectal / bowel", de: "Enddarm / Darm")
        case .bladder:            return loc("Bladder", de: "Blase")
        case .chestDiaphragm:     return loc("Chest / diaphragm", de: "Brustkorb / Zwerchfell")
        case .shoulder:           return loc("Shoulder", de: "Schulter")
        case .head:               return loc("Head", de: "Kopf")
        case .neck:               return loc("Neck", de: "Nacken")
        case .shoulderLeft:       return loc("Left shoulder", de: "Linke Schulter")
        case .shoulderRight:      return loc("Right shoulder", de: "Rechte Schulter")
        case .upperBack:          return loc("Upper back", de: "Oberer Rücken")
        case .midBack:            return loc("Mid back", de: "Mittlerer Rücken")
        case .ribsLeft:           return loc("Left ribs", de: "Linke Rippen")
        case .ribsRight:          return loc("Right ribs", de: "Rechte Rippen")
        case .upperAbdomen:       return loc("Upper abdomen / stomach", de: "Oberbauch / Magen")
        case .midAbdomen:         return loc("Around the navel", de: "Rund um den Nabel")
        case .flankLeft:          return loc("Left flank", de: "Linke Flanke")
        case .flankRight:         return loc("Right flank", de: "Rechte Flanke")
        case .groinLeft:          return loc("Left groin", de: "Linke Leiste")
        case .groinRight:         return loc("Right groin", de: "Rechte Leiste")
        case .pelvicFloor:        return loc("Pelvic floor / genital area", de: "Beckenboden / Intimbereich")
        case .sacrumTailbone:     return loc("Sacrum / tailbone", de: "Kreuzbein / Steißbein")
        case .hipLeft:            return loc("Left hip", de: "Linke Hüfte")
        case .hipRight:           return loc("Right hip", de: "Rechte Hüfte")
        case .buttockLeft:        return loc("Left buttock", de: "Linke Gesäßhälfte")
        case .buttockRight:       return loc("Right buttock", de: "Rechte Gesäßhälfte")
        case .thighLeft:          return loc("Left thigh (front)", de: "Linker Oberschenkel (vorn)")
        case .thighRight:         return loc("Right thigh (front)", de: "Rechter Oberschenkel (vorn)")
        case .backThighLeft:      return loc("Left thigh (back)", de: "Linker Oberschenkel (hinten)")
        case .backThighRight:     return loc("Right thigh (back)", de: "Rechter Oberschenkel (hinten)")
        case .lowerLegLeft:       return loc("Left lower leg", de: "Linker Unterschenkel")
        case .lowerLegRight:      return loc("Right lower leg", de: "Rechter Unterschenkel")
        }
    }

    /// Defensive decode: an unknown or `nil` raw returns `nil` (caller: "not marked"), never crashes.
    public init?(raw: String?) {
        guard let raw, let value = BodyRegion(rawValue: raw) else { return nil }
        self = value
    }
}

/// Bleeding/flow intensity (mirrors app `FlowIntensity`, raw values verbatim).
public enum FlowIntensity: String, CaseIterable, Sendable {
    case spotting
    case light
    case medium
    case heavy

    /// Defensive decode: an unknown or `nil` raw returns `nil`, never crashes.
    public init?(raw: String?) {
        guard let raw, let value = FlowIntensity(rawValue: raw) else { return nil }
        self = value
    }
}

/// The curated food/drink category tags (mirrors app `FoodTag`, raw values verbatim).
public enum FoodTag: String, CaseIterable, Sendable {
    case dairy
    case glutenWheat
    case caffeine
    case alcohol
    case highSugar
    case highFODMAP
    case redProcessedMeat
    case largeMeal
    case other

    /// Defensive decode: an unknown or `nil` raw maps to `.other` (the free-text sink), never crashes.
    public init(raw: String?) {
        if let raw, let value = FoodTag(rawValue: raw) {
            self = value
        } else {
            self = .other
        }
    }
}

/// The curated activity types (mirrors app `ActivityType`, raw values verbatim).
public enum ActivityType: String, CaseIterable, Sendable {
    case walking
    case cardio
    case strength
    case yogaStretching
    case other
    case climbing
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

    /// Defensive decode: an unknown or `nil` raw maps to `.other` (the free-text sink), never crashes.
    public init(raw: String?) {
        if let raw, let value = ActivityType(rawValue: raw) {
            self = value
        } else {
            self = .other
        }
    }
}

/// Perceived activity intensity (mirrors app `ActivityIntensity`, raw values verbatim).
public enum ActivityIntensity: String, CaseIterable, Sendable {
    case low
    case medium
    case high

    /// Defensive decode: an unknown or `nil` raw returns `nil`, never crashes.
    public init?(raw: String?) {
        guard let raw, let value = ActivityIntensity(rawValue: raw) else { return nil }
        self = value
    }
}

/// Subjective sleep quality (mirrors app `SleepQuality`, raw values verbatim).
public enum SleepQuality: String, CaseIterable, Sendable {
    case poor
    case okay
    case good

    /// Defensive decode: an unknown or `nil` raw returns `nil`, never crashes.
    public init?(raw: String?) {
        guard let raw, let value = SleepQuality(rawValue: raw) else { return nil }
        self = value
    }
}

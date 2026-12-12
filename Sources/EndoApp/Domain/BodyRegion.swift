// Requirement: SYMP-02 — named body-map regions for the discrete pain map (D-04).
//
// Pure value type: Foundation only — NO `import SwiftData`, NO `import SwiftUI` (portable + testable).
//
// Backing convention: persisted as an optional `regionRaw: String?` on `SchemaV2.PainPoint`.
//
// Copy posture (D-14 / Pitfall 5): each `plainLabel` is a plain anatomical noun phrase, audited.
//
// Robustness (T-02-03): `init(raw:)` returns `nil` for an unknown/corrupt raw (caller treats nil as
// "not marked"), never crashes the decode.
import Foundation

/// The curated set of named body-map regions relevant to endo (D-04). String-backed.
/// Ten coarse areas shipped in 1.0; quick 261212-dar added the finer-grained ones below them.
enum BodyRegion: String, CaseIterable, Sendable {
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
    // Finer-grained areas (quick 261212-dar). Appended, never reordered: the raw value is the case name
    // and is what is persisted and mirrored (EndoInsights + android/insights).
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

    /// Plain anatomical name (D-04). Audited for forbidden verbs/gendered tokens by CopyAuditTests.
    var plainLabel: String {
        switch self {
        case .lowerAbdomenPelvis: return String(localized: "Lower abdomen / pelvis")
        case .lowerQuadrantLeft:  return String(localized: "Lower left side")
        case .lowerQuadrantRight: return String(localized: "Lower right side")
        case .lowerBack:          return String(localized: "Lower back")
        case .hips:               return String(localized: "Hips")
        case .upperThighs:        return String(localized: "Upper thighs")
        case .rectalBowel:        return String(localized: "Rectal / bowel")
        case .bladder:            return String(localized: "Bladder")
        case .chestDiaphragm:     return String(localized: "Chest / diaphragm")
        case .shoulder:           return String(localized: "Shoulder")
        case .head:               return String(localized: "Head")
        case .neck:               return String(localized: "Neck")
        case .shoulderLeft:       return String(localized: "Left shoulder")
        case .shoulderRight:      return String(localized: "Right shoulder")
        case .upperBack:          return String(localized: "Upper back")
        case .midBack:            return String(localized: "Mid back")
        case .ribsLeft:           return String(localized: "Left ribs")
        case .ribsRight:          return String(localized: "Right ribs")
        case .upperAbdomen:       return String(localized: "Upper abdomen / stomach")
        case .midAbdomen:         return String(localized: "Around the navel")
        case .flankLeft:          return String(localized: "Left flank")
        case .flankRight:         return String(localized: "Right flank")
        case .groinLeft:          return String(localized: "Left groin")
        case .groinRight:         return String(localized: "Right groin")
        case .pelvicFloor:        return String(localized: "Pelvic floor / genital area")
        case .sacrumTailbone:     return String(localized: "Sacrum / tailbone")
        case .hipLeft:            return String(localized: "Left hip")
        case .hipRight:           return String(localized: "Right hip")
        case .buttockLeft:        return String(localized: "Left buttock")
        case .buttockRight:       return String(localized: "Right buttock")
        case .thighLeft:          return String(localized: "Left thigh (front)")
        case .thighRight:         return String(localized: "Right thigh (front)")
        case .backThighLeft:      return String(localized: "Left thigh (back)")
        case .backThighRight:     return String(localized: "Right thigh (back)")
        case .lowerLegLeft:       return String(localized: "Left lower leg")
        case .lowerLegRight:      return String(localized: "Right lower leg")
        }
    }

    /// The three coarse areas that the left/right pairs replace (quick 261212-dar). They stay decodable
    /// and stay visible wherever a day already carries one, so earlier logs never lose a mark — but
    /// they are no longer offered for NEW marks.
    var isSuperseded: Bool {
        switch self {
        case .shoulder, .hips, .upperThighs: return true
        default: return false
        }
    }

    /// The areas offered for a new mark, in declaration order.
    static let selectable: [BodyRegion] = allCases.filter { !$0.isSuperseded }

    /// Defensive decode (T-02-03): an unknown or `nil` raw returns `nil` (caller: "not marked").
    init?(raw: String?) {
        guard let raw, let value = BodyRegion(rawValue: raw) else { return nil }
        self = value
    }
}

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
        case .lowerAbdomenPelvis: return "Lower abdomen / pelvis"
        case .lowerQuadrantLeft:  return "Lower left side"
        case .lowerQuadrantRight: return "Lower right side"
        case .lowerBack:          return "Lower back"
        case .hips:               return "Hips"
        case .upperThighs:        return "Upper thighs"
        case .rectalBowel:        return "Rectal / bowel"
        case .bladder:            return "Bladder"
        case .chestDiaphragm:     return "Chest / diaphragm"
        case .shoulder:           return "Shoulder"
        case .head:               return "Head"
        case .neck:               return "Neck"
        case .shoulderLeft:       return "Left shoulder"
        case .shoulderRight:      return "Right shoulder"
        case .upperBack:          return "Upper back"
        case .midBack:            return "Mid back"
        case .ribsLeft:           return "Left ribs"
        case .ribsRight:          return "Right ribs"
        case .upperAbdomen:       return "Upper abdomen / stomach"
        case .midAbdomen:         return "Around the navel"
        case .flankLeft:          return "Left flank"
        case .flankRight:         return "Right flank"
        case .groinLeft:          return "Left groin"
        case .groinRight:         return "Right groin"
        case .pelvicFloor:        return "Pelvic floor / genital area"
        case .sacrumTailbone:     return "Sacrum / tailbone"
        case .hipLeft:            return "Left hip"
        case .hipRight:           return "Right hip"
        case .buttockLeft:        return "Left buttock"
        case .buttockRight:       return "Right buttock"
        case .thighLeft:          return "Left thigh (front)"
        case .thighRight:         return "Right thigh (front)"
        case .backThighLeft:      return "Left thigh (back)"
        case .backThighRight:     return "Right thigh (back)"
        case .lowerLegLeft:       return "Left lower leg"
        case .lowerLegRight:      return "Right lower leg"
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

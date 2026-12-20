// The paper size of the PDF report (issue #48).
//
// The report was fixed to US Letter, which is the wrong size for most of the world. The default now
// follows the user's region, and the report builder has a switch for the other size.
//
// Foundation tells an app the region and the measurement system, but not the paper size. The Unicode
// CLDR does (supplemental data, `paperSize`): US Letter in the territories listed below, A4 everywhere
// else. That list is what the system's own print settings follow, so it is used here as it stands.
import CoreGraphics
import Foundation

enum ReportPageSize: String, CaseIterable, Sendable {
    case a4
    case letter

    /// The page in PDF points (1/72 inch). A4 is 210 × 297 mm.
    var size: CGSize {
        switch self {
        case .a4:     return CGSize(width: 595.28, height: 841.89)
        case .letter: return CGSize(width: 612, height: 792)
        }
    }

    /// The territories that use US Letter (CLDR `paperSize`): Belize, Canada, Chile, Colombia, Costa Rica,
    /// Guatemala, Mexico, Nicaragua, Panama, the Philippines, Puerto Rico, El Salvador, the United States
    /// and Venezuela.
    static let letterRegions: Set<String> = [
        "BZ", "CA", "CL", "CO", "CR", "GT", "MX", "NI", "PA", "PH", "PR", "SV", "US", "VE",
    ]

    /// The size people in `locale`'s region print on. A locale without a region falls back to the
    /// measurement system: US customary units go with US Letter.
    static func systemDefault(for locale: Locale = .current) -> ReportPageSize {
        if let region = locale.region?.identifier {
            return letterRegions.contains(region) ? .letter : .a4
        }
        return locale.measurementSystem == .us ? .letter : .a4
    }

    // MARK: - The user's own choice (this device only)

    /// `UserDefaults` key of the manual choice. Empty or missing means "follow the region".
    static let storageKey = "report.pageSize"

    /// The size to print on: the user's choice if they made one, otherwise the region's.
    static func resolved(storedRaw: String?, locale: Locale = .current) -> ReportPageSize {
        storedRaw.flatMap(ReportPageSize.init(rawValue:)) ?? systemDefault(for: locale)
    }

    var label: String {
        switch self {
        case .a4:     return ReportCopy.pageSizeA4
        case .letter: return ReportCopy.pageSizeLetter
        }
    }
}

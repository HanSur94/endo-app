// Bloom design system — color tokens (quick task 260615-wld).
//
// RESTYLE-ONLY foundation. These are the single source of truth for the "Bloom" Pencil palette.
// Tokens are ASSET-FREE: every color is built in code with `Color(red:green:blue:)` in the sRGB
// 0...1 space (converted from the spec hex). NO Assets.xcassets color sets are added — this keeps
// the palette greppable, diffable, and dependency-free (global constraint 3).
//
// Dark mode (quick task 261211-myi): every token is ADAPTIVE. The light value is byte-identical to the
// original spec hex (light mode looks exactly as before); the dark value is a warm plum-black variant
// chosen for WCAG-AA text contrast on the dark surfaces. Tokens are built from a dynamic `UIColor`
// provider so SwiftUI, UIKit appearance proxies (tab bar) and Swift Charts all resolve per trait.
//
// Naming: each `static let` is named EXACTLY after the spec token, e.g. `Color.canvas`,
// `Color.surfaceSunken`, `Color.plumDeep`. Downstream views reference `Color.<token>` directly.
import SwiftUI
import UIKit

extension UIColor {
    /// Build an sRGB color from an 8-bit hex triple (0...255 per channel).
    fileprivate static func bloomRGB(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: 1.0)
    }

    /// An appearance-adaptive Bloom color: `light` in light mode, `dark` in dark mode.
    ///
    /// The Android palette test reads these rows (`bloom(light: (…), dark: (…))`) to check that both
    /// apps use the same colours, so each row keeps exactly this shape.
    fileprivate static func bloom(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> UIColor {
        let l = bloomRGB(light.0, light.1, light.2)
        let d = bloomRGB(dark.0, dark.1, dark.2)
        return UIColor { traits in traits.userInterfaceStyle == .dark ? d : l }
    }

    /// INCREASE CONTRAST (issue #43): the same colour, with `light` / `dark` used instead when the system
    /// setting "Increase Contrast" is on (`accessibilityContrast == .high`). Only the tokens that are too
    /// soft for it carry such a pair: secondary and muted text, the hairline strokes and rose as a tint.
    /// `BloomContrastTests` checks their contrast against every surface.
    fileprivate func highContrast(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> UIColor {
        let l = UIColor.bloomRGB(light.0, light.1, light.2)
        let d = UIColor.bloomRGB(dark.0, dark.1, dark.2)
        return UIColor { traits in
            guard traits.accessibilityContrast == .high else { return self.resolvedColor(with: traits) }
            return traits.userInterfaceStyle == .dark ? d : l
        }
    }

    // MARK: Surfaces
    static let bloomCanvas        = bloom(light: (233, 224, 230), dark: (20, 14, 18))     // #E9E0E6 / #140E12
    static let bloomSurface       = bloom(light: (251, 248, 250), dark: (42, 32, 39))     // #FBF8FA / #2A2027
    static let bloomSurfaceSunken = bloom(light: (243, 236, 240), dark: (30, 22, 27))     // #F3ECF0 / #1E161B
    static let bloomCard          = bloom(light: (255, 255, 255), dark: (36, 27, 33))     // #FFFFFF / #241B21

    // MARK: Ink
    static let bloomInk           = bloom(light: (42, 16, 32),    dark: (246, 236, 242))  // #2A1020 / #F6ECF2
    static let bloomInkSecondary  = bloom(light: (122, 94, 112),  dark: (201, 180, 193))  // #7A5E70 / #C9B4C1
        .highContrast(light: (84, 58, 75), dark: (230, 216, 224))
    static let bloomInkMuted      = bloom(light: (169, 151, 164), dark: (157, 137, 150))  // #A997A4 / #9D8996
        .highContrast(light: (104, 78, 95), dark: (205, 188, 198))

    // MARK: Brand
    static let bloomRose          = bloom(light: (239, 110, 142), dark: (242, 128, 157))  // #EF6E8E / #F2809D
        .highContrast(light: (190, 50, 90), dark: (250, 160, 182))
    static let bloomRoseDeep      = bloom(light: (220, 79, 115),  dark: (232, 105, 138))  // #DC4F73 / #E8698A
    /// Plum as TEXT / ICON / TINT — lightened to an orchid in dark mode so it stays legible on dark cards.
    static let bloomPlum          = bloom(light: (110, 33, 83),   dark: (224, 139, 192))  // #6E2153 / #E08BC0
    /// Plum as a FILL behind white text (primary CTA, selected pills, badges) — stays a deep plum in dark.
    static let bloomPlumFill      = bloom(light: (110, 33, 83),   dark: (154, 58, 120))   // #6E2153 / #9A3A78
    static let bloomPlumDeep      = bloom(light: (74, 19, 56),    dark: (74, 19, 56))     // #4A1338
    static let bloomGold          = bloom(light: (247, 181, 68),  dark: (247, 181, 68))   // #F7B544
    static let bloomPetal         = bloom(light: (247, 227, 234), dark: (60, 34, 51))     // #F7E3EA / #3C2233
    static let bloomPetalLine     = bloom(light: (237, 217, 228), dark: (82, 48, 70))     // #EDD9E4 / #523046
        .highContrast(light: (150, 112, 134), dark: (160, 118, 144))

    // MARK: Strokes & supporting
    static let bloomStrokeSubtle  = bloom(light: (232, 220, 229), dark: (60, 46, 55))     // #E8DCE5 / #3C2E37
        .highContrast(light: (140, 118, 133), dark: (140, 120, 132))
    static let bloomTeal          = bloom(light: (61, 165, 160),  dark: (84, 190, 184))   // #3DA5A0 / #54BEB8
    static let bloomIndigo        = bloom(light: (91, 108, 176),  dark: (130, 146, 214))  // #5B6CB0 / #8292D6

    // MARK: Hero gradient (Home cycle card, white text on top)
    static let bloomHeroStart     = bloom(light: (239, 110, 142), dark: (176, 64, 102))   // rose / #B04066
    static let bloomHeroEnd       = bloom(light: (110, 33, 83),   dark: (84, 24, 64))     // plum / #541840
}

extension Color {
    // MARK: Surfaces

    /// #E9E0E6 — the warm app background canvas (dark: #140E12).
    static let canvas = Color(uiColor: .bloomCanvas)
    /// #FBF8FA — the lightest surface (sheets, raised areas) (dark: #2A2027).
    static let surface = Color(uiColor: .bloomSurface)
    /// #F3ECF0 — a slightly sunken/recessed surface (wells, segmented tracks) (dark: #1E161B).
    static let surfaceSunken = Color(uiColor: .bloomSurfaceSunken)
    /// #FFFFFF — the card fill (dark: #241B21).
    static let card = Color(uiColor: .bloomCard)

    // MARK: Ink (text)

    /// #2A1020 — primary text ink (deep plum-black; dark: #F6ECF2).
    static let ink = Color(uiColor: .bloomInk)
    /// #7A5E70 — secondary text ink (dark: #C9B4C1).
    static let inkSecondary = Color(uiColor: .bloomInkSecondary)
    /// #A997A4 — muted/tertiary text ink (eyebrows, captions) (dark: #9D8996).
    static let inkMuted = Color(uiColor: .bloomInkMuted)

    // MARK: Brand

    /// #EF6E8E — rose (gradient start, accents).
    static let rose = Color(uiColor: .bloomRose)
    /// #DC4F73 — a deeper rose.
    static let roseDeep = Color(uiColor: .bloomRoseDeep)
    /// #6E2153 — plum for text, icons and tint (dark: orchid #E08BC0).
    static let plum = Color(uiColor: .bloomPlum)
    /// #6E2153 — plum as a fill behind white text (dark: #9A3A78, keeps white text AA).
    static let plumFill = Color(uiColor: .bloomPlumFill)
    /// #4A1338 — a deeper plum (gradient end, pressed states).
    static let plumDeep = Color(uiColor: .bloomPlumDeep)
    /// #F7B544 — gold accent.
    static let gold = Color(uiColor: .bloomGold)
    /// #F7E3EA — petal (chip/active-pill tint) (dark: #3C2233).
    static let petal = Color(uiColor: .bloomPetal)
    /// #EDD9E4 — petal line/border (dark: #523046).
    static let petalLine = Color(uiColor: .bloomPetalLine)

    // MARK: Strokes & supporting

    /// #E8DCE5 — subtle 1pt card/divider stroke (dark: #3C2E37).
    static let strokeSubtle = Color(uiColor: .bloomStrokeSubtle)
    /// #3DA5A0 — teal supporting accent.
    static let teal = Color(uiColor: .bloomTeal)
    /// #5B6CB0 — indigo supporting accent.
    static let indigo = Color(uiColor: .bloomIndigo)

    // MARK: Hero gradient

    /// Home cycle-card gradient start (light: rose; dark: deepened rose so white text stays legible).
    static let heroStart = Color(uiColor: .bloomHeroStart)
    /// Home cycle-card gradient end (light: plum; dark: deep plum).
    static let heroEnd = Color(uiColor: .bloomHeroEnd)
}

#if DEBUG
#Preview("Bloom Color Tokens") {
    let swatches: [(String, Color)] = [
        ("canvas", .canvas), ("surface", .surface), ("surfaceSunken", .surfaceSunken),
        ("card", .card), ("ink", .ink), ("inkSecondary", .inkSecondary),
        ("inkMuted", .inkMuted), ("rose", .rose), ("roseDeep", .roseDeep),
        ("plum", .plum), ("plumFill", .plumFill), ("plumDeep", .plumDeep), ("gold", .gold),
        ("petal", .petal), ("petalLine", .petalLine), ("strokeSubtle", .strokeSubtle),
        ("teal", .teal), ("indigo", .indigo),
    ]
    return ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
            ForEach(swatches, id: \.0) { name, color in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(color)
                        .frame(height: 56)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.strokeSubtle))
                    Text(name).font(.caption2)
                }
            }
        }
        .padding()
    }
    .background(Color.canvas)
}
#endif

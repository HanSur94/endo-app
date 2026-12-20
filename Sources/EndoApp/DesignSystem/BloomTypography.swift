// Bloom design system — typography (quick task 260615-wld).
//
// Editorial headings use the SYSTEM serif (no bundled font files); body/UI text uses the default
// system sans. An uppercase tracked "eyebrow" style labels sections. Everything is exposed as
// `ViewModifier`s plus convenience `View` extensions (`.bloomDisplay()`, `.bloomTitle()`, `.bloomH2()`,
// `.bloomH3()`, `.bloomEyebrow()`).
//
// DYNAMIC TYPE (issue #43): every size here is the size at the default text size and SCALES with the
// user's setting, through `BloomScaledFont` (`@ScaledMetric` relative to a text style). At the default
// setting nothing looks different from the fixed sizes used before. `.bloomFont(size:…)` is the one
// place in the app that calls `Font.system(size:)` with a design size; `DynamicTypeTests` fails on
// any other fixed size that is not on its short, reasoned allow-list.
import SwiftUI

// MARK: - Scaled font

/// A system font of `size` points at the default text size that grows and shrinks with Dynamic Type
/// like the text style `relativeTo`.
struct BloomScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
         relativeTo style: Font.TextStyle = .body) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    /// A system font that is `size` points at the default text size and scales with Dynamic Type.
    func bloomFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                   relativeTo style: Font.TextStyle = .body) -> some View {
        modifier(BloomScaledFont(size: size, weight: weight, design: design, relativeTo: style))
    }
}

// MARK: - Serif heading modifiers

/// The largest editorial serif heading (~30pt semibold) — screen titles.
struct BloomDisplayModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .bloomFont(size: 30, weight: .semibold, design: .serif, relativeTo: .largeTitle)
            .foregroundStyle(Color.ink)
    }
}

/// A serif title (~28pt semibold).
struct BloomTitleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .bloomFont(size: 28, weight: .semibold, design: .serif, relativeTo: .title)
            .foregroundStyle(Color.ink)
    }
}

/// A serif section heading (~22pt semibold).
struct BloomH2Modifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .bloomFont(size: 22, weight: .semibold, design: .serif, relativeTo: .title2)
            .foregroundStyle(Color.ink)
    }
}

/// A serif sub-heading (~19pt semibold).
struct BloomH3Modifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .bloomFont(size: 19, weight: .semibold, design: .serif, relativeTo: .title3)
            .foregroundStyle(Color.ink)
    }
}

/// The uppercase tracked eyebrow label (~12pt bold, kerned, muted).
struct BloomEyebrowModifier: ViewModifier {
    var tint: Color = .inkMuted
    func body(content: Content) -> some View {
        content
            .bloomFont(size: 12, weight: .bold, relativeTo: .caption)
            .kerning(1.4)
            .textCase(.uppercase)
            .foregroundStyle(tint)
    }
}

// MARK: - View conveniences

extension View {
    func bloomDisplay() -> some View { modifier(BloomDisplayModifier()) }
    func bloomTitle() -> some View { modifier(BloomTitleModifier()) }
    func bloomH2() -> some View { modifier(BloomH2Modifier()) }
    func bloomH3() -> some View { modifier(BloomH3Modifier()) }
    func bloomEyebrow(tint: Color = .inkMuted) -> some View {
        modifier(BloomEyebrowModifier(tint: tint))
    }
}

#if DEBUG
#Preview("Bloom Typography") {
    VStack(alignment: .leading, spacing: 16) {
        Text(verbatim: "GOOD MORNING").bloomEyebrow()
        Text(verbatim: "Display heading").bloomDisplay()
        Text(verbatim: "Title heading").bloomTitle()
        Text(verbatim: "Section heading").bloomH2()
        Text(verbatim: "Sub heading").bloomH3()
        Text(verbatim: "Body copy uses the default system sans and stays highly legible at any Dynamic Type size.")
            .font(.body)
            .foregroundStyle(Color.inkSecondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(24)
    .background(Color.canvas)
}
#endif

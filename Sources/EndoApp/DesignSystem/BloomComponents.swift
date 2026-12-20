// Bloom design system — reusable components (quick task 260615-wld).
//
// RESTYLE-ONLY. Card surface, chip/pill, primary button, and eyebrow-label building blocks shared by
// every restyled screen. All asset-free, no new dependencies (global constraint 3).
import SwiftUI

// MARK: - Card

/// The Bloom card surface: white fill, 22pt corners, a 1pt subtle stroke, a soft plum-tinted shadow.
struct BloomCardModifier: ViewModifier {
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.strokeSubtle, lineWidth: 1)
            )
            .shadow(color: Color.plumFill.opacity(0.08), radius: 14, x: 0, y: 6)
    }
}

extension View {
    /// Wrap content in the standard Bloom card surface.
    func bloomCard(padding: CGFloat = 18) -> some View { modifier(BloomCardModifier(padding: padding)) }
}

// MARK: - Chip / Pill

/// A small reusable capsule chip: petal background, plum/ink text, an optional leading SF Symbol.
/// Purely presentational — pass a tint to recolor for emphasis (e.g. a gold "association" chip).
struct BloomChip: View {
    let text: String
    var systemImage: String? = nil
    var background: Color = .petal
    var foreground: Color = .plum
    var border: Color = .petalLine

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))     // 11pt at the default size
            }
            Text(text)
                .font(.caption.weight(.semibold))          // 12pt at the default size
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(background, in: Capsule())
        .overlay(Capsule().stroke(border, lineWidth: 1))
    }
}

/// Alias for `BloomChip` read as a "pill" at call sites that prefer the noun.
typealias BloomPill = BloomChip

// MARK: - Primary button

/// The plum primary CTA: full-width capsule, white label, at least 52pt tall (taller when a large
/// text size wraps the label onto two lines — issue #43), dim-on-press.
struct BloomPrimaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))                 // 17pt at the default size
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.vertical, 8)
            .padding(.horizontal, fullWidth ? 16 : 24)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 52)
            .background(Color.plumFill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    /// Apply the Bloom plum primary button style.
    func bloomPrimaryButton(fullWidth: Bool = true) -> some View {
        buttonStyle(BloomPrimaryButtonStyle(fullWidth: fullWidth))
    }
}

// MARK: - Selection cue (Differentiate Without Colour)

/// Whether a selected control needs a cue besides its colour (issue #43).
enum SelectionCue {
    /// True for a SELECTED control when the system setting "Differentiate Without Colour" is on.
    static func needsOutline(isSelected: Bool, differentiateWithoutColor: Bool) -> Bool {
        isSelected && differentiateWithoutColor
    }
}

/// Draws an outline round a selected control when "Differentiate Without Colour" is on. For controls
/// whose selected state is otherwise only a change of colour (mood faces, severity presets).
struct SelectionOutlineModifier<S: InsettableShape>: ViewModifier {
    let isSelected: Bool
    let shape: S
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    func body(content: Content) -> some View {
        content.overlay {
            if SelectionCue.needsOutline(isSelected: isSelected,
                                         differentiateWithoutColor: differentiateWithoutColor) {
                shape.strokeBorder(Color.ink, lineWidth: 2)
            }
        }
    }
}

extension View {
    /// An outline round the control while it is selected and "Differentiate Without Colour" is on.
    func selectionOutline<S: InsettableShape>(_ isSelected: Bool, in shape: S) -> some View {
        modifier(SelectionOutlineModifier(isSelected: isSelected, shape: shape))
    }
}

// MARK: - Eyebrow label

/// The uppercase tracked eyebrow text wrapper.
struct EyebrowLabel: View {
    let text: String
    var tint: Color = .inkMuted
    var body: some View {
        Text(text).bloomEyebrow(tint: tint)
    }
}

#if DEBUG
#Preview("Bloom Components") {
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            EyebrowLabel(text: "Today")

            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: "Card surface").bloomH3()
                Text(verbatim: "White fill, soft plum shadow, subtle stroke.")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                HStack {
                    BloomChip(text: "Not medical advice", systemImage: "info.circle")
                    BloomChip(text: "Gold accent", systemImage: "sparkles",
                              background: Color.gold.opacity(0.18), foreground: Color.ink, border: Color.gold.opacity(0.4))
                }
            }
            .bloomCard()

            Button {} label: { Text(verbatim: "Primary action") }
                .bloomPrimaryButton()
        }
        .padding(24)
    }
    .background(Color.canvas)
}
#endif

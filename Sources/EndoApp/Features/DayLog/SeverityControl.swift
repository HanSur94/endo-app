// Requirement: SYMP-01 / D-02 — a reusable 0–10 severity control with quick presets.
//
// A small, reusable MV-pattern view (D-12: NO ViewModel) binding an `Int` severity in `0...10`.
// It offers a slider for fine control plus mild=3 / moderate=6 / severe=9 quick presets (D-02 —
// "keep daily logging fast"). The bound value is clamped to `0...10` here as defence-in-depth so a
// bad binding can never push an out-of-range value toward the store (mirrors the Repository clamp,
// T-02-08).
//
// Carries the `daylog.severitySlider` accessibility identifier the E2E drives.
import SwiftUI

struct SeverityControl: View {
    /// The bound severity, always kept in `0...10`.
    @Binding var severity: Int

    /// D-02 quick presets. `token` is the fixed English word the accessibility identifier is built
    /// from (`daylog.severityPreset.mild` …), so the identifier never changes with the display language.
    private static let presets: [(token: String, label: String, value: Int)] = [
        ("mild", String(localized: "Mild"), 3),
        ("moderate", String(localized: "Moderate"), 6),
        ("severe", String(localized: "Severe"), 9),
    ]

    private var clampedBinding: Binding<Double> {
        Binding(
            get: { Double(min(10, max(0, severity))) },
            set: { severity = min(10, max(0, Int($0.rounded()))) }
        )
    }

    /// The severity one step up or down, kept in `0...10`. The VoiceOver adjustable action (swipe up
    /// or down on the slider) and its tests share this.
    static func stepped(_ severity: Int, _ direction: AccessibilityAdjustmentDirection) -> Int {
        let current = min(10, max(0, severity))
        switch direction {
        case .increment: return min(10, current + 1)
        case .decrement: return max(0, current - 1)
        @unknown default: return current
        }
    }

    /// What VoiceOver reads as the slider's value: the number out of ten, and the preset word when the
    /// value is exactly one of the presets ("6 of 10, Moderate").
    static func spokenValue(_ severity: Int) -> String {
        let current = min(10, max(0, severity))
        let number = String(localized: "\(current) of 10")
        if let preset = presets.first(where: { $0.value == current }) {
            return "\(number), \(preset.label)"
        }
        return number
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Severity")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                Spacer()
                Text("\(min(10, max(0, severity)))/10")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.plum)
                    .accessibilityHidden(true)     // the slider reads the value
            }

            Slider(value: clampedBinding, in: 0...10, step: 1) {
                Text("Severity")
            }
            .tint(Color.rose)
            .accessibilityIdentifier("daylog.severitySlider")
            .accessibilityValue(Self.spokenValue(severity))
            // One whole step per swipe (issue #43). Without this the system moves a slider by a tenth
            // of its range, which happens to be one step here, but only as long as the range is 0–10.
            .accessibilityAdjustableAction { direction in
                severity = Self.stepped(severity, direction)
            }

            // The presets wrap onto further lines at the largest text sizes instead of being cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { presetButtons }
                VStack(alignment: .leading, spacing: 8) { presetButtons }
            }
        }
    }

    @ViewBuilder
    private var presetButtons: some View {
        ForEach(Self.presets, id: \.value) { preset in
            let isSelected = min(10, max(0, severity)) == preset.value
            Button(preset.label) { severity = preset.value }
                .buttonStyle(.plain)
                .font(.footnote.weight(.semibold))         // 13pt at the default size
                .foregroundStyle(isSelected ? .white : Color.plum)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? Color.plumFill : Color.petal, in: Capsule())
                .overlay(Capsule().stroke(Color.petalLine, lineWidth: 1))
                .selectionOutline(isSelected, in: Capsule())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("daylog.severityPreset.\(preset.token)")
        }
    }
}

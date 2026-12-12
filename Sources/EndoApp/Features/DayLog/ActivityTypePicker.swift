// Quick 261212-spo — the activity-type single-select shared by the daily check-in and the day editor.
//
// With nineteen types a row per type made the form very long, so the types are a wrapping row of
// chips (the same chip the feelings picker uses). Each chip is ONE accessibility element with the
// type's plain label, the `.isButton` trait, `.isSelected` when chosen, and the identifier
// `<idStem>.<rawValue>` (`daylog.factor.activity.type.walking`, `checkin.activity.type.walking`).
// Selection is shown by a checkmark AND the fill, never by colour alone.
//
// HONESTY: nothing is preselected. Tapping the chosen chip again clears it ("not logged").
import SwiftUI

struct ActivityTypePicker: View {
    @Binding var selection: ActivityType?
    /// The identifier stem; the raw value is appended.
    let idStem: String

    var body: some View {
        WrappingLayout(horizontalSpacing: 8, verticalSpacing: 0) {
            ForEach(ActivityType.pickerOrder, id: \.self) { type in
                chip(type)
            }
        }
        .padding(.vertical, 4)
    }

    private func chip(_ type: ActivityType) -> some View {
        let isSelected = selection == type
        return Button {
            selection = isSelected ? nil : type
        } label: {
            HStack(spacing: 5) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                }
                Text(type.plainLabel)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(isSelected ? Color.white : Color.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isSelected ? Color.plumFill : Color.surfaceSunken, in: Capsule())
            .overlay(Capsule().stroke(isSelected ? Color.clear : Color.strokeSubtle, lineWidth: 1))
            .padding(.vertical, 4)          // 36pt capsule inside a 44pt hit area
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(idStem).\(type.rawValue)")
        .accessibilityLabel(Text(type.plainLabel))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

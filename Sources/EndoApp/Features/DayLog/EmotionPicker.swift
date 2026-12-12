// Quick 261212-dar — the feelings multi-select shared by the daily check-in and the day editor.
//
// A wrapping row of toggle chips per group ("Weighing on me" / "Lifting me up"). Each chip is ONE
// accessibility element with the feeling's plain label, the `.isButton` trait, `.isSelected` when
// chosen, and a `<prefix>.emotion.<rawValue>` identifier. Selection is shown by a checkmark AND the
// fill, never by colour alone. The visible capsule is 36pt inside a 44pt hit area.
//
// MV pattern (D-12): NO ViewModel — the host view owns the draft `Set<EmotionTag>` and writes it
// through `Repository.setEmotions` on confirm. HONESTY: an empty set is "not logged"; nothing is
// preselected and no feeling is ever carried over from another day.
import SwiftUI

/// The feelings `Section` for a `Form`. `idPrefix` is `checkin` or `daylog`.
struct EmotionPickerSection: View {
    @Binding var selection: Set<EmotionTag>
    let idPrefix: String

    var body: some View {
        Section {
            ForEach(EmotionTag.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.inkSecondary)
                        .accessibilityAddTraits(.isHeader)
                    WrappingLayout(horizontalSpacing: 8, verticalSpacing: 0) {
                        ForEach(EmotionTag.tags(in: group), id: \.self) { tag in
                            chip(tag)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            if selection.isEmpty {
                Text("Not logged").font(.subheadline).foregroundStyle(.secondary)
            }
        } header: {
            Text(EmotionCopy.sectionTitle).accessibilityIdentifier("\(idPrefix).section.emotions")
        } footer: {
            Text(EmotionCopy.footer)
        }
    }

    private func chip(_ tag: EmotionTag) -> some View {
        let isSelected = selection.contains(tag)
        return Button {
            if isSelected { selection.remove(tag) } else { selection.insert(tag) }
        } label: {
            HStack(spacing: 5) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                }
                Text(tag.plainLabel)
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
        .accessibilityIdentifier("\(idPrefix).emotion.\(tag.rawValue)")
        .accessibilityLabel(Text(tag.plainLabel))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A minimal left-aligned wrapping layout: places subviews in rows and starts a new row when the
/// next one does not fit. Each subview keeps its ideal size, capped at the row width.
struct WrappingLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = arrange(subviews: subviews, maxWidth: maxWidth)
        let width = maxWidth.isFinite ? maxWidth : rows.widest
        return CGSize(width: width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews: subviews, maxWidth: bounds.width)
        for (index, frame) in rows.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> (frames: [CGRect], height: CGFloat, widest: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if maxWidth.isFinite, size.width > maxWidth {
                size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            }
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - horizontalSpacing)
        }
        return (frames, y + rowHeight, widest)
    }
}

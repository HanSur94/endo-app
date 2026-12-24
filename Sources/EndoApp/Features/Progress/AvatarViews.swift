// Quick 261212-dar — the companion avatar: the round badge and the picker.
//
// `AvatarBadge` is the presentational circle (petal ground + the companion's illustration). `AvatarPickerView`
// lists every companion: unlocked ones can be chosen, locked ones show what unlocks them and how far
// along that is. Unlock state is DERIVED from the `DayEntry` anchors on every render
// (`LoggingProgress` → `Avatar.isUnlocked`) — only the choice is stored (`AvatarPreference`).
//
// Accessibility: each cell is one element — the animal's name as label, and "selected", or "locked"
// plus the requirement and progress, as value. Locked is conveyed by a lock glyph and text, not by
// dimming alone.
import SwiftUI
import SwiftData

/// The round avatar badge.
struct AvatarBadge: View {
    let avatar: Avatar
    var size: CGFloat = 52
    var dimmed = false

    var body: some View {
        ZStack {
            Circle().fill(Color.petal)
            Circle().stroke(Color.petalLine, lineWidth: 1)
            Image(avatar.imageName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .padding(size * 0.1)
                .opacity(dimmed ? 0.5 : 1)
                .grayscale(dimmed ? 1 : 0)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct AvatarPickerView: View {
    @Query private var days: [CurrentSchema.DayEntry]
    @AppStorage(AvatarPreference.selectedKey) private var selectedRaw = Avatar.starter.rawValue
    @AppStorage(AvatarPreference.seenUnlockedCountKey) private var seenUnlockedCount = 1

    private var progress: LoggingProgress { LoggingProgress(dates: days.map(\.localDay)) }

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)]

    var body: some View {
        let progress = progress
        let current = Avatar.resolved(storedRaw: selectedRaw, progress: progress)
        let unlockedCount = Avatar.unlocked(with: progress).count

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(AvatarCopy.intro)
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Avatar.allCases) { avatar in
                        cell(avatar, isSelected: avatar == current, progress: progress)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.canvas)
        .navigationTitle(AvatarCopy.pickerTitle)
        .navigationBarTitleDisplayMode(.inline)
        // Opening the picker is "having seen" every companion unlocked so far (clears the Home hint).
        .onAppear { seenUnlockedCount = max(seenUnlockedCount, unlockedCount) }
        .onChange(of: unlockedCount) { _, count in seenUnlockedCount = max(seenUnlockedCount, count) }
    }

    private func cell(_ avatar: Avatar, isSelected: Bool, progress: LoggingProgress) -> some View {
        let unlocked = avatar.isUnlocked(with: progress)
        let count = avatar.progressCount(with: progress)

        return Button {
            if unlocked { selectedRaw = avatar.rawValue }
        } label: {
            VStack(spacing: 8) {
                AvatarBadge(avatar: avatar, size: 76, dimmed: !unlocked)
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.white, Color.plumFill)
                        } else if !unlocked {
                            Image(systemName: "lock.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.inkSecondary)
                                .padding(5)
                                .background(Color.surface, in: Circle())
                                .overlay(Circle().stroke(Color.strokeSubtle, lineWidth: 1))
                        }
                    }
                Text(avatar.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(unlocked ? Color.ink : Color.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)   // a long name ("Eichhörnchen") shrinks instead of breaking the row
                Text(avatar.requirementText)
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)   // keeps every tile in a row the same height
                    .minimumScaleFactor(0.7)   // "90 eingetragene Tage" is wider than a tile
                if !unlocked, let count {
                    ProgressView(value: Double(count.reached), total: Double(count.needed))
                        .tint(Color.rose)
                    Text(AvatarCopy.progress(reached: count.reached, needed: count.needed))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.inkMuted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 180, alignment: .top)
            .padding(12)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? Color.plum : Color.strokeSubtle, lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("avatar.cell.\(avatar.rawValue)")
        .accessibilityLabel(Text(avatar.name))
        .accessibilityValue(Text(accessibilityValue(avatar, isSelected: isSelected, unlocked: unlocked, count: count)))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func accessibilityValue(
        _ avatar: Avatar, isSelected: Bool, unlocked: Bool, count: (reached: Int, needed: Int)?
    ) -> String {
        if isSelected { return AvatarCopy.selected }
        if unlocked { return avatar.requirementText }
        var parts = [AvatarCopy.locked, avatar.requirementText]
        if let count { parts.append(AvatarCopy.progress(reached: count.reached, needed: count.needed)) }
        return parts.joined(separator: ", ")
    }
}

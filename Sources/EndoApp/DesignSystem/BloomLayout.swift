// Bloom design system — layout for wide screens (issue #49).
import SwiftUI

enum BloomLayout {
    /// The widest a column of text or a form gets. Beyond about 70 characters a line is hard to follow,
    /// and a form row that spans an iPad in landscape puts its label and its control far apart.
    static let readableWidth: CGFloat = 700
    /// The width of the sidebar on a regular-width screen.
    static let sidebarWidth: CGFloat = 250
    /// From this width of the content area on, card lists are laid out in two columns.
    static let twoColumnMinWidth: CGFloat = 700

    /// The width of the controls column of a two-column screen (Explore).
    static let controlsColumnWidth: CGFloat = 340

    /// How many columns of cards fit into `width`.
    static func columns(forContentWidth width: CGFloat) -> Int {
        width >= twoColumnMinWidth ? 2 : 1
    }

    /// `items` in rows of `columns`, in reading order; the last row may be short.
    static func rows<T>(_ items: [T], columns: Int) -> [[T]] {
        let size = max(columns, 1)
        return stride(from: 0, to: items.count, by: size).map { Array(items[$0..<min($0 + size, items.count)]) }
    }

    /// Whether the shell shows a sidebar instead of the tab bar: an iPad at regular width (full screen,
    /// or the larger part of Split View). A large iPhone in landscape is regular width too and keeps
    /// its tab bar.
    static func usesSidebar(isPad: Bool, horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
        isPad && horizontalSizeClass == .regular
    }
}

extension View {
    /// Keep the content at a readable width and centre it. No effect on an iPhone, whose screen is
    /// narrower than the limit.
    func readableContentWidth(_ width: CGFloat = BloomLayout.readableWidth) -> some View {
        frame(maxWidth: width)
            .frame(maxWidth: .infinity)
    }

    /// The same for a whole `Form` or `List`: the canvas colour fills the space beside it.
    func readableFormWidth(
        _ width: CGFloat = BloomLayout.readableWidth, beside background: Color = .canvas
    ) -> some View {
        readableContentWidth(width)
            .background(background.ignoresSafeArea())
    }
}

// MARK: - A row of choices that still reads at the largest text sizes (issue #43)

/// Lays a small set of equal choices (the five mood values) side by side, and one under the other at
/// the accessibility text sizes: five columns on a phone leave each label about 60 points, which at
/// those sizes breaks every word letter by letter.
struct AdaptiveChoiceStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        let layout = BloomLayout.stacksChoicesVertically(dynamicTypeSize)
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        layout { content() }
    }
}

/// One choice of an `AdaptiveChoiceStack`: symbol above a small label, or beside a full-size label when
/// the choices are stacked.
struct AdaptiveChoiceLabel: View {
    let symbol: String
    let title: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if BloomLayout.stacksChoicesVertically(dynamicTypeSize) {
            HStack(spacing: 12) {
                Image(systemName: symbol).imageScale(.large)
                Text(title)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        } else {
            VStack(spacing: 4) {
                Image(systemName: symbol).imageScale(.large)
                Text(title)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

extension BloomLayout {
    /// Whether a row of choices becomes a column: at the five accessibility text sizes.
    static func stacksChoicesVertically(_ size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }
}

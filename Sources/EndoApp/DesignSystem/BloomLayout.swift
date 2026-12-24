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
    /// How wide the only card of a category gets on such a screen: the full width of an iPad in
    /// portrait beside the sidebar, and no more than that in landscape.
    static let loneCardMaxWidth: CGFloat = 760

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

// MARK: - Room for the window buttons of iPadOS 26 (issue #49)

/// In a window that is not full screen, iPadOS 26 draws its close/minimise buttons over the top leading
/// corner. A navigation bar with something in it makes room for them; a screen that starts with its own
/// title there does not. This moves the start of a scroll view down by the height of that corner. 0 in
/// full screen, on an iPhone and before iOS 26.
private struct WindowControlsClearance: ViewModifier {
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.top, height)
            .onGeometryChange(for: CGFloat.self) { proxy in
                if #available(iOS 26.0, *) { return proxy.containerCornerInsets.topLeading.height }
                return 0
            } action: { height = $0 }
    }
}

extension View {
    /// For a `ScrollView` in the top leading corner of the window whose content starts with a title.
    func clearsWindowControls() -> some View { modifier(WindowControlsClearance()) }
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

// MARK: - Hyphenated text that keeps its last line (issue #43)

/// Gives a wrapped `Text` the height it is really drawn with.
///
/// At large text sizes iOS hyphenates long words. A hyphenated `Text` can report a width that is a
/// little narrower than its own line breaks need: drawn at the width it asked for, it breaks once more,
/// needs one line more than it was given, and ends in "…". Neither `fixedSize` nor `lineLimit(nil)`
/// helps, because the height is wrong from the start.
///
/// This asks the text again at the width it reported and, while the answer is taller, takes that one.
/// The question is put a hair below the reported width: for any width from the reported one up to the
/// first proposal SwiftUI returns its cached first answer.
struct FullyWrappedLayout: Layout {
    private static let hair: CGFloat = 0.001

    private func settledSize(_ text: LayoutSubview, width: CGFloat?) -> CGSize {
        var size = text.sizeThatFits(ProposedViewSize(width: width, height: nil))
        guard width != nil else { return size }
        for _ in 0..<4 {
            let again = text.sizeThatFits(ProposedViewSize(width: size.width - Self.hair, height: nil))
            guard again.height > size.height else { break }
            size = again
        }
        return size
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        return settledSize(text, width: proposal.width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(
            at: bounds.origin, proposal: ProposedViewSize(width: bounds.width - Self.hair, height: bounds.height))
    }
}

extension View {
    /// For a `Text` that wraps over several lines: never cut off its last line (see `FullyWrappedLayout`).
    func wrapsFully() -> some View {
        FullyWrappedLayout { self }
    }
}

// Issue #49: the layout rules for wide screens, as far as they are logic.
import SwiftUI
import Testing
@testable import EndoApp

@Suite("iPad layout rules (#49)")
struct LayoutTests {

    /// The sidebar is for an iPad at regular width. An iPhone never gets it, not even a large one in
    /// landscape (regular width too); an iPad in a narrow Split View falls back to the tab bar.
    @Test func sidebarOnlyOnARegularWidthIPad() {
        #expect(BloomLayout.usesSidebar(isPad: true, horizontalSizeClass: .regular))
        #expect(!BloomLayout.usesSidebar(isPad: true, horizontalSizeClass: .compact))
        #expect(!BloomLayout.usesSidebar(isPad: false, horizontalSizeClass: .regular))
        #expect(!BloomLayout.usesSidebar(isPad: false, horizontalSizeClass: .compact))
        #expect(!BloomLayout.usesSidebar(isPad: true, horizontalSizeClass: nil))
    }

    /// No iPhone is wide enough for two columns in portrait (the widest is 440 pt), nor is the content
    /// area of an iPad in portrait beside the sidebar (820 − 250 = 570 pt); an iPad in landscape is.
    @Test func twoColumnsNeedRealWidth() {
        #expect(BloomLayout.columns(forContentWidth: 0) == 1)
        #expect(BloomLayout.columns(forContentWidth: 402) == 1)
        #expect(BloomLayout.columns(forContentWidth: 440) == 1)
        #expect(BloomLayout.columns(forContentWidth: 820 - BloomLayout.sidebarWidth) == 1)
        #expect(BloomLayout.columns(forContentWidth: 1180 - BloomLayout.sidebarWidth) == 2)
        #expect(BloomLayout.columns(forContentWidth: BloomLayout.twoColumnMinWidth) == 2)
    }

    @Test func rowsKeepReadingOrder() {
        #expect(BloomLayout.rows([1, 2, 3, 4, 5], columns: 2) == [[1, 2], [3, 4], [5]])
        #expect(BloomLayout.rows([1, 2], columns: 2) == [[1, 2]])
        #expect(BloomLayout.rows([Int](), columns: 2).isEmpty)
        #expect(BloomLayout.rows([1, 2, 3], columns: 1) == [[1], [2], [3]])
        #expect(BloomLayout.rows([1, 2, 3], columns: 0) == [[1], [2], [3]])
    }

    /// The mood row turns into a column exactly at the accessibility sizes (issue #43).
    @Test func choicesStackAtAccessibilitySizesOnly() {
        for size in DynamicTypeSize.allCases {
            #expect(BloomLayout.stacksChoicesVertically(size) == (size >= .accessibility1), "\(size)")
        }
    }

    @Test func readingWidthIsNarrowerThanAnIPad() {
        #expect(BloomLayout.readableWidth < 744, "Narrower than the narrowest iPad, or it limits nothing.")
        #expect(BloomLayout.readableWidth > 440, "Wider than any iPhone, so an iPhone is unchanged.")
    }
}

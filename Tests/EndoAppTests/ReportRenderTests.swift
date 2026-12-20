// Requirement: RPRT-01 / RPRT-02 (Phase 10, Plan 02) — the renderer's behavior proof (NOT visual diffing).
//
// Proves `ReportPDFRenderer` turns a POPULATED, honest `ReportModel` into a non-empty, multi-page,
// selectable-text, on-device VECTOR PDF whose extracted text carries the audited surfaces a clinician
// must see — and that a suppressed-user model renders the honest cycle off-state, never a phantom cycle.
//
// Method (RESEARCH §Code Examples): render → `PDFDocument(data:)` → assert `pageCount` + extract
// `PDFDocument.string` and assert STABLE substrings. `ImageRenderer` (the chart embed) is `@MainActor`,
// so the whole suite is `@MainActor`. The fixtures are assembled over an in-memory `SwiftDataRepository`
// (mirrors `ReportModelTests` / `HealthImportMergeTests`) — no CloudKit / network / UI.
import SwiftUI
import Testing
import Foundation
import PDFKit
import SwiftData
@testable import EndoApp
import EndoInsights

@MainActor
@Suite("Phase-10 ReportPDFRenderer render smoke + extracted-text honesty")
struct ReportRenderTests {

    // A stable, calendar-safe anchor (mirrors ReportModelTests).
    private let day0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeRepo() throws -> SwiftDataRepository {
        let container = try makeModelContainer(inMemory: true)
        return SwiftDataRepository(context: ModelContext(container))
    }

    /// A 90-day range ending at `day0` (wide enough to hold a multi-day populated fixture).
    private var range: DateInterval {
        let cal = Calendar.current
        return DateInterval(start: cal.date(byAdding: .day, value: -90, to: day0)!, end: day0)
    }

    private func engine(_ snapshots: [DaySnapshot], _ asOf: Date) -> [Insight] {
        InsightsEngine.insights(from: snapshots, asOf: asOf, dismissed: [])
    }


    /// A POPULATED fixture: MANUAL symptoms across many distinct days + manual lifestyle/bleeding (so the
    /// sections aggregate to Self-reported and the symptoms section clears the 3-day trend floor + renders a
    /// chart), PLUS one IMPORTED sample on a separate day (so the legend surfaces "From Apple Health"). The
    /// breadth of symptom rows + the chart + tables push the document onto a second page.
    private func populatedModel() throws -> ReportModel {
        let repo = try makeRepo()
        let cal = Calendar.current
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: day0)! }

        // Many symptom TYPES, each logged on >= 3 distinct days → a meaningful trend + a broad table.
        let types: [EndoApp.SymptomType] = [.pelvicPain, .fatigue, .headache, .lowMood, .backLegPain, .giEndoBelly]
        for (t, type) in types.enumerated() {
            for d in 0..<5 {
                try repo.upsertSymptom(type: type, severity: (t + d) % 9 + 1, on: day(-(d * 3 + 2)))
            }
        }
        // Manual lifestyle across the range (Self-reported provenance + populated daily-factor rows).
        try repo.setSleep(hours: 7, quality: .good, on: day(-5))
        try repo.setActivity(type: .walking, minutes: 30, intensity: .low, on: day(-5))
        try repo.setStress(0, on: day(-5))   // a real logged 0 (absence != 0)
        try repo.setMood(3, on: day(-7))
        try repo.setFood(tags: [.dairy], freeText: nil, on: day(-9))
        // Manual bleeding history → derived cycle (>= 2 cycles).
        for offset in [-2, -3, -30, -31, -58, -59, -86, -87] {
            try repo.setBleeding(intensity: .medium, clots: false, on: day(offset))
        }
        // ONE imported sample on a day with NO manual lifestyle → an appleHealth provenance contribution
        // (so the legend surfaces the "From Apple Health" line, RPRT-02).
        let importedKey = DayKey.key(for: day(-12))
        try repo.replaceImportedDays(domain: .sleep, in: importedKey...importedKey,
                                     with: [ImportedDayValue(dayKey: importedKey, domain: .sleep, payload: .sleep(hours: 8))])

        return try ReportModel.assemble(range: range, repository: repo, engine: engine, asOf: day0)
    }

    /// A SUPPRESSED-user fixture (plenty of bleeding history, but suppression is on) → the cycle off-state.
    private func suppressedModel() throws -> ReportModel {
        let repo = try makeRepo()
        let cal = Calendar.current
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: day0)! }
        for offset in [-2, -3, -30, -31, -58, -59] {
            try repo.setBleeding(intensity: .medium, clots: false, on: day(offset))
        }
        try repo.setSuppressed(true)
        return try ReportModel.assemble(range: range, repository: repo, engine: engine, asOf: day0)
    }

    // MARK: - RPRT-01: a non-empty, multi-page vector PDF

    @Test func generatesNonEmptyMultiPagePDF() throws {
        let model = try populatedModel()
        let data = ReportPDFRenderer.render(model: model)

        #expect(!data.isEmpty, "The renderer must produce non-empty PDF Data (RPRT-01).")
        let doc = try #require(PDFDocument(data: data), "The produced Data must be a valid PDF.")
        #expect(doc.pageCount >= 1, "A report always has at least one page.")
        #expect(doc.pageCount >= 2,
                "The populated fixture overflows onto a second page (multi-page pagination).")

        // renderToTempFile writes a real file URL Plan 03 can bind to (WR-05: nil only on write failure).
        let url = try #require(ReportPDFRenderer.renderToTempFile(model: model),
                               "A successful render writes a temp file and returns its URL (never nil).")
        #expect(url.pathExtension == "pdf", "The temp file is a .pdf URL.")
        #expect(FileManager.default.fileExists(atPath: url.path), "The PDF is written to disk.")
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - RPRT-02: the disclaimer + legend + both source labels are in the extracted text

    @Test func pdfTextContainsDisclaimerAndLegend() throws {
        let model = try populatedModel()
        let doc = try #require(PDFDocument(data: ReportPDFRenderer.render(model: model)))
        let text = try #require(doc.string, "A vector PDF exposes selectable text.")

        // A stable substring of Disclaimer.text (the prominent band renders it VERBATIM).
        #expect(text.contains("not medical advice"),
                "The prominent disclaimer band renders Disclaimer.text verbatim (RPRT-02).")
        // The source legend.
        #expect(text.contains(ReportCopy.legendIntro), "The source legend is present.")
        // BOTH source labels (manual + imported provenance both appear in the fixture).
        #expect(text.contains(ReportCopy.sourceSelfReported),
                "The 'Self-reported' label is present (manual provenance).")
        #expect(text.contains(ReportCopy.sourceAppleHealth),
                "The 'From Apple Health' label is present (imported provenance).")
    }

    // MARK: - T-10-06: a suppressed user renders the off-state, NEVER a phantom cycle

    @Test func suppressedRendersOffStateNotPhantom() throws {
        let model = try suppressedModel()
        #expect(model.cycle == .suppressed, "Fixture sanity: the model is the suppressed off-state.")

        let doc = try #require(PDFDocument(data: ReportPDFRenderer.render(model: model)))
        let text = try #require(doc.string)

        #expect(text.contains(ReportCopy.cycleSuppressed),
                "A suppressed user renders the cycle off-state line (no-phantom-cycle).")
        #expect(!text.contains(ReportCopy.cycleDayPrefix),
                "No fabricated cycle-day is rendered for a suppressed user (T-10-06).")
        #expect(!text.contains(ReportCopy.cycleNextWindowLabel),
                "No fabricated next-window is rendered for a suppressed user.")
    }

    // MARK: - Issue #48: paper size, and where the chart really lands

    /// A frame the PDF reports (origin bottom-left) in the renderer's top-left page coordinates.
    private func topLeft(_ rect: CGRect, pageHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Where `needle` is drawn on `page` (top-left coordinates), from the PDF's own text layer.
    private func drawnFrames(of needle: String, in doc: PDFDocument, page: PDFPage) -> [CGRect] {
        let height = page.bounds(for: .mediaBox).height
        return doc.findString(needle, withOptions: [])
            .filter { $0.pages.contains(page) }
            .map { topLeft($0.bounds(for: page), pageHeight: height) }
    }

    @Test(arguments: ReportPageSize.allCases)
    func pageBoundsMatchTheChosenSize(size: ReportPageSize) throws {
        let (data, layout) = ReportPDFRenderer.renderWithLayout(model: try populatedModel(), pageSize: size)
        let doc = try #require(PDFDocument(data: data))
        #expect(layout.pageSize == size.size)
        #expect(layout.pageCount == doc.pageCount)
        for index in 0..<doc.pageCount {
            let box = try #require(doc.page(at: index)).bounds(for: .mediaBox)
            #expect(abs(box.width - size.size.width) < 0.01 && abs(box.height - size.size.height) < 0.01,
                    "Every page is \(size) (\(size.size)), got \(box.size).")
        }
        // Still a text PDF, not a picture of one.
        #expect(doc.string?.contains(ReportCopy.pdfTitle) == true)
    }

    // The chart checks are one test per fact. CI prints only the names of failing tests, so a name has
    // to say which fact is wrong: where the box was reserved, or where the chart's text was really drawn.

    /// PDFKit reports a line's bounds from the font's line box, which reaches a few points past the
    /// glyphs (and so past the edge of the view the text sits at the top of).
    private static let textSlack: CGFloat = 6

    /// The rendered report for `size`, with the page the chart is on and the frames (top-left
    /// coordinates) where the chart's caption ("…, last 30 days — …", the first line inside the chart
    /// box) is found in that page's text layer.
    private func renderedChart(_ size: ReportPageSize) throws
        -> (layout: ReportPDFRenderer.Layout, chart: ReportPDFRenderer.PlacedFrame, captions: [CGRect], doc: PDFDocument) {
        let (data, layout) = ReportPDFRenderer.renderWithLayout(model: try populatedModel(), pageSize: size)
        let doc = try #require(PDFDocument(data: data))
        let chart = try #require(layout.chart, "The populated fixture draws a chart.")
        let pdfPage = try #require(doc.page(at: chart.page - 1))
        let captions = drawnFrames(of: InsightsCopy.windowLabel(.last30), in: doc, page: pdfPage)
        return (layout, chart, captions, doc)
    }

    @Test(arguments: ReportPageSize.allCases)
    func chartBoxIsInsideTheMarginsAndSharesNoPointWithTheTable(size: ReportPageSize) throws {
        let (layout, chart, _, _) = try renderedChart(size)
        #expect(!layout.symptomTable.isEmpty, "The populated fixture draws the symptom table.")
        let page = CGRect(origin: .zero, size: size.size).insetBy(dx: 55.9, dy: 55.9)
        #expect(page.contains(chart.rect), "The chart box \(chart.rect) lies inside the margins.")
        for table in layout.symptomTable {
            #expect(page.contains(table.rect))
            if table.page == chart.page {
                #expect(!table.rect.intersects(chart.rect),
                        "Chart \(chart.rect) and table \(table.rect) overlap on page \(table.page).")
            }
        }
    }

    @Test(arguments: ReportPageSize.allCases)
    func chartCaptionIsSelectableTextDrawnOnce(size: ReportPageSize) throws {
        let captions = try renderedChart(size).captions
        #expect(captions.count == 1, "Found \(captions.count) times.")
    }

    @Test(arguments: ReportPageSize.allCases)
    func chartCaptionIsDrawnInsideTheChartBox(size: ReportPageSize) throws {
        let (_, chart, captions, _) = try renderedChart(size)
        let caption = try #require(captions.first)
        let box = chart.rect.insetBy(dx: -Self.textSlack, dy: -Self.textSlack)
        #expect(box.contains(caption), "The chart caption at \(caption) is outside the chart box \(chart.rect).")
    }

    /// An upside-down chart has its caption at the bottom.
    @Test(arguments: ReportPageSize.allCases)
    func chartCaptionIsInTheUpperHalfOfTheChartBox(size: ReportPageSize) throws {
        let (_, chart, captions, _) = try renderedChart(size)
        let caption = try #require(captions.first)
        #expect(caption.midY < chart.rect.midY, "Caption at \(caption), chart box \(chart.rect).")
    }

    /// The caption is the chart view's first line, so it starts where the box starts.
    @Test(arguments: ReportPageSize.allCases)
    func chartCaptionIsAtTheTopOfTheChartBox(size: ReportPageSize) throws {
        let (_, chart, captions, _) = try renderedChart(size)
        let caption = try #require(captions.first)
        #expect(abs(caption.minY - chart.rect.minY) <= Self.textSlack, "Caption at \(caption), chart box \(chart.rect).")
    }

    @Test(arguments: ReportPageSize.allCases)
    func chartCaptionIsClearOfTheSymptomTable(size: ReportPageSize) throws {
        let (layout, chart, captions, _) = try renderedChart(size)
        let caption = try #require(captions.first)
        for table in layout.symptomTable where table.page == chart.page {
            #expect(!table.rect.intersects(caption), "The chart is drawn over the symptom table.")
        }
    }

    /// The table's own text is where the table was placed: the layout's coordinates and the PDF's agree.
    @Test(arguments: ReportPageSize.allCases)
    func symptomTableHeaderIsWhereTheTableWasPlaced(size: ReportPageSize) throws {
        let (layout, _, _, doc) = try renderedChart(size)
        let firstTable = try #require(layout.symptomTable.first)
        let tablePage = try #require(doc.page(at: firstTable.page - 1))
        let header = drawnFrames(of: ReportCopy.symptomsColRange, in: doc, page: tablePage)
        let box = firstTable.rect.insetBy(dx: -Self.textSlack, dy: -Self.textSlack)
        #expect(header.contains { box.contains($0) })
    }

    // The same facts for the transform alone: one chart, one known box, nothing else on the page.

    private var probeChart: InsightTrendChart {
        let cal = Calendar.current
        let points = [-20, -10, 0].map { InsightPoint(date: cal.date(byAdding: .day, value: $0, to: day0)!, value: 4) }
        return InsightTrendChart(points: points, window: .last30, directionWord: InsightsCopy.directionSteady,
                                 headline: "Demo", asOf: day0, inkColor: .black)
    }

    /// A box on an A4 page, as tall as the renderer makes it for the probe chart.
    private var probeBox: CGRect {
        let size = ReportPDFRenderer.chartSize(of: ReportPDFRenderer.chartRenderer(probeChart, width: 480), width: 480)
        return CGRect(x: 56, y: 300, width: size.width, height: size.height)
    }

    /// Where the caption lands when the probe chart is drawn onto an A4 page through `place`.
    /// Empty when the text is not found (mirrored text is not readable text).
    private func probeCaptions(_ place: @escaping (CGContext, (CGContext) -> Void) -> Void) throws -> [CGRect] {
        let renderer = ReportPDFRenderer.chartRenderer(probeChart, width: 480)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: ReportPageSize.a4.size)).pdfData { ctx in
            ctx.beginPage()
            renderer.render { _, draw in place(ctx.cgContext, draw) }
        }
        let doc = try #require(PDFDocument(data: data))
        let page = try #require(doc.page(at: 0))
        return drawnFrames(of: InsightsCopy.windowLabel(.last30), in: doc, page: page)
    }

    private func flippedProbeCaption() throws -> CGRect {
        let box = probeBox
        return try #require(try probeCaptions { cg, draw in
            ReportPDFRenderer.drawFlipped(in: box, context: cg, draw)
        }.first, "The caption is readable text in the PDF.")
    }

    /// The box is the chart view's own height: the caption line, the spacing and the 200 pt plot.
    @Test func chartBoxIsAsTallAsTheChartView() {
        #expect(probeBox.height >= 216)
        #expect(probeBox.height < 300)
    }

    @Test func drawFlippedPutsTheCaptionInsideTheBox() throws {
        let caption = try flippedProbeCaption()
        let box = probeBox.insetBy(dx: -Self.textSlack, dy: -Self.textSlack)
        #expect(box.contains(caption), "Caption at \(caption), box \(probeBox).")
    }

    /// The caption is the first line of the chart view: it is at the top of the box, not merely above
    /// the middle. A view centred in a box that is too short would put it above the box.
    @Test func drawFlippedPutsTheCaptionAtTheTopOfTheBox() throws {
        let caption = try flippedProbeCaption()
        #expect(abs(caption.minY - probeBox.minY) <= Self.textSlack, "Caption at \(caption), box \(probeBox).")
    }

    /// One half of the defect of issue #48: `ImageRenderer` draws with y growing up, so with a plain
    /// translate into the UIKit PDF context the chart is upside down, its caption at the bottom. If a
    /// future OS changes the convention so that this starts to hold, `drawFlipped` is the one to recheck.
    @Test func plainTranslateDoesNotPutAReadableCaptionInTheUpperHalfOfTheBox() throws {
        let box = probeBox
        let captions = try probeCaptions { cg, draw in
            cg.saveGState(); cg.translateBy(x: box.minX, y: box.minY); draw(cg); cg.restoreGState()
        }
        for caption in captions {
            #expect(!(box.insetBy(dx: -Self.textSlack, dy: -Self.textSlack).contains(caption) && caption.midY < box.midY),
                    "Caption at \(caption), box \(box).")
        }
    }

    // MARK: - Issue #42: the PDF on disk

    @Test func tempFileIsProtectedAndRemovedWithTheOthers() throws {
        let url = try #require(ReportPDFRenderer.renderToTempFile(model: try populatedModel(), pageSize: .a4))
        #expect(url.lastPathComponent.hasPrefix(ReportTempFiles.prefix))
        // The Simulator's file system does not enforce protection classes, and may not report them.
        if let protection = try FileManager.default.attributesOfItem(atPath: url.path)[.protectionKey] as? FileProtectionType {
            #expect(protection == .complete)
        }

        let other = ReportTempFiles.directory.appendingPathComponent("keep-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: other)
        defer { try? FileManager.default.removeItem(at: other) }
        #expect(ReportTempFiles.removeAll() >= 1)
        #expect(!FileManager.default.fileExists(atPath: url.path), "The report PDF is gone.")
        #expect(FileManager.default.fileExists(atPath: other.path), "Nothing else in the folder is touched.")
        #expect(ReportTempFiles.removeAll() == 0)
    }
}

@Suite("Report paper size from the region (#48)")
struct ReportPageSizeTests {
    @Test(arguments: ["en_US", "en_CA", "fr_CA", "es_MX", "es_CO", "es_CL", "en_PH", "es_VE"])
    func letterRegions(identifier: String) {
        #expect(ReportPageSize.systemDefault(for: Locale(identifier: identifier)) == .letter)
    }

    @Test(arguments: ["de_DE", "en_GB", "en_AU", "fr_FR", "es_ES", "ja_JP", "pt_BR", "en_IN", "de_CH", "en_DE"])
    func everywhereElseIsA4(identifier: String) {
        #expect(ReportPageSize.systemDefault(for: Locale(identifier: identifier)) == .a4)
    }

    /// The REGION decides, not the language: English in Germany prints on A4, German in the US on Letter.
    @Test func theRegionDecidesNotTheLanguage() {
        #expect(ReportPageSize.systemDefault(for: Locale(identifier: "en_DE")) == .a4)
        #expect(ReportPageSize.systemDefault(for: Locale(identifier: "de_US")) == .letter)
    }

    @Test func theUsersChoiceWinsOverTheRegion() {
        let germany = Locale(identifier: "de_DE"), usa = Locale(identifier: "en_US")
        #expect(ReportPageSize.resolved(storedRaw: "letter", locale: germany) == .letter)
        #expect(ReportPageSize.resolved(storedRaw: "a4", locale: usa) == .a4)
        // Never chosen, or something unreadable: the region's size.
        #expect(ReportPageSize.resolved(storedRaw: nil, locale: germany) == .a4)
        #expect(ReportPageSize.resolved(storedRaw: "", locale: usa) == .letter)
        #expect(ReportPageSize.resolved(storedRaw: "tabloid", locale: germany) == .a4)
    }

    @Test func sizesAreTheStandardOnes() {
        #expect(ReportPageSize.letter.size == CGSize(width: 612, height: 792))            // 8.5 × 11 in
        #expect(abs(ReportPageSize.a4.size.width - 210 / 25.4 * 72) < 0.01)               // 210 mm
        #expect(abs(ReportPageSize.a4.size.height - 297 / 25.4 * 72) < 0.01)              // 297 mm
    }
}

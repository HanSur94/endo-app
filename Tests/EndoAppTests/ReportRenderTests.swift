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

    @Test(arguments: ReportPageSize.allCases)
    func chartIsUprightAndClearOfTheSymptomTable(size: ReportPageSize) throws {
        let model = try populatedModel()
        let (data, layout) = ReportPDFRenderer.renderWithLayout(model: model, pageSize: size)
        let doc = try #require(PDFDocument(data: data))
        let chart = try #require(layout.chart, "The populated fixture draws a chart.")
        #expect(!layout.symptomTable.isEmpty, "The populated fixture draws the symptom table.")

        // 1. The boxes the renderer reserved: the chart is on the page, inside the margins, and shares
        //    no point with the table.
        let page = CGRect(origin: .zero, size: size.size).insetBy(dx: 55.9, dy: 55.9)
        #expect(page.contains(chart.rect), "The chart box \(chart.rect) lies inside the margins.")
        for table in layout.symptomTable {
            #expect(page.contains(table.rect))
            if table.page == chart.page {
                #expect(!table.rect.intersects(chart.rect),
                        "Chart \(chart.rect) and table \(table.rect) overlap on page \(table.page).")
            }
        }

        // 2. What was really DRAWN, read back from the PDF's text layer. The chart's caption ("…, last 30
        //    days — …") is the first line inside the chart box: it has to be found inside the box, in its
        //    upper half (an upside-down chart has it at the bottom, or outside the box altogether), and
        //    clear of the table.
        let pdfPage = try #require(doc.page(at: chart.page - 1))
        let captions = drawnFrames(of: InsightsCopy.windowLabel(.last30), in: doc, page: pdfPage)
        #expect(captions.count == 1, "The chart's caption is selectable text, drawn once (found \(captions.count)).")
        for caption in captions {
            #expect(chart.rect.insetBy(dx: -1, dy: -1).contains(caption),
                    "The chart caption at \(caption) is outside the chart box \(chart.rect).")
            #expect(caption.midY < chart.rect.midY, "The caption is at the TOP of the chart: it is upright.")
            for table in layout.symptomTable where table.page == chart.page {
                #expect(!table.rect.intersects(caption), "The chart is drawn over the symptom table.")
            }
        }
        // The table's own text is where the table was placed (the two coordinate systems agree).
        let firstTable = try #require(layout.symptomTable.first)
        let tablePage = try #require(doc.page(at: firstTable.page - 1))
        let header = drawnFrames(of: ReportCopy.symptomsColRange, in: doc, page: tablePage)
        #expect(header.contains { firstTable.rect.insetBy(dx: -1, dy: -1).contains($0) })
    }

    /// The defect of issue #48, reproduced: inside the UIKit PDF context the closure `ImageRenderer.render`
    /// hands out mirrors y, so a plain translate puts the chart upside down ABOVE its origin.
    /// `drawFlipped` puts it in its box. If a future OS changes the convention, this test says so before
    /// a user sees it.
    @Test func translateOnlyDrawsTheChartAboveItsBox_theFlipDoesNot() throws {
        let cal = Calendar.current
        let points = [-20, -10, 0].map { InsightPoint(date: cal.date(byAdding: .day, value: $0, to: day0)!, value: 4) }
        let chart = InsightTrendChart(points: points, window: .last30, directionWord: InsightsCopy.directionSteady,
                                      headline: "Demo", asOf: day0, inkColor: .black)
        let pageSize = ReportPageSize.a4.size
        let box = CGRect(x: 56, y: 400, width: 480, height: 180)

        func captionFrame(_ place: @escaping (CGContext, (CGContext) -> Void) -> Void) throws -> CGRect {
            let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize)).pdfData { ctx in
                ctx.beginPage()
                ImageRenderer(content: chart.frame(width: box.width, height: box.height)).render { _, draw in
                    place(ctx.cgContext, draw)
                }
            }
            let doc = try #require(PDFDocument(data: data))
            let page = try #require(doc.page(at: 0))
            return try #require(drawnFrames(of: InsightsCopy.windowLabel(.last30), in: doc, page: page).first)
        }

        let translateOnly = try captionFrame { cg, draw in
            cg.saveGState(); cg.translateBy(x: box.minX, y: box.minY); draw(cg); cg.restoreGState()
        }
        #expect(!box.contains(translateOnly), "The old transform: the chart leaves its box…")
        #expect(translateOnly.maxY <= box.minY + 1, "…upwards, onto whatever is above it (the table).")

        let flipped = try captionFrame { cg, draw in ReportPDFRenderer.drawFlipped(in: box, context: cg, draw) }
        #expect(box.contains(flipped))
        #expect(flipped.midY < box.midY)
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

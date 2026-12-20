// What the launch arguments ask for (issue #50).
//
// The `-uitest-*` arguments drive the UI tests, the store-screenshot tour and manual Simulator runs.
// They are read in DEBUG builds only. The App Store (Release) build always gets the defaults below, so
// no launch argument can clear consent, swap the store for an in-memory one or insert demo data there.
import Foundation

struct LaunchOptions: Equatable {
    /// `-uitest-reset`: forget consent and the remembered UI state, use an in-memory store, no iCloud.
    /// Every other option below only takes effect together with it.
    var uiTestReset = false

    var seedInsights = false            // -uitest-seed-insights
    var seedReport = false              // -uitest-seed-report
    var seedRecommendations = false     // -uitest-seed-recommendations
    var seedFlare = false               // -uitest-seed-flare
    var seedDemo = false                // -uitest-seed-demo
    var seedScrub = false               // -uitest-seed-scrub
    var seedExplore = false             // -uitest-seed-explore
    var seedExploreSuppressed = false   // -uitest-seed-explore-suppressed
    var seedScatterLink = false         // -uitest-seed-scatter-link
    var seedIrregularCycle = false      // -uitest-seed-irregular-cycle

    /// `-uitest-select-day <yyyy-MM-dd>`: the chart selection the scrub tests start with.
    var scrubDay: Date?
    /// `-uitest-scatter-axes <xSeriesID>,<ySeriesID>`: the scatter axes preset.
    var scatterAxes: [String]?
    /// `-uitest-store-health <memoryOnly|startedFresh>`: show the store-health banner.
    var storeHealthOverride: StoreHealth?
    /// `-uitest-health-seed` / `-uitest-health-denied` / `-uitest-health-empty`: the Health fixture.
    var healthFixture: HealthFixture = .none
    /// `-uitest-report-invalid-range`: the report builder starts with an inverted custom range.
    var reportInvalidRange = false
    /// `-uitest-app-lock <pass|fail,…>`: the app lock is on for this launch and a scripted authenticator
    /// gives these answers in turn (issue #42). `nil`: the real setting and the real authenticator.
    var appLockAnswers: [Bool]?

    enum HealthFixture: Equatable { case none, seed, empty }

    /// The options of this launch. Release builds ignore the arguments.
    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> LaunchOptions {
        #if DEBUG
        return parse(arguments)
        #else
        return LaunchOptions()
        #endif
    }

    #if DEBUG
    /// Defensive parse: a value is only read when it is really there, and a malformed day yields nil.
    static func parse(_ arguments: [String]) -> LaunchOptions {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        var options = LaunchOptions()
        options.uiTestReset = arguments.contains("-uitest-reset")
        options.seedInsights = arguments.contains("-uitest-seed-insights")
        options.seedReport = arguments.contains("-uitest-seed-report")
        options.seedRecommendations = arguments.contains("-uitest-seed-recommendations")
        options.seedFlare = arguments.contains("-uitest-seed-flare")
        options.seedDemo = arguments.contains("-uitest-seed-demo")
        options.seedScrub = arguments.contains("-uitest-seed-scrub")
        options.seedExplore = arguments.contains("-uitest-seed-explore")
        options.seedExploreSuppressed = arguments.contains("-uitest-seed-explore-suppressed")
        options.seedScatterLink = arguments.contains("-uitest-seed-scatter-link")
        options.seedIrregularCycle = arguments.contains("-uitest-seed-irregular-cycle")
        options.reportInvalidRange = arguments.contains("-uitest-report-invalid-range")

        if options.uiTestReset, let raw = value(after: "-uitest-select-day") {
            // Strict en_US_POSIX `yyyy-MM-dd` in the CURRENT time zone (it must match the chart's calendar).
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyy-MM-dd"
            options.scrubDay = formatter.date(from: raw).map { Calendar.current.startOfDay(for: $0) }
        }
        if options.uiTestReset, let raw = value(after: "-uitest-scatter-axes") {
            let ids = raw.split(separator: ",").map(String.init)
            if ids.count == 2 { options.scatterAxes = ids }
        }
        if options.uiTestReset, let raw = value(after: "-uitest-app-lock") {
            let answers = raw.split(separator: ",").map { $0 == "pass" }
            if !answers.isEmpty { options.appLockAnswers = answers }
        }
        switch value(after: "-uitest-store-health") {
        case "memoryOnly":   options.storeHealthOverride = .memoryOnly
        case "startedFresh": options.storeHealthOverride = .startedFresh
        default:             break
        }
        if options.uiTestReset {
            if arguments.contains("-uitest-health-seed") {
                options.healthFixture = .seed
            } else if arguments.contains("-uitest-health-denied") || arguments.contains("-uitest-health-empty") {
                options.healthFixture = .empty
            }
        }
        return options
    }
    #endif
}

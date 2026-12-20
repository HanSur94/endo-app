// App Intents for quick logging (issue #46, first slice): what Siri, the Shortcuts app, Spotlight and
// the Action button can run. They live in the app target; no extension, no App Group. The logic is in
// `QuickLog`.
//
// Not here, on purpose: the Home Screen widget. It needs a widget extension, an App Group, and the
// store moved into the group container, which is a migration of users' data and has to be its own
// change.
import AppIntents
import Foundation

/// "Log today": opens the app on today's check-in.
struct LogTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Log today"
    static let description = IntentDescription("Opens today's check-in in OpenEndo.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let dependencies = AppDependencies.current
        QuickLog.openCheckIn(
            consent: dependencies?.consentStore.state ?? .notConsented,
            router: dependencies?.checkInRouter)
        return .result()
    }
}

/// "Log pain level 6": writes today's pain level without opening the app.
struct LogPainLevelIntent: AppIntent {
    static let title: LocalizedStringResource = "Log pain level"
    static let description = IntentDescription(
        "Saves today's pain level from 0 to 10 in your OpenEndo log. Saying it again changes today's value.")
    static let openAppWhenRun = false

    @Parameter(title: "Pain level")
    var level: PainLevel

    static var parameterSummary: some ParameterSummary {
        Summary("Log pain level \(\.$level)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dependencies = AppDependencies.current
        let outcome = QuickLog.logPain(
            level: level.rawValue,
            consent: dependencies?.consentStore.state ?? .notConsented,
            context: dependencies?.modelContainer.mainContext)
        switch outcome {
        case .saved(let saved):
            dependencies?.insightsCoordinator.dataChanged()
            return .result(dialog: IntentDialog(stringLiteral: QuickLogCopy.saved(saved)))
        case .refused(let refusal):
            throw QuickLogError(message: refusal.message)
        }
    }
}

/// A refusal, said to the user in their language.
struct QuickLogError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(stringLiteral: message) }
}

/// 0 to 10 as a fixed list, so the level can be part of the spoken phrase ("Log pain level 6 in
/// OpenEndo"): a phrase can only carry a parameter with a known set of values.
enum PainLevel: Int, AppEnum, CaseIterable {
    case level0 = 0, level1, level2, level3, level4, level5, level6, level7, level8, level9, level10

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pain level"

    static let caseDisplayRepresentations: [PainLevel: DisplayRepresentation] = [
        .level0: "0", .level1: "1", .level2: "2", .level3: "3", .level4: "4", .level5: "5",
        .level6: "6", .level7: "7", .level8: "8", .level9: "9", .level10: "10",
    ]
}

/// The shortcuts that exist without any setup. The German phrases are in `AppShortcuts.xcstrings`.
struct OpenEndoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogTodayIntent(),
            phrases: [
                "Log today in \(.applicationName)",
                "Open my \(.applicationName) check-in",
            ],
            shortTitle: "Log today",
            systemImageName: "square.and.pencil")
        AppShortcut(
            intent: LogPainLevelIntent(),
            phrases: [
                "Log pain level \(\.$level) in \(.applicationName)",
                "Log pain level in \(.applicationName)",
            ],
            shortTitle: "Log pain level",
            systemImageName: "waveform.path.ecg")
    }
}

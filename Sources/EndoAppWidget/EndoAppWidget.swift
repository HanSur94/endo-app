// The Home Screen widget (issue #46): whether today is logged, and the current run of days. A tap opens
// the check-in. It reads one small file (`WidgetSnapshot`) and nothing else; all rules and all texts are
// in `Sources/Shared/WidgetSnapshot.swift`, where the app's unit tests reach them.
import SwiftUI
import WidgetKit

@main
struct EndoAppWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSchedule.kind, provider: TodayProvider()) { entry in
            TodayWidgetView(day: entry.day)
                .containerBackground(Color.card, for: .widget)
                .widgetURL(WidgetLink.checkIn)
        }
        .configurationDisplayName(Text(verbatim: "OpenEndo"))
        .description(WidgetCopy.galleryDescription)
        .supportedFamilies([.systemSmall])
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    /// `nil`: nothing to tell (see `WidgetSnapshot`).
    let day: WidgetSnapshot.Day?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: .now, day: nil) }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(Self.entries(for: WidgetSnapshotStore.shared.read(), from: .now)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let entries = Self.entries(for: WidgetSnapshotStore.shared.read(), from: .now)
        // Read the file again after midnight; if iOS is late, the entries already cover it.
        completion(Timeline(entries: entries, policy: .after(entries[1].date)))
    }

    private static func entries(for snapshot: WidgetSnapshot?, from now: Date) -> [TodayEntry] {
        WidgetSchedule.dates(from: now).map { TodayEntry(date: $0, day: snapshot?.day(on: $0)) }
    }
}

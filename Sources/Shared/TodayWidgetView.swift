// What the widget looks like (issue #46). In the shared folder so the app can preview and test it.
import SwiftUI
import WidgetKit

struct TodayWidgetView: View {
    /// `nil`: only the neutral "Log today".
    let day: WidgetSnapshot.Day?

    private var isLogged: Bool { day?.isLogged == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: isLogged ? "checkmark.circle.fill" : "square.and.pencil")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.plum)
                .widgetAccentable()
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(isLogged ? WidgetCopy.todayDone : WidgetCopy.logToday)
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Color.ink)
                .minimumScaleFactor(0.6)
            if let day, day.streak > 0 {
                Label(WidgetCopy.streakLine(day.streak), systemImage: "flame")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

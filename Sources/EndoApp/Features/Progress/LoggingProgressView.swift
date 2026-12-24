// Quick 261212-dar — "which day is completed" + streaks: the Home week strip and the progress screen.
//
// Everything here is DERIVED from the `DayEntry` anchors via the pure `LoggingProgress` (see that file
// for what counts as a completed day). No ViewModel (MV, D-12): the screen reads `@Query` and presents
// the existing `DayLogEditorView` for a tapped day.
//
// Accessibility: a day is one element — the full date as label, "logged" / "not logged" (plus
// "today") as value. A logged day carries a checkmark glyph as well as the fill, so the state is
// never colour-only (the same rule as the body map's severity, Pitfall 4).
//
// Tone: the figures are a mirror, not a duty — there is no "streak lost" state, no warning colour,
// no notification. `ProgressCopy.gentleNote` says so in words.
import SwiftUI
import SwiftData

// MARK: - Week strip (Home)

/// The last seven days ending today, one tappable circle each.
struct WeekStripView: View {
    let progress: LoggingProgress
    var today: Date = .now
    /// Called with the start-of-day of the tapped day.
    let onSelect: (Date) -> Void

    private var days: [Date] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: today)
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: start) }
            .map { cal.startOfDay(for: $0) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                let logged = progress.isLogged(day)
                let isToday = Calendar.current.isDate(day, inSameDayAs: today)
                Button {
                    onSelect(day)
                } label: {
                    VStack(spacing: 6) {
                        Text(day, format: .dateTime.weekday(.narrow))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isToday ? Color.plum : Color.inkMuted)
                        DayDot(dayNumber: Calendar.current.component(.day, from: day),
                               logged: logged, isToday: isToday, isFuture: false, size: 34)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.week.day.\(index)")
                .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
                .accessibilityValue(Text(DayDot.accessibilityValue(logged: logged, isToday: isToday)))
            }
        }
    }
}

/// One day marker: filled + checkmark when logged, a rose ring for today, muted for a future day.
struct DayDot: View {
    let dayNumber: Int
    let logged: Bool
    let isToday: Bool
    let isFuture: Bool
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle().fill(logged ? Color.plumFill : Color.surfaceSunken)
            if logged {
                VStack(spacing: 0) {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.26, weight: .bold))
                    Text("\(dayNumber)")
                        .font(.system(size: size * 0.3, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(Color.white)
            } else {
                Text("\(dayNumber)")
                    .font(.system(size: size * 0.38, weight: .medium).monospacedDigit())
                    .foregroundStyle(isFuture ? Color.inkMuted.opacity(0.6) : Color.inkSecondary)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if isToday {
                Circle().stroke(Color.rose, lineWidth: 2).padding(-3)
            }
        }
    }

    static func accessibilityValue(logged: Bool, isToday: Bool) -> String {
        let state = logged ? ProgressCopy.logged : ProgressCopy.notLogged
        return isToday ? "\(ProgressCopy.today), \(state)" : state
    }
}

// MARK: - Progress screen

struct LoggingProgressView: View {
    @Query private var days: [CurrentSchema.DayEntry]
    @AppStorage(AvatarPreference.selectedKey) private var selectedAvatarRaw = Avatar.starter.rawValue

    /// The first day of the month on show.
    @State private var month = MonthGrid.startOfMonth(for: .now)
    @State private var editingDay: Date?

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let progress = LoggingProgress(dates: days.map(\.localDay))

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                statsRow(progress)
                calendarCard(progress)
                Text(ProgressCopy.gentleNote)
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                companionCard(progress)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.canvas)
        .navigationTitle(ProgressCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingDay) { day in
            NavigationStack { DayLogEditorView(day: day) }
        }
    }

    // MARK: Sections

    private func statsRow(_ progress: LoggingProgress) -> some View {
        HStack(spacing: 12) {
            statTile(value: progress.currentStreak, label: ProgressCopy.currentStreak, id: "progress.stat.current")
            statTile(value: progress.longestStreak, label: ProgressCopy.longestStreak, id: "progress.stat.longest")
            statTile(value: progress.totalDays, label: ProgressCopy.totalDays, id: "progress.stat.total")
        }
    }

    private func statTile(value: Int, label: String, id: String) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .bloomFont(size: 30, weight: .semibold, design: .serif, relativeTo: .largeTitle)
                .monospacedDigit()
                .foregroundStyle(Color.plum)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .bloomCard(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text("\(value)"))
        .accessibilityIdentifier(id)
    }

    private func calendarCard(_ progress: LoggingProgress) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let cells = MonthGrid.cells(for: month, calendar: cal)
        let isCurrentMonth = month >= MonthGrid.startOfMonth(for: .now, calendar: cal)

        return VStack(alignment: .leading, spacing: 12) {
            EyebrowLabel(text: ProgressCopy.calendarTitle)
            HStack {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Previous month")
                .accessibilityIdentifier("progress.calendar.previous")
                Spacer()
                Text(month, format: .dateTime.month(.wide).year())
                    .bloomH3()
                    .accessibilityIdentifier("progress.calendar.month")
                Spacer()
                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .disabled(isCurrentMonth)   // nothing to see in a month that has not begun
                .accessibilityLabel("Next month")
                .accessibilityIdentifier("progress.calendar.next")
            }
            .foregroundStyle(Color.plum)

            LazyVGrid(columns: gridColumns, spacing: 6) {
                ForEach(Array(MonthGrid.weekdaySymbols(calendar: cal).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.inkMuted)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    if let day = cell {
                        dayCell(day, progress: progress, today: today)
                    } else {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    }
                }
            }
        }
        .bloomCard()
    }

    private func dayCell(_ day: Date, progress: LoggingProgress, today: Date) -> some View {
        let cal = Calendar.current
        let logged = progress.isLogged(day)
        let isToday = day == today
        let isFuture = day > today

        return Button {
            editingDay = day
        } label: {
            DayDot(dayNumber: cal.component(.day, from: day),
                   logged: logged, isToday: isToday, isFuture: isFuture, size: 36)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)   // a day that has not happened cannot be logged
        .accessibilityIdentifier("progress.day.\(MonthGrid.identifier(for: day, calendar: cal))")
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityValue(Text(DayDot.accessibilityValue(logged: logged, isToday: isToday)))
    }

    private func companionCard(_ progress: LoggingProgress) -> some View {
        let avatar = Avatar.resolved(storedRaw: selectedAvatarRaw, progress: progress)
        return NavigationLink {
            AvatarPickerView()
        } label: {
            HStack(spacing: 14) {
                AvatarBadge(avatar: avatar, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    EyebrowLabel(text: ProgressCopy.avatarTitle)
                    Text(avatar.name).bloomH3()
                    Text(ProgressCopy.chooseAvatar)
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.inkMuted)
            }
            .bloomCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("progress.companion")
    }

    private func shiftMonth(by value: Int) {
        let cal = Calendar.current
        guard let shifted = cal.date(byAdding: .month, value: value, to: month) else { return }
        let target = MonthGrid.startOfMonth(for: shifted, calendar: cal)
        guard target <= MonthGrid.startOfMonth(for: .now, calendar: cal) else { return }
        month = target
    }
}

// MARK: - Month grid math (pure — unit-tested)

enum MonthGrid {
    static func startOfMonth(for date: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: parts).map { calendar.startOfDay(for: $0) } ?? calendar.startOfDay(for: date)
    }

    /// The month's days laid out in rows of seven, with leading `nil`s so the first day sits under its
    /// weekday (respecting the calendar's first weekday). No trailing padding.
    static func cells(for month: Date, calendar: Calendar = .current) -> [Date?] {
        let first = startOfMonth(for: month, calendar: calendar)
        guard let dayRange = calendar.range(of: .day, in: .month, for: first) else { return [] }
        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let days: [Date?] = dayRange.compactMap { day in
            calendar.date(byAdding: .day, value: day - 1, to: first).map { calendar.startOfDay(for: $0) }
        }
        return Array(repeating: nil, count: leading) + days
    }

    /// The very-short weekday symbols, rotated to start at the calendar's first weekday.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        guard symbols.count == 7, (0..<7).contains(shift) else { return symbols }
        return Array(symbols[shift...] + symbols[..<shift])
    }

    /// A stable `yyyy-MM-dd` identifier for a day in the given calendar.
    static func identifier(for day: Date, calendar: Calendar = .current) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }
}

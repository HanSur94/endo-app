// Settings: times without a natural cycle (CYCL-03, D-09; issue #28).
//
// 1.1.0 had one switch, and its current position was applied to the whole history. A no-cycle time is
// now a PERIOD with a first and a last day: the switch starts one today or ends the current one, the
// start of the current one can be moved back, and earlier ones are listed and can be removed. Days
// inside a period are left out of cycle estimates; days before and after it are not.
//
// The rows are the append-only `TreatmentState` history 1.1.0 already wrote, so nothing is converted:
// what a user switched on in 1.1.0 is a period that started on the day they switched it on.
import SwiftUI
import SwiftData

struct NoCycleSection: View {
    /// Called after any change, so the insights are recomputed.
    var onChange: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    /// Observed directly, so the section follows a backup import, an erase or a change from iCloud.
    @Query private var states: [CurrentSchema.TreatmentState]

    private var periods: [NoCyclePeriod] { NoCyclePeriod.periods(from: states) }
    private var current: NoCyclePeriod? { periods.last.flatMap { $0.endKey == nil ? $0 : nil } }
    private var earlier: [NoCyclePeriod] { periods.filter { $0.endKey != nil }.reversed() }

    private var repository: SwiftDataRepository { SwiftDataRepository(context: modelContext) }

    var body: some View {
        Section {
            Toggle(isOn: activeBinding) {
                Text("Cycle tracking is off")
            }
            .accessibilityIdentifier("settings.suppressedToggle")

            if let current {
                DatePicker(selection: startBinding(for: current), in: ...Date.now, displayedComponents: .date) {
                    Text("No cycle since")
                }
                .accessibilityIdentifier("settings.noCycle.since")
            }

            ForEach(earlier) { period in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Earlier time without a cycle")
                            .font(.subheadline)
                        Text(Self.rangeText(period))
                            .font(.footnote)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                    Button("Remove", role: .destructive) {
                        try? repository.deleteNoCyclePeriod(period)
                        onChange()
                    }
                    .buttonStyle(.borderless)
                }
                .accessibilityElement(children: .combine)
            }
        } footer: {
            Text("""
                Turn this on if you don't have a cycle right now — for example on continuous \
                treatment. OpenEndo stops showing any cycle estimate, and you can still log \
                symptoms and bleeding as usual. Days in such a time are left out of cycle \
                estimates; days before and after it are not.
                """)
        }
    }

    /// On: a no-cycle time starts today. Off: the current one ends (yesterday was its last day).
    private var activeBinding: Binding<Bool> {
        Binding(
            get: { NoCyclePeriod.isActive(states) },
            set: { newValue in
                try? repository.setSuppressed(newValue)
                onChange()
            }
        )
    }

    private func startBinding(for period: NoCyclePeriod) -> Binding<Date> {
        Binding(
            get: { period.start },
            set: { newValue in
                try? repository.setCurrentNoCyclePeriodStart(newValue)
                onChange()
            }
        )
    }

    /// "3 Mar 2026 – 20 May 2026", in the user's language.
    static func rangeText(_ period: NoCyclePeriod) -> String {
        guard let end = period.end else { return period.start.formatted(date: .abbreviated, time: .omitted) }
        return (period.start..<max(period.start, end).addingTimeInterval(1))
            .formatted(.interval.day().month(.abbreviated).year())
    }
}

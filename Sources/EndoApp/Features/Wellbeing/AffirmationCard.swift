// Quick 261212-dar — the daily affirmation card on Home.
//
// One line from `Affirmations`, stable for the calendar day. "Show a different one" steps through the
// list for this view only — nothing is stored, tomorrow starts from tomorrow's line again. The card
// can be turned off in Settings (`AffirmationCopy.enabledKey`).
//
// Presentational only: no data is read, nothing is inferred from the person's log (an affirmation
// that reacted to a bad day would be the app commenting on their health).
import SwiftUI

struct AffirmationCard: View {
    /// The day whose line is shown (injectable for previews/tests).
    var date: Date = .now

    @State private var offset = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                EyebrowLabel(text: AffirmationCopy.eyebrow)
                Spacer()
                Image(systemName: "heart")
                    .foregroundStyle(Color.rose)
                    .accessibilityHidden(true)
            }
            Text(Affirmations.line(for: date, offset: offset))
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .id(offset)
                .transition(.opacity)
                .accessibilityIdentifier("home.affirmation.text")
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { offset += 1 }
            } label: {
                Label(AffirmationCopy.showAnother, systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.plum)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.affirmation.next")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bloomCard()
        .accessibilityIdentifier("home.affirmation")
    }
}

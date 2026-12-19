// Store health (GitHub issue #33): what the app is writing to this launch, and the banner that says so.
//
// A store that cannot be opened must never cost the user data without a word. The composition root
// (`AppDependencies`) resolves ONE of three states and the consented shell shows a banner for the two
// that are not normal. The state is launch-scoped and never persisted.
import SwiftUI

/// What the app is persisting to during this launch.
enum StoreHealth: Equatable, Sendable {
    /// The on-disk store opened normally.
    case persistent
    /// The on-disk store could not be read. It was set aside (kept, not deleted) and the app started
    /// with a new, empty on-disk store. Local-only mode only.
    case startedFresh
    /// No on-disk store could be opened; the app runs on an in-memory store and nothing logged now
    /// survives closing the app. The on-disk store was left untouched.
    case memoryOnly
}

private struct StoreHealthKey: EnvironmentKey {
    static let defaultValue: StoreHealth = .persistent
}

extension EnvironmentValues {
    /// The launch's store health, injected at the composition root.
    var storeHealth: StoreHealth {
        get { self[StoreHealthKey.self] }
        set { self[StoreHealthKey.self] = newValue }
    }
}

/// The banner shown above the tab content while the store is not in its normal state. Renders nothing
/// for `.persistent`.
struct StoreHealthBanner: View {
    let health: StoreHealth

    var body: some View {
        if let copy {
            VStack(alignment: .leading, spacing: 4) {
                Label(copy.title, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                Text(copy.body)
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.petal, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.plum, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("storeHealth.banner")
        }
    }

    private var copy: (title: String, body: String)? {
        switch health {
        case .persistent:
            return nil
        case .startedFresh:
            return (
                String(localized: "Your earlier entries could not be read"),
                String(localized: "OpenEndo started with an empty record so you can keep logging. The file it could not read was kept on this device, not deleted.")
            )
        case .memoryOnly:
            return (
                String(localized: "Nothing is being saved right now"),
                String(localized: "OpenEndo could not open your stored data, so it is running without saving. What you log now is gone when the app closes. Your stored data was not changed. Close the app completely and open it again.")
            )
        }
    }
}

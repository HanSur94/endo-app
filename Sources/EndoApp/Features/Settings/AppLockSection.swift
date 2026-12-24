// The app-lock switch in Settings (issue #42). The state machine is `AppLock`.
import SwiftUI

struct AppLockSection: View {
    @Environment(\.appLock) private var appLock
    /// A change is being confirmed with Face ID / passcode.
    @State private var changing = false

    var body: some View {
        let available = appLock.isAvailable
        Section {
            Toggle(isOn: Binding(
                get: { appLock.isEnabled },
                set: { wanted in
                    changing = true
                    Task {
                        // The switch follows the lock: it only moves if the device owner confirmed.
                        await appLock.setEnabled(wanted)
                        changing = false
                    }
                })
            ) {
                Label(AppLockCopy.toggle, systemImage: "lock")
            }
            .disabled(changing || (!available && !appLock.isEnabled))
            .accessibilityIdentifier("settings.appLock.toggle")
        } header: {
            Text(AppLockCopy.sectionTitle)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(available ? AppLockCopy.footer : AppLockCopy.unavailableFooter)
                if available { Text(WidgetCopy.lockNote) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

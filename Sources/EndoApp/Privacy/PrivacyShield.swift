// What covers the app's content (issue #42): in the app switcher, and while the app lock is closed.
//
// The cover is its OWN window above the app's window. A SwiftUI overlay would sit under any sheet the
// app has open (the check-in, the day editor), so the sheet would stay readable in the app switcher
// and behind the lock. A window above everything covers sheets, alerts and menus alike.
//
// It is shown from the UIKit notification `willResignActive`, which arrives before iOS takes the
// picture for the app switcher; SwiftUI's `scenePhase` can arrive after it.
import SwiftUI
import UIKit

@MainActor
final class PrivacyShield {
    private let lock: AppLock
    private var window: UIWindow?
    private var appIsActive = false
    /// False while the app is still launching: the launch screen is on then, and the cover must not
    /// flash up between it and the first screen.
    private var hasBeenActive = false
    private var observers: [NSObjectProtocol] = []

    init(lock: AppLock) {
        self.lock = lock
        let center = NotificationCenter.default
        // The notifications are posted on the main thread; `assumeIsolated` states that for the compiler.
        observers.append(center.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.appWillResignActive() }
        })
        observers.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.appDidEnterBackground() }
        })
        observers.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.appDidBecomeActive() }
        })
    }

    /// Whether the cover has to be up: while the app is locked, and whenever it is not in front (once it
    /// has been in front: not during launch).
    static func needsCover(appIsActive: Bool, hasBeenActive: Bool, isLocked: Bool) -> Bool {
        isLocked || (hasBeenActive && !appIsActive)
    }

    private func appWillResignActive() {
        appIsActive = false
        refresh()
    }

    private func appDidEnterBackground() {
        lock.appDidEnterBackground()
        refresh()
    }

    private func appDidBecomeActive() {
        appIsActive = true
        hasBeenActive = true
        refresh()
        Task {
            await lock.appDidBecomeActive()
            refresh()
        }
    }

    /// Show or hide the cover for the current state. Called on every life-cycle change and whenever the
    /// lock's state changes (from the root view).
    func refresh() {
        if Self.needsCover(appIsActive: appIsActive, hasBeenActive: hasBeenActive, isLocked: lock.isLocked) {
            show()
        } else {
            window?.isHidden = true
        }
        hideContentFromAccessibility(lock.isLocked)
    }

    /// While the app is locked, the app's own windows are taken out of the accessibility tree, so that
    /// VoiceOver, Switch Control and Voice Control cannot read or operate what is under the cover.
    /// `accessibilityHidden` on the SwiftUI root does not reach everything (navigation containers and
    /// sheets are hosted by UIKit); a UI test found the consent button still there behind the lock.
    private func hideContentFromAccessibility(_ hidden: Bool) {
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            for other in scene.windows where other !== window {
                other.accessibilityElementsHidden = hidden
            }
        }
    }

    private func show() {
        if window == nil {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
                return
            }
            let host = UIHostingController(rootView: PrivacyCoverView(lock: lock) { [weak self] in self?.refresh() })
            host.view.backgroundColor = .bloomCanvas
            // VoiceOver must not reach the content under the cover.
            host.view.accessibilityViewIsModal = true
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            // Above sheets and alerts of the app's own window.
            window.windowLevel = .alert + 1
            self.window = window
        }
        // Shown, but never made key: the app's window keeps its first responder and its sheets.
        window?.isHidden = false
    }
}

/// What the cover window shows: the lock screen while the app lock is closed, otherwise only the app's
/// name (that is what the app switcher shows for everybody, lock or not).
struct PrivacyCoverView: View {
    let lock: AppLock
    /// The lock's state changed: the window may have to go away.
    let stateChanged: () -> Void

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if lock.isLocked {
                lockScreen
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "heart.text.square")
                        .bloomFont(size: 44, relativeTo: .largeTitle)
                        .foregroundStyle(Color.rose)
                    Text(verbatim: "OpenEndo").bloomTitle()
                }
                .accessibilityHidden(true)
            }
        }
        .onChange(of: lock.state) { _, _ in stateChanged() }
    }

    private var lockScreen: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .bloomFont(size: 40, relativeTo: .largeTitle)
                    .foregroundStyle(Color.plum)
                    .accessibilityHidden(true)
                Text(AppLockCopy.lockedTitle)
                    .bloomTitle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("applock.title")
                Text(AppLockCopy.lockedBody)
                    .font(.body)
                    .foregroundStyle(Color.inkSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label(AppLockCopy.unlock, systemImage: "lock.open")
                }
                .bloomPrimaryButton()
                .disabled(lock.state == .authenticating)
                .padding(.top, 8)
                .accessibilityIdentifier("applock.unlockButton")
            }
            .padding(32)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
        .accessibilityIdentifier("applock.screen")
    }
}

/// The root wrapper (issue #42): while the app lock is closed the content is covered in the app's own
/// window from the first frame (the cover WINDOW above it also covers sheets, but only exists once a
/// scene is connected), and it is taken away from VoiceOver.
struct PrivacyGate<Content: View>: View {
    let lock: AppLock
    let shield: PrivacyShield
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .accessibilityHidden(lock.isLocked)
            .overlay {
                if lock.isLocked {
                    Color.canvas.ignoresSafeArea().accessibilityHidden(true)
                }
            }
            .onAppear { shield.refresh() }
            .onChange(of: lock.state) { _, _ in shield.refresh() }
    }
}

/// The app lock and its cover, made ONCE per launch. The app rebuilds its dependencies when the store
/// is reopened (consent given or withdrawn); the lock must be the same object afterwards, or a reopen
/// would open a locked app.
@MainActor
struct PrivacyServices {
    let lock: AppLock
    let shield: PrivacyShield

    static func resolve(carriedOver previous: PrivacyServices?, options: LaunchOptions) -> PrivacyServices {
        if let previous { return previous }
        let lock = makeLock(options)
        return PrivacyServices(lock: lock, shield: PrivacyShield(lock: lock))
    }

    /// The app lock of this launch: the user's setting and the system authenticator, or (Debug builds,
    /// `-uitest-app-lock`) a lock that is on with scripted answers.
    private static func makeLock(_ options: LaunchOptions) -> AppLock {
        #if DEBUG
        if let answers = options.appLockAnswers {
            return AppLock(authenticator: ScriptedDeviceAuthenticator(answers), enabledOverride: true)
        }
        if options.uiTestReset {
            // A UI test never meets a lock left on by a manual run in the same Simulator.
            return AppLock(enabledOverride: false)
        }
        #endif
        return AppLock()
    }
}

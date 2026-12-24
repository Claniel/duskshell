import SwiftUI

@main
struct DuskApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(ServerStore.shared)
                .environment(SessionManager.shared)
                .environment(AppSettings.shared)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, new in
            switch new {
            case .active:
                SessionManager.shared.cameBack()
                Cover.shared.lift()
            case .background:
                Cover.shared.close()
                SessionManager.shared.enteredBackground()
            default:
                Cover.shared.show()
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // The store cleans the Keychain on the first start, so it has to be the first thing that lives.
        _ = ServerStore.shared
        Cover.shared.isLocked = AppSettings.shared.locksApp
        return true
    }
}

struct RootView: View {
    @Environment(SessionManager.self) private var manager

    var body: some View {
        @Bindable var manager = manager
        ZStack {
            ServerListScreen()
                .accessibilityHidden(manager.current != nil)
            if let session = manager.current {
                TerminalScreen(session: session)
                    .transition(UIAccessibility.isReduceMotionEnabled ? .opacity : .move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .background(Color.sky.ignoresSafeArea())
        // Locked from the first moment, not only when the app is in front.
        .onAppear { if Cover.shared.isLocked { Cover.shared.show() } }
        .sheet(item: $manager.editing, onDismiss: { _ = manager.current?.terminal.becomeFirstResponder() }) { ServerForm(existing: $0) }
    }
}

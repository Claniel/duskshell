import SwiftUI
import UIKit

/// Lies over everything, sheets too: in the app switcher nobody sees what stands in the terminal, and with the lock
/// switched on nobody gets in without the face of the owner.
@MainActor
final class Cover {
    static let shared = Cover()

    var isLocked = false
    private var window: UIWindow?
    private let state = CoverState()
    private var isAsking = false

    func show() {
        guard window == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState != .unattached }) else { return }
        let new = UIWindow(windowScene: scene)
        new.windowLevel = .alert + 1
        new.overrideUserInterfaceStyle = .dark
        let host = UIHostingController(rootView: CoverView(state: state) { [weak self] in self?.ask() })
        host.view.backgroundColor = UIColor(Color.night)
        new.rootViewController = host
        new.isHidden = false
        window = new
    }

    /// The app is in the background.
    func close() {
        show()
        if AppSettings.shared.locksApp, !isAsking { isLocked = true }
    }

    /// The app is in front again.
    func lift() {
        guard isLocked else {
            remove()
            return
        }
        show()
        if !isAsking, !state.failed { ask() }
    }

    private func ask() {
        guard !isAsking else { return }
        isAsking = true
        state.failed = false
        Task {
            let open = await Lock.ask()
            isAsking = false
            if open {
                isLocked = false
                remove()
            } else {
                state.failed = true
            }
        }
    }

    private func remove() {
        state.failed = false
        window?.isHidden = true
        window = nil
    }
}

@MainActor @Observable
final class CoverState { var failed = false }

private struct CoverView: View {
    let state: CoverState
    let unlock: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color.night
            SettingCursor()
            Horizon().padding(.top, -HorizonView.reach + HorizonView.line)
            ZStack {
                Color.night
                if state.failed {
                    Button(T("Unlock"), action: unlock)
                        .buttonStyle(GlowButtonStyle())
                        .frame(maxWidth: 260)
                        .accessibilityIdentifier("cover.unlock")
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// The picture of the app: the cursor goes down like the sun.
struct SettingCursor: View {
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
            .fill(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.75), .glow, .rose], startPoint: .top, endPoint: .bottom))
            .frame(width: 46, height: 56)
            .accessibilityHidden(true)
    }
}

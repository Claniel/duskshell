import DuskLogic
import SwiftUI
import TerminalCore

/// The terminal has the whole height. At its top there are only small bars, one for each open terminal: a tap opens
/// the menu, a swipe leads to the neighbour. Everything below is done by `TerminalController`.
struct TerminalScreen: View {
    let session: Session
    @Binding var pull: CGFloat
    @State private var mode = GroundMode.typing
    @State private var note = FirstNote()
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ZStack(alignment: .top) {
            TerminalArea(session: session, mode: $mode, pull: $pull)
                // Down to the very edge, also behind the keyboard. It finds the upper edge of the keyboard itself.
                .ignoresSafeArea(edges: [.bottom, .horizontal])
            PillBar(session: session, note: note)
            FirstNoteView(note: note)
        }
        .environment(\.look, settings.look)
        .background(settings.look.ground.color.ignoresSafeArea())
        .statusBarHidden(mode == .reading)
        .persistentSystemOverlays(mode == .reading ? .hidden : .automatic)
        .alert(
            pasteTitle, isPresented: Binding(get: { session.pasteToConfirm != nil }, set: { if !$0 { session.pasteToConfirm = nil } }),
            presenting: session.pasteToConfirm
        ) { text in
            Button(T("Paste")) { session.pasteNow(text) }
            Button(T("Cancel"), role: .cancel) {}
        } message: { text in
            Text(T("The server may carry out every line at once.") + "\n\n" + String(text.prefix(300)))
        }
        .alert(fitTitle, isPresented: Binding(get: { session.fitter.trouble != nil }, set: { if !$0 { session.fitter.trouble = nil } }), presenting: session.fitter.trouble) { trouble in
            if trouble == .cannot {
                Button(T("Press the keys")) { session.fitter.pressKeys() }
                Button(T("Cancel"), role: .cancel) {}
            } else {
                Button(T("OK")) {}
            }
        } message: { trouble in
            switch trouble {
            case .tmux: Text(T("tmux does this by itself. It takes the size of whoever typed last, older versions take the smallest."))
            case .nothingShared: Text(T("The server says that this terminal is not in a session of screen."))
            default: Text(T("The app cannot reach the session from outside. If you are in screen, it can press ctrl and a, then F for you. Any other program would get these keys too."))
            }
        }
        .onChange(of: keepsAwake, initial: true) { UIApplication.shared.isIdleTimerDisabled = keepsAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task { await note.showOnce() }
    }

    private var keepsAwake: Bool { settings.staysAwake && session.phase == .open }

    private var fitTitle: String {
        switch session.fitter.trouble {
        case .tmux: T("Nothing to do")
        case .nothingShared: T("Nothing is shared here")
        default: T("Press the keys of screen?")
        }
    }

    private var pasteTitle: String {
        let lines = session.pasteToConfirm.map(Pasting.lines(in:)) ?? 0
        return lines == 1 ? T("Paste this line?") : T("Paste %d lines?", lines)
    }
}

/// What the small bars are for, said the first time. The bars only tell it to leave, so they are not drawn anew while a
/// finger lies on them.
@MainActor @Observable
final class FirstNote {
    private(set) var isShown = false

    func showOnce() async {
        guard !AppSettings.shared.knowsPills else { return }
        try? await Task.sleep(for: .seconds(1.2))
        // Somebody may have found the bars meanwhile.
        guard !Task.isCancelled, !AppSettings.shared.knowsPills else { return }
        withAnimation(Animation.quiet) { isShown = true }
        try? await Task.sleep(for: .seconds(9))
        guard !Task.isCancelled else { return }
        leave()
    }

    func leave() {
        if !AppSettings.shared.knowsPills { AppSettings.shared.knowsPills = true }
        guard isShown else { return }
        withAnimation(Animation.quiet) { isShown = false }
    }
}

private struct FirstNoteView: View {
    let note: FirstNote
    @Environment(\.look) private var look

    var body: some View {
        if note.isShown { words }
    }

    private var words: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(T("Tap here for the menu and all servers")).font(.subheadline.weight(.semibold))
                Text(T("Swipe here for the next terminal")).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            Button { note.leave() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Close"))
        }
        .foregroundStyle(look.onAccent.color)
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 9)
        .background(alignment: .top) {
            let ground = look.accent.color
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(ground)
                RoundedRectangle(cornerRadius: 3).fill(ground).frame(width: 14, height: 14).rotationEffect(.degrees(45)).offset(y: -5)
            }
            // Its tip lies on the bars. A finger that does what the words say has to reach them.
            .allowsHitTesting(false)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, PillBar.height + 6)
        .padding(.horizontal, 16)
        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
        .accessibilityIdentifier("hint")
    }
}

/// One small bar for each open terminal, the long one is this. They take almost no room, the finger may miss them by a
/// good deal.
struct PillBar: View {
    static let height: CGFloat = 16
    /// Below the camera of the newer phones the system leaves more room than the clock needs. Eight points of it make
    /// half a row of text.
    @MainActor static var rise: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
        return (window?.safeAreaInsets.top ?? 0) > 50 ? 8 : 0
    }

    let session: Session
    let note: FirstNote
    @Environment(SessionManager.self) private var manager
    @Environment(\.look) private var look
    /// Read so that turning the phone draws it anew.
    @Environment(\.verticalSizeClass) private var turned

    var body: some View {
        Menu { items } label: {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    ForEach(bars) { other in
                        let isThis = other.id == session.id
                        Capsule()
                            .fill(isThis ? look.accent.color : look.quiet.color.opacity(0.55))
                            .frame(width: isThis ? 28 : 12, height: 5)
                    }
                }
                .frame(height: Self.height)
                Spacer(minLength: 0)
            }
            .frame(width: max(150, CGFloat(bars.count) * 17 + 60), height: 38)
            .contentShape(Rectangle())
            .animation(Animation.quiet, value: session.id)
        }
        .menuOrder(.fixed)
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                note.leave()
                manager.step(drag.translation.width < 0 ? 1 : -1)
            })
        // The menu opens while the finger is still down and no tap is told any more, so the touch itself has to do.
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in note.leave() })
        .accessibilityLabel(session.title)
        .accessibilityHint(T("Menu, and all open terminals"))
        .accessibilityAdjustableAction { manager.step($0 == .increment ? 1 : -1) }
        .accessibilityIdentifier("pills")
        .padding(.top, turned == .compact ? 0 : -Self.rise)
    }

    /// A terminal that is still being connected for the first time belongs here too, as long as one looks at it.
    private var bars: [Session] {
        let open = manager.open
        return open.contains { $0.id == session.id } ? open : open + [session]
    }

    @ViewBuilder private var items: some View {
        Section(session.saved.map { "\(session.title), \($0.address)" } ?? session.title) {
            Button { manager.showLists() } label: { Label(T("All servers"), systemImage: "chevron.left") }
                .onAppear { note.leave() }
            Button { manager.openAnother(like: session) } label: { Label(T("New terminal here"), systemImage: "plus") }
        }
        let others = manager.open.filter { $0.id != session.id }
        if !others.isEmpty {
            Section(T("Open")) {
                ForEach(others) { other in
                    Button { manager.current = other } label: { Label(other.title, systemImage: "terminal") }
                }
            }
        }
        // One section and short names: on most phones all of it fits above the keyboard.
        Section {
            if !session.isPractice {
                Button { Task { await session.fitter.fitByHand() } } label: {
                    Label(T("Fit to this screen"), systemImage: "arrow.down.right.and.arrow.up.left")
                }
                Button { manager.wanted = .protection(session) } label: { Label(T("Encryption"), systemImage: "lock") }
            }
            Button { session.terminal.selectAll(nil) } label: { Label(T("Select all"), systemImage: "selection.pin.in.out") }
            Button { manager.wanted = .help } label: { Label(T("Help"), systemImage: "questionmark.circle") }
            // Last, because it brings its own lines above and below.
            ControlGroup {
                Button { AppSettings.shared.changeLetters(by: -1) } label: { Label(T("Smaller letters"), systemImage: "textformat.size.smaller") }
                Button { AppSettings.shared.changeLetters(by: 1) } label: { Label(T("Bigger letters"), systemImage: "textformat.size.larger") }
            }
            .controlGroupStyle(.compactMenu)
        }
        Button(role: .destructive) { manager.close(session) } label: { Label(T("Disconnect"), systemImage: "xmark") }
    }
}

private struct TerminalArea: UIViewControllerRepresentable {
    let session: Session
    @Binding var mode: GroundMode
    @Binding var pull: CGFloat

    func makeUIViewController(context: Context) -> TerminalController {
        let controller = TerminalController()
        controller.onMode = { new in withAnimation(Animation.quiet) { mode = new } }
        controller.onPull = { pulled in
            switch pulled {
            case .by(let points): pull = points
            case .back: withAnimation(Animation.quiet) { pull = 0 }
            case .away: SessionManager.shared.showLists()
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: TerminalController, context: Context) {
        controller.show(session)
    }
}

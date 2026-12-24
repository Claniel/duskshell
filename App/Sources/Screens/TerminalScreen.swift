import DuskLogic
import SwiftUI
import TerminalCore

/// The open servers. Below the title everything is done by `TerminalController`.
struct TerminalScreen: View {
    let session: Session
    @State private var mode = GroundMode.typing
    @State private var showsHelp = false
    @Environment(\.verticalSizeClass) private var height
    @Environment(SessionManager.self) private var manager

    var body: some View {
        VStack(spacing: 0) {
            if mode != .reading {
                TitleBar(session: session, showsHelp: $showsHelp)
                    .frame(height: height == .compact ? 34 : 42)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            TerminalArea(session: session, mode: $mode)
                // Down to the very edge, also behind the keyboard. It finds the upper edge of the keyboard itself.
                .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
        .background(Color.sky.ignoresSafeArea())
        .statusBarHidden(mode == .reading)
        .persistentSystemOverlays(mode == .reading ? .hidden : .automatic)
        .sheet(item: question) { HostKeySheet(question: $0, session: session).interactiveDismissDisabled() }
        .sheet(item: Binding(get: { session.proof }, set: { if $0 == nil { session.proof?.answer(nil) } })) { ProofSheet(proof: $0) }
        .sheet(isPresented: $showsHelp, onDismiss: { _ = session.terminal.becomeFirstResponder() }) { NavigationStack { HelpView(isSheet: true) } }
        .alert(
            pasteTitle, isPresented: Binding(get: { session.pasteToConfirm != nil }, set: { if !$0 { session.pasteToConfirm = nil } }),
            presenting: session.pasteToConfirm
        ) { text in
            Button(T("Paste")) { session.pasteNow(text) }
            Button(T("Cancel"), role: .cancel) {}
        } message: { text in
            Text(T("The server may carry out every line at once.") + "\n\n" + String(text.prefix(300)))
        }
        .onChange(of: keepsAwake, initial: true) { UIApplication.shared.isIdleTimerDisabled = keepsAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var keepsAwake: Bool { AppSettings.shared.staysAwake && session.phase == .open }

    private var pasteTitle: String {
        let lines = session.pasteToConfirm.map(Pasting.lines(in:)) ?? 0
        return lines == 1 ? T("Paste this line?") : T("Paste %d lines?", lines)
    }

    private var question: Binding<HostKeyQuestion?> {
        Binding(
            get: { if case .asking(let question) = session.phase { question } else { nil } },
            set: { _ in })
    }
}

private struct TerminalArea: UIViewControllerRepresentable {
    let session: Session
    @Binding var mode: GroundMode

    func makeUIViewController(context: Context) -> TerminalController {
        let controller = TerminalController()
        controller.onMode = { new in withAnimation(.easeOut(duration: 0.25)) { mode = new } }
        return controller
    }

    func updateUIViewController(_ controller: TerminalController, context: Context) {
        controller.show(session)
    }
}

private struct TitleBar: View {
    let session: Session
    @Binding var showsHelp: Bool
    @Environment(SessionManager.self) private var manager

    var body: some View {
        HStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.25)) { manager.current = nil } } label: {
                Image(systemName: "chevron.left").frame(width: 48, height: 42).contentShape(Rectangle())
            }
            .accessibilityLabel(T("All servers"))
            .accessibilityIdentifier("title.back")

            Menu {
                Section(T("Open")) {
                    ForEach(manager.sessions) { other in
                        Button { manager.current = other } label: {
                            if other.id == session.id { Label(other.title, systemImage: "checkmark") } else { Text(other.title) }
                        }
                    }
                }
                let closed = ServerStore.shared.servers.filter { manager.session(for: $0) == nil }
                if !closed.isEmpty {
                    Section(T("Connect")) {
                        ForEach(closed) { server in Button(server.title) { manager.open(server) } }
                    }
                }
            } label: {
                VStack(spacing: 3) {
                    Text(session.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.moon).lineLimit(1)
                    if manager.sessions.count > 1 {
                        HStack(spacing: 5) {
                            ForEach(manager.sessions) { other in
                                Capsule().fill(other.id == session.id ? Color.glow : Color.unlit)
                                    .frame(width: other.id == session.id ? 12 : 5, height: 3)
                            }
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 25).onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                    manager.step(drag.translation.width < 0 ? 1 : -1)
                })
            .accessibilityLabel(session.title)
            .accessibilityHint(T("Shows all open servers"))
            .accessibilityIdentifier("title.name")

            Menu {
                Button { session.terminal.selectAll(nil) } label: { Label(T("Select all"), systemImage: "selection.pin.in.out") }
                Button { bigger(1) } label: { Label(T("Bigger letters"), systemImage: "textformat.size.larger") }
                Button { bigger(-1) } label: { Label(T("Smaller letters"), systemImage: "textformat.size.smaller") }
                Button { showsHelp = true } label: { Label(T("Help"), systemImage: "questionmark.circle") }
                Divider()
                Button(role: .destructive) { manager.close(session) } label: { Label(T("Disconnect"), systemImage: "xmark") }
            } label: {
                Image(systemName: "ellipsis").frame(width: 48, height: 42).contentShape(Rectangle())
            }
            .accessibilityLabel(T("More"))
            .accessibilityIdentifier("title.more")
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(Color.glow)
    }

    private func bigger(_ step: Double) {
        let settings = AppSettings.shared
        settings.letterSize = min(max(settings.letterSize + step, AppSettings.letterSizes.lowerBound), AppSettings.letterSizes.upperBound)
    }
}

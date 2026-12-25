import DuskLogic
import SwiftUI
import TerminalCore

/// Everything that is open, with the last line that stands in it.
struct OpenScreen: View {
    @Environment(SessionManager.self) private var manager

    var body: some View {
        List {
            ListTitle(title: T("Open")) {}.cardRow(top: 8, bottom: 10)
            if manager.open.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    Text(T("No terminal is open. Tap a server, and it appears here."))
                        .foregroundStyle(Color.mist)
                    Button(T("To the servers")) { withAnimation(Animation.quiet) { manager.place = .servers } }
                        .buttonStyle(GlowButtonStyle())
                        .accessibilityIdentifier("open.servers")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardRow(top: 0)
            }
            ForEach(manager.open) { session in
                row(session)
                    .cardRow()
                    .swipeActions {
                        Button { manager.close(session) } label: { Label(T("Disconnect"), systemImage: "xmark") }.tint(.deleting)
                    }
            }
        }
        .cardList()
    }

    private func row(_ session: Session) -> some View {
        Button { manager.show(session) } label: {
            HStack(spacing: 11) {
                if let server = session.saved {
                    ServerTile(tone: ServerTile.tone(server), isConnecting: session.isConnecting)
                } else {
                    ServerTile(tone: .mist, isOutline: true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(session.title).font(.headline).foregroundStyle(Color.moon).lineLimit(1)
                    if session.phase == .open {
                        Text(verbatim: session.terminal.lastLine).font(.machine(.caption)).foregroundStyle(Color.mist)
                    } else {
                        Text(session.isConnecting ? T("Connecting…") : session.trouble?.title ?? "")
                            .font(.subheadline).foregroundStyle(session.hasFailed ? Color.warning : .mist)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 44)
            }
            .padding(.vertical, 9)
            .padding(.leading, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PressedStyle(ground: .card, pressed: .pressed))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("open.\(session.title)")
        .overlay(alignment: .trailing) {
            Button { withAnimation(Animation.quiet) { manager.close(session) } } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mist)
                    .frame(width: 48, height: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Disconnect %@", session.title))
            .accessibilityIdentifier("close.\(session.title)")
        }
    }
}

/// Why a server could not be reached, and what one can do.
struct WhySheet: View {
    let session: Session
    @Environment(SessionManager.self) private var manager
    @State private var height: CGFloat = 320

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 11) {
                    if let server = session.saved { ServerTile(tone: ServerTile.tone(server)) }
                    Text(session.title).font(.headline).foregroundStyle(Color.mist)
                }
                Text(session.trouble?.title ?? T("Connecting…"))
                    .font(.title2.weight(.semibold)).foregroundStyle(Color.moon)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("state.title")
                Text(session.trouble?.advice ?? "").foregroundStyle(Color.mist)
                VStack(spacing: 4) {
                    // The bright button is the one that helps.
                    if session.isInTheForm {
                        Button(T("Change")) { manager.wanted = .form(session.saved) }
                            .buttonStyle(GlowButtonStyle()).accessibilityIdentifier("state.change")
                        Button(T("Connect again")) { again() }
                            .buttonStyle(PlainButtonStyle()).accessibilityIdentifier("state.again")
                    } else if session.phase == .over(.hostKeyChanged) {
                        // Not encouraged.
                        Button(T("Close")) { close() }
                            .buttonStyle(GlowButtonStyle()).accessibilityIdentifier("state.close")
                        Button(T("Connect again")) { again() }
                            .buttonStyle(PlainButtonStyle()).accessibilityIdentifier("state.again")
                    } else {
                        Button(T("Connect again")) { again() }
                            .buttonStyle(GlowButtonStyle()).accessibilityIdentifier("state.again")
                        Button(T("Close")) { close() }
                            .buttonStyle(PlainButtonStyle()).accessibilityIdentifier("state.close")
                    }
                }
                .padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.night)
        .tint(.glow)
    }

    private func again() {
        manager.wanted = nil
        manager.tryAgain(session)
    }

    private func close() {
        manager.wanted = nil
        manager.close(session)
    }
}

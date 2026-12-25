import DuskLogic
import SwiftUI

/// The lists with their bar, and above them the terminal that is looked at.
struct RootView: View {
    @Environment(SessionManager.self) private var manager
    @Environment(AppSettings.self) private var settings
    /// How far a finger has pulled the terminal away from the left edge.
    @State private var pull: CGFloat = 0

    var body: some View {
        ZStack {
            ListScreens()
                .environment(\.colorScheme, .dark)
                .accessibilityHidden(manager.current != nil)
            if let session = manager.current {
                TerminalScreen(session: session, pull: $pull)
                    .offset(x: pull)
                    .transition(UIAccessibility.isReduceMotionEnabled ? .opacity : .move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .background(Color.night.ignoresSafeArea())
        // The clock and the battery have to be seen above a light terminal too.
        .preferredColorScheme(manager.current != nil && !settings.look.isDark ? .light : .dark)
        .tint(.glow)
        .sheet(item: sheet, onDismiss: manager.sheetIsGone) { sheet in
            content(of: sheet).preferredColorScheme(.dark)
        }
        .onChange(of: manager.current == nil) { pull = 0 }
        #if DEBUG
            .overlay(alignment: .top) {
                if AppInfo.isTested {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(verbatim: manager.trace).font(.system(size: 1)).lineLimit(1).frame(width: 40, height: 1).opacity(0.02)
                            .accessibilityIdentifier("trace")
                    }
                    .allowsHitTesting(false)
                }
            }
        #endif
        // Locked from the first moment, not only when the app is in front.
        .onAppear { if Cover.shared.isLocked { Cover.shared.show() } }
    }

    private var sheet: Binding<SessionManager.Sheet?> {
        Binding(get: { manager.sheet }, set: { if $0 == nil { manager.sheetIsClosed() } })
    }

    @ViewBuilder private func content(of sheet: SessionManager.Sheet) -> some View {
        switch sheet {
        case .form(let server): ServerForm(existing: server)
        case .why(let session): WhySheet(session: session)
        case .question(let session, let question): HostKeySheet(question: question, session: session).interactiveDismissDisabled()
        case .proof(let proof): ProofSheet(proof: proof)
        case .help: NavigationStack { HelpView(isSheet: true) }
        case .keyRow: NavigationStack { KeyRowEditor(isSheet: true) }
        case .command(let command): CommandForm(existing: command)
        }
    }
}

/// Servers, open terminals, settings.
struct ListScreens: View {
    @Environment(SessionManager.self) private var manager
    @State private var pages: [SettingsPage] = []

    var body: some View {
        Group {
            switch manager.place {
            case .servers: ServerListScreen()
            case .open: OpenScreen()
            case .settings: SettingsScreen(pages: $pages)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if manager.place != .settings || pages.isEmpty {
                // Nothing scrolls through the clock.
                VStack(spacing: 0) {
                    Color.night.frame(height: 1).background(Color.night, ignoresSafeAreaEdges: .top)
                    LinearGradient(colors: [.night, .night.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 10)
                }
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if manager.place != .settings || pages.isEmpty {
                // The cards fade away below the bar instead of being cut.
                LinearGradient(colors: [.night.opacity(0), .night.opacity(0.9), .night], startPoint: .top, endPoint: .bottom)
                    .frame(height: 150)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if manager.place != .settings || pages.isEmpty { FloatingBar() }
        }
        .ignoresSafeArea(.keyboard)
        .onChange(of: manager.place) { pages = [] }
    }
}

/// The bar that floats at the bottom, where the thumb is. The chosen place glides.
struct FloatingBar: View {
    /// What the lists leave free below their last row.
    static let room: CGFloat = 92

    @Environment(SessionManager.self) private var manager
    @Namespace private var glide

    var body: some View {
        HStack(spacing: 0) {
            item(.servers, T("Servers"), "server.rack", "bar.servers")
            item(.open, T("Open"), "terminal", "bar.open", count: manager.open.count)
            item(.settings, T("Settings"), "gearshape", "bar.settings")
        }
        .padding(4)
        .background(Color.card, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.line, lineWidth: 1) }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    private func item(_ place: SessionManager.Place, _ name: String, _ symbol: String, _ identifier: String, count: Int = 0) -> some View {
        let isChosen = manager.place == place
        return Button {
            Feedback.keyPressed()
            withAnimation(Animation.quiet) { manager.place = place }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                    .symbolVariant(isChosen ? .fill : .none)
                    .frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text(verbatim: "\(count)")
                                .font(.system(size: 11, weight: .bold)).monospacedDigit()
                                .foregroundStyle(Color.night)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 17, minHeight: 17)
                                .background(Color.glow, in: Capsule())
                                .overlay { Capsule().strokeBorder(isChosen ? Color.pressed : .card, lineWidth: 1.5).padding(-1.5) }
                                .offset(x: 12, y: -5)
                        }
                    }
                Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isChosen ? Color.glow : .mist)
            .frame(width: 92, height: 54)
            .background {
                if isChosen { Capsule().fill(Color.pressed).matchedGeometryEffect(id: "chosen", in: glide) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count > 0 ? "\(name), \(count)" : name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: symbol) }
    }
}

/// The wide title of a list, and what one can do at its right end.
struct ListTitle<Buttons: View>: View {
    let title: String
    @ViewBuilder var buttons: Buttons

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.landscape)
                .foregroundStyle(Color.moon)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            buttons
        }
        .frame(minHeight: 48)
    }
}

extension View {
    /// A row of a list that is drawn as a card, or stands between cards.
    func cardRow(top: CGFloat = 5, bottom: CGFloat = 5) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// What the lists of cards share. On a wide screen the cards stay in the middle, where the eyes are.
    func cardList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 10)
            .modifier(Middle(otherwise: 0))
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: FloatingBar.room) }
            .background(Color.night.ignoresSafeArea())
    }
}

/// Keeps a list as wide as a hand can reach, the whole screen still scrolls.
struct Middle: ViewModifier {
    /// The margins on a narrow screen. nil: what iOS takes.
    var otherwise: CGFloat?
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, width > 720 ? (width - 680) / 2 : otherwise, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

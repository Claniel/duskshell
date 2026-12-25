import DuskLogic
import SwiftUI
import TerminalCore

/// What one sees first: a card for each server. One tap connects, and the terminal comes when it is ready.
struct ServerListScreen: View {
    @Environment(SessionManager.self) private var manager
    @Environment(ServerStore.self) private var store
    @State private var toDelete: SavedServer?
    @State private var query = ""
    @FocusState private var isSearching: Bool

    /// With fewer servers one sees all of them at a glance.
    private static let mostWithoutSearch = 3

    private var hasSearch: Bool { store.servers.count > Self.mostWithoutSearch }
    private var found: [SavedServer] {
        guard hasSearch, !query.isEmpty else { return store.servers }
        return store.servers.filter { Search.finds(query, in: [$0.title, $0.address]) }
    }

    var body: some View {
        List {
            ListTitle(title: T("Servers")) {
                if !store.servers.isEmpty {
                    Button { manager.wanted = .form(nil) } label: { Image(systemName: "plus") }
                        .buttonStyle(RoundButtonStyle())
                        .accessibilityLabel(T("Add a server"))
                        .accessibilityIdentifier("list.add")
                }
            }
            .cardRow(top: 8, bottom: 10)

            if store.servers.isEmpty {
                empty.cardRow(top: 0, bottom: 14)
            } else {
                if hasSearch { SearchField(query: $query, isFocused: $isSearching, prompt: T("Search")).cardRow(bottom: 9) }
                ForEach(found) { server in
                    card(server)
                        .cardRow()
                        .swipeActions {
                            Button { toDelete = server } label: { Label(T("Delete"), systemImage: "trash") }.tint(.deleting)
                            Button { manager.wanted = .form(server) } label: { Label(T("Change"), systemImage: "pencil") }.tint(.pressed)
                        }
                }
                .onMove(perform: query.isEmpty ? { store.move(from: $0, to: $1) } : nil)
                if found.isEmpty {
                    Text(T("Nothing found")).foregroundStyle(Color.mist).frame(maxWidth: .infinity).cardRow(top: 24, bottom: 24)
                }
            }
            if query.isEmpty { practice.cardRow(top: store.servers.isEmpty ? 5 : 20) }
        }
        .cardList()
        .scrollDismissesKeyboard(.immediately)
        .confirmationDialog(
            toDelete.map { T("Delete “%@”?", $0.title) } ?? "",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible,
            presenting: toDelete
        ) { server in
            Button(T("Delete"), role: .destructive) {
                manager.sessions(of: server).forEach(manager.close)
                store.delete(server)
            }
        } message: { _ in
            Text(T("The password on this phone is deleted too. Nothing changes on the server."))
        }
    }

    // MARK: One server

    private func card(_ server: SavedServer) -> some View {
        let sessions = manager.sessions(of: server)
        let state = CardState(sessions)
        return Card(
            name: server.title, state: state, tile: ServerTile(tone: ServerTile.tone(server), isConnecting: state.isConnecting),
            address: server.address
        ) {
            isSearching = false
            if case .failed(let session) = state { manager.wanted = .why(session) } else { manager.open(server) }
        } menu: {
            Button { manager.wanted = .form(server) } label: { Label(T("Change"), systemImage: "pencil") }
            if state.isConnecting {
                Button { sessions.filter(\.isConnecting).forEach(manager.close) } label: { Label(T("Stop connecting"), systemImage: "xmark") }
            }
            if case .open = state {
                Button { sessions.forEach(manager.close) } label: { Label(T("Disconnect"), systemImage: "xmark") }
            }
            Button(role: .destructive) { toDelete = server } label: { Label(T("Delete"), systemImage: "trash") }
        }
    }

    private var practice: some View {
        let state = CardState(manager.sessions.filter(\.isPractice))
        return Card(
            name: T("Try it without a server"), state: state, tile: ServerTile(tone: .mist, isOutline: true),
            note: T("A practice server on this phone, no network"), identifier: "list.practice"
        ) {
            isSearching = false
            manager.openPractice()
        } menu: {
            if case .open = state {
                Button { manager.sessions.filter(\.isPractice).forEach(manager.close) } label: { Label(T("Disconnect"), systemImage: "xmark") }
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(T("Save a server once. After that one tap is enough."))
                .foregroundStyle(Color.mist)
            Button(T("Add a server")) { manager.wanted = .form(nil) }
                .buttonStyle(GlowButtonStyle())
                .accessibilityIdentifier("empty.add")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What a card has to say about its server.
@MainActor
enum CardState {
    case closed
    case connecting
    case open(Int)
    /// There is a terminal with text in it, but no connection any more.
    case interrupted
    case failed(Session)

    init(_ sessions: [Session]) {
        let open = sessions.filter { $0.wasOpen && $0.isLive }
        if sessions.contains(where: \.isConnecting) {
            self = .connecting
        } else if !open.isEmpty {
            self = .open(open.count)
        } else if sessions.contains(where: \.wasOpen) {
            self = .interrupted
        } else if let session = sessions.first(where: \.hasFailed) {
            self = .failed(session)
        } else {
            self = .closed
        }
    }

    var isConnecting: Bool { if case .connecting = self { true } else { false } }
}

/// A server: its tile, its name, and below it who and where, or what is happening.
struct Card<Tile: View, Items: View>: View {
    let name: String
    let state: CardState
    let tile: Tile
    var address = ""
    var note = ""
    var identifier: String?
    let onTap: () -> Void
    @ViewBuilder var menu: Items
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 11) {
                tile
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.headline).foregroundStyle(Color.moon).lineLimit(letters.isAccessibilitySize ? nil : 2)
                    second.lineLimit(letters.isAccessibilitySize ? nil : note.isEmpty ? 1 : 2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 40)
            }
            .padding(.vertical, 9)
            .padding(.leading, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PressedStyle(ground: .card, pressed: .pressed))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "server.\(name)")
        .contextMenu { menu }
        .overlay(alignment: .trailing) { edge }
        .animation(Animation.quiet, value: words)
    }

    @ViewBuilder private var second: some View {
        switch state {
        case .closed:
            if note.isEmpty {
                Text(verbatim: address).font(.machine(.caption)).foregroundStyle(Color.mist).truncationMode(.middle)
            } else {
                Text(note).font(.subheadline).foregroundStyle(Color.mist).minimumScaleFactor(0.8)
            }
        case .failed: Text(words).font(.subheadline).foregroundStyle(Color.warning)
        case .interrupted: Text(words).font(.subheadline).foregroundStyle(Color.mist)
        default: Text(words).font(.subheadline).foregroundStyle(Color.glow)
        }
    }

    private var words: String {
        switch state {
        case .closed: ""
        case .connecting: T("Connecting…")
        case .open(let count): count == 1 ? T("1 open") : T("%d open", count)
        case .interrupted: T("interrupted")
        case .failed(let session): session.trouble?.title ?? ""
        }
    }

    @ViewBuilder private var edge: some View {
        if case .failed = state {
            // The whole card says why, so the mark needs no button of its own.
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Color.warning)
                .frame(width: 48, height: 48)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else if Items.self != EmptyView.self, hasMenu {
            Menu { menu } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isOpen ? Color.glow : .mist)
                    .frame(width: 48, height: 52)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(T("More about %@", name))
            .accessibilityIdentifier("more.\(name)")
        }
    }

    private var isOpen: Bool { if case .open = state { true } else { false } }
    /// The practice server cannot be changed or deleted.
    private var hasMenu: Bool { note.isEmpty || isOpen }
}

/// The field above a list.
struct SearchField: View {
    @Binding var query: String
    var isFocused: FocusState<Bool>.Binding
    let prompt: String
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(look.quiet.color)
            TextField("", text: $query, prompt: Text(prompt).foregroundStyle(look.quiet.color))
                .foregroundStyle(look.text.color)
                .tint(look.accent.color)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.return)
                .focused(isFocused)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier("search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(look.quiet.color).frame(width: 34, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T("Clear the search"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 4)
        .frame(minHeight: 42)
        .background(look.raised.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { isFocused.wrappedValue = true }
    }
}

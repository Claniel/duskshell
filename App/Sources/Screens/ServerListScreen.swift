import SwiftUI
import TerminalCore

/// What one sees first: the servers on the sky, and on the ground what one can do without one.
struct ServerListScreen: View {
    @Environment(SessionManager.self) private var manager
    @Environment(ServerStore.self) private var store
    @State private var showsSettings = false
    @State private var isAdding = false
    @State private var toDelete: SavedServer?

    var body: some View {
        @Bindable var manager = manager
        NavigationStack {
            Group {
                if store.servers.isEmpty { empty } else { list }
            }
            .background(Color.sky.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { ground }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showsSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel(T("Settings"))
                        .accessibilityIdentifier("list.settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(T("Add a server"))
                        .accessibilityIdentifier("list.add")
                }
            }
            .toolbarBackground(Color.sky, for: .navigationBar)
        }
        .tint(.glow)
        .sheet(isPresented: $showsSettings) { SettingsScreen() }
        .sheet(isPresented: $isAdding) { ServerForm(existing: nil) }
        .confirmationDialog(
            toDelete.map { T("Delete “%@”?", $0.title) } ?? "",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible,
            presenting: toDelete
        ) { server in
            Button(T("Delete"), role: .destructive) {
                if let session = manager.session(for: server) { manager.close(session) }
                store.delete(server)
            }
        } message: { _ in
            Text(T("The password on this phone is deleted too. Nothing changes on the server."))
        }
    }

    private var title: some View {
        Text(T("Servers"))
            .font(.landscape)
            .foregroundStyle(Color.moon)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: With servers

    private var list: some View {
        List {
            title
                .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 10, trailing: 20))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            ForEach(store.servers) { server in
                row(server)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 6))
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(.unlit)
                    .swipeActions {
                        Button { toDelete = server } label: { Label(T("Delete"), systemImage: "trash") }.tint(Color(red: 0.62, green: 0.2, blue: 0.24))
                        Button { manager.editing = server } label: { Label(T("Change"), systemImage: "pencil") }.tint(.unlit)
                    }
            }
            .onMove { store.move(from: $0, to: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 10)
    }

    private func row(_ server: SavedServer) -> some View {
        let session = manager.session(for: server)
        return HStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.25)) { manager.open(server) } } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(server.title).font(.headline).foregroundStyle(Color.moon)
                        Text(verbatim: server.address).font(.machine()).foregroundStyle(Color.mist)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if let session {
                        Text(session.isLive ? T("open") : T("interrupted"))
                            .font(.footnote)
                            .foregroundStyle(session.isLive ? Color.glow : Color.mist)
                    }
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("server.\(server.title)")

            Menu {
                Button { manager.editing = server } label: { Label(T("Change"), systemImage: "pencil") }
                if let session {
                    Button { manager.close(session) } label: { Label(T("Disconnect"), systemImage: "xmark") }
                }
                Button(role: .destructive) { toDelete = server } label: { Label(T("Delete"), systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.mist).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .accessibilityLabel(T("More about %@", server.title))
            .accessibilityIdentifier("more.\(server.title)")
        }
    }

    // MARK: Without servers

    private var empty: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title
                Text(T("Save a server once. After that one tap is enough."))
                    .foregroundStyle(Color.mist)
                Button(T("Add a server")) { isAdding = true }
                    .buttonStyle(GlowButtonStyle())
                    .padding(.top, 10)
                    .accessibilityIdentifier("empty.add")
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Below the horizon

    private var ground: some View {
        VStack(spacing: 0) {
            Horizon()
            Button { withAnimation(.easeOut(duration: 0.25)) { manager.openPractice() } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("Try it without a server")).font(.headline).foregroundStyle(Color.moon)
                        Text(T("A practice server on this phone, no network")).font(.subheadline).foregroundStyle(Color.heather)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.glow)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("list.practice")
            .background(Color.ground.ignoresSafeArea(edges: .bottom))
        }
    }
}

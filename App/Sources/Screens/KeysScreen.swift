import SwiftUI
import TerminalCore

/// Keys for logging in without a password.
struct KeysScreen: View {
    /// The key that the form of a server will use. nil in the settings.
    var chosen: Binding<UUID?>?
    @Environment(ServerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPasting = false
    @State private var copied: UUID?
    @State private var toDelete: SavedKey?
    @State private var problem: String?

    var body: some View {
        List {
            if !store.keys.isEmpty {
                Section {
                    ForEach(store.keys) { key in row(key) }
                } footer: {
                    Text(T("Copy the public line and add it on the server to the file ~/.ssh/authorized_keys. It is not secret."))
                        .foregroundStyle(Color.mist)
                }
            }
            Section {
                Button(T("Make a new key")) { make() }.accessibilityIdentifier("keys.make")
                Button(T("Paste a key")) { isPasting = true }.accessibilityIdentifier("keys.paste")
            } footer: {
                Text(T("A new key is of the kind Ed25519. The secret half stays in the Keychain of this phone.")).foregroundStyle(Color.mist)
            }
            .listRowBackground(Color.lift)
        }
        .screenLook(T("Keys for logging in"))
        .sheet(isPresented: $isPasting) { PasteKeyForm { chosen?.wrappedValue = $0.id } }
        .alert(T("Not saved"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(T("OK")) {}
        } message: { Text(problem ?? "") }
        .confirmationDialog(
            toDelete.map { T("Delete “%@”?", $0.name) } ?? "",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible, presenting: toDelete
        ) { key in
            Button(T("Delete"), role: .destructive) { store.delete(key) }
        } message: { key in
            let servers = store.usesKey(key).map(\.title).formatted(.list(type: .and))
            Text(servers.isEmpty ? T("It cannot be brought back.") : T("These servers use it: %@. It cannot be brought back.", servers))
        }
    }

    private func row(_ key: SavedKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(key.name).font(.headline).foregroundStyle(Color.moon)
                Spacer()
                if let chosen, chosen.wrappedValue == key.id { Image(systemName: "checkmark").foregroundStyle(Color.glow) }
            }
            Text(verbatim: key.publicLine).font(.machine(.caption)).foregroundStyle(Color.mist).lineLimit(3)
            Button(copied == key.id ? T("Copied") : T("Copy the public line")) {
                UIPasteboard.general.string = key.publicLine
                copied = key.id
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Color.glow)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            guard let chosen else { return }
            chosen.wrappedValue = key.id
            dismiss()
        }
        .listRowBackground(Color.lift)
        .swipeActions { Button { toDelete = key } label: { Label(T("Delete"), systemImage: "trash") }.tint(Color(red: 0.62, green: 0.2, blue: 0.24)) }
    }

    private func make() {
        let new = SavedKey.make(name: T("Key %d", store.keys.count + 1))
        do {
            try store.add(new.key, secret: new.secret)
            chosen?.wrappedValue = new.key.id
        } catch {
            problem = T("The Keychain of the phone did not accept the key. Unlock the phone and try again.")
        }
    }
}

private struct PasteKeyForm: View {
    let onDone: (SavedKey) -> Void
    @Environment(ServerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var passphrase = ""
    @State private var needsPassphrase = false
    @State private var name = ""
    @State private var isOpening = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.machine(.caption)).frame(minHeight: 160)
                        .scrollContentBackground(.hidden)
                        .privacySensitive()
                        .accessibilityLabel(T("Secret key"))
                        .accessibilityIdentifier("keys.text")
                } footer: {
                    Text(T("The whole text of the file, with the first and the last line.")).foregroundStyle(Color.mist)
                }
                .listRowBackground(Color.lift)
                if needsPassphrase {
                    SecureField(T("Passphrase of the key"), text: $passphrase).listRowBackground(Color.lift)
                }
                TextField(T("Name"), text: $name).listRowBackground(Color.lift)
                if let problem {
                    Text(problem).foregroundStyle(Color.warning).listRowBackground(Color.clear)
                }
            }
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .screenLook(T("Paste a key"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isOpening { ProgressView() } else { Button(T("Save")) { Task { await save() } }.disabled(text.isEmpty) }
                }
            }
        }
        .tint(.glow)
        .presentationBackground(Color.sky)
    }

    private func save() async {
        isOpening = true
        defer { isOpening = false }
        let wanted = name.trimmingCharacters(in: .whitespaces)
        do {
            let new = try await SavedKey.paste(text, passphrase: passphrase, name: wanted.isEmpty ? T("Key %d", store.keys.count + 1) : wanted)
            try store.add(new.key, secret: new.secret)
            text = ""
            passphrase = ""
            onDone(new.key)
            dismiss()
        } catch let error as SSHKeyError {
            if error == .passphraseNeeded { needsPassphrase = true }
            problem = error.words
        } catch {
            problem = T("The Keychain of the phone did not accept the key. Unlock the phone and try again.")
        }
    }
}

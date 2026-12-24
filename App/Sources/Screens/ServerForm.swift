import SwiftUI
import TerminalCore

/// Adding and changing a server.
struct ServerForm: View {
    let existing: SavedServer?
    private let hasOldPassword: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(ServerStore.self) private var store
    @Environment(SessionManager.self) private var manager

    @Environment(\.dynamicTypeSize) private var letters

    @State private var address = ""
    @State private var port = ""
    @State private var username = ""
    @State private var password = ""
    @State private var showsPassword = false
    @State private var name = ""
    @State private var usesKey = false
    @State private var keyID: UUID?
    @State private var keepsRunning = false
    @State private var filledIn = false
    @State private var problem: String?
    @FocusState private var focus: Field?

    private enum Field { case address, port, username, password, name }

    init(existing: SavedServer?) {
        self.existing = existing
        hasOldPassword = existing.map { $0.login == .password && Keychain.read(.password, for: $0.id) != nil } ?? false
        guard let existing else { return }
        _address = State(initialValue: existing.server.host)
        _port = State(initialValue: String(existing.server.port))
        _username = State(initialValue: existing.server.username)
        _name = State(initialValue: existing.server.name)
        _keepsRunning = State(initialValue: existing.server.keepWorkRunning)
        if case .key(let id) = existing.login {
            _usesKey = State(initialValue: true)
            _keyID = State(initialValue: id)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section {
                    row(T("Address")) {
                        TextField("", text: $address, prompt: prompt("203.0.113.5"))
                            // Latin letters, also on a phone that is set to Cyrillic.
                            .keyboardType(.asciiCapable)
                            .focused($focus, equals: .address)
                            .accessibilityIdentifier("form.address")
                            .onChange(of: address) { old, new in
                                // Something was pasted, or the line was typed to its end.
                                if new.count > old.count + 2 || new.hasSuffix(" ") { readLine() }
                            }
                            .submitLabel(.next)
                            .onSubmit {
                                readLine()
                                if focus == .address || focus == nil { focus = .username }
                            }
                    }
                    row(T("Port")) {
                        TextField("", text: $port, prompt: prompt("22"))
                            .keyboardType(.numberPad)
                            .focused($focus, equals: .port)
                            .accessibilityIdentifier("form.port")
                    }
                    row(T("User")) {
                        TextField("", text: $username, prompt: prompt("root"))
                            .textContentType(.username)
                            .keyboardType(.asciiCapable)
                            .focused($focus, equals: .username)
                            .accessibilityIdentifier("form.user")
                            .submitLabel(.next)
                            // On a small phone the password lies behind the keyboard, so Return leads there.
                            .onSubmit { focus = usesKey ? nil : .password }
                    }
                } footer: {
                    note(filledIn
                        ? T("All fields were filled in from the line that you pasted.")
                        : T("You can paste a whole line like “%@” into the address.", "ssh root@203.0.113.5 -p 2222"))
                }

                Section {
                    Picker(T("Log in with"), selection: $usesKey) {
                        Text(T("Password")).tag(false)
                        Text(T("Key")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("form.login")
                    if usesKey { keyRows } else { passwordRow }
                } footer: {
                    note(usesKey
                        ? T("The key never leaves this phone. The server only gets its public line.")
                        : T("Stored in the Keychain of this phone, not in any backup."))
                }

                Section {
                    row(T("Name")) {
                        TextField("", text: $name, prompt: Text(T("as you like")).foregroundStyle(Color.mist))
                            .font(.body)
                            .focused($focus, equals: .name)
                            .accessibilityIdentifier("form.name")
                    }
                }

                Section {
                    Toggle(T("Keep my work running"), isOn: $keepsRunning)
                        .accessibilityIdentifier("form.keep")
                } footer: {
                    note(T("When the connection breaks, everything on the server goes on, and you come back to where you were. The server needs the program tmux for this."))
                }

                // With very big letters a button that stays would take half of the screen.
                if letters.isAccessibilitySize { Section { connectButton }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }

                if existing != nil, address != existing?.server.host || portNumber != existing?.server.port {
                    Section { note(T("With a new address the app will ask about the fingerprint again.")) }
                }
                }
                .listRowBackground(Color.lift)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color.sky)
            .foregroundStyle(Color.moon)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if !letters.isAccessibilitySize {
                    connectButton.padding(.horizontal, 20).padding(.vertical, 10).background(Color.sky)
                }
            }
            .navigationTitle(existing == nil ? T("New server") : T("Change server"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("Cancel")) { dismiss() }.accessibilityIdentifier("form.cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Save")) { save(connects: false) }
                        .disabled(!isComplete)
                        .accessibilityIdentifier("form.save")
                }
            }
            .alert(T("Not saved"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(T("OK")) {}
            } message: { Text(problem ?? "") }
            .onChange(of: focus) { old, _ in if old == .address { readLine() } }
            .onAppear { if existing == nil { focus = .address } }
        }
        .tint(.glow)
        .presentationBackground(Color.sky)
    }

    private var connectButton: some View {
        Button(T("Save and connect")) { save(connects: true) }
            .buttonStyle(GlowButtonStyle())
            .disabled(!isComplete)
            .accessibilityIdentifier("form.connect")
    }

    // MARK: Rows

    private func row<Content: View>(_ title: String, @ViewBuilder _ field: () -> Content) -> some View {
        LabeledContent {
            field()
                .font(.machine(.body))
                .foregroundStyle(Color.moon)
                .multilineTextAlignment(.trailing)
        } label: {
            Text(title).foregroundStyle(Color.mist)
        }
        .listRowBackground(Color.lift)
    }

    private func prompt(_ text: String) -> Text { Text(verbatim: text).foregroundStyle(Color.hint) }

    private func note(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(Color.mist) }

    private var passwordRow: some View {
        row(T("Password")) {
            HStack(spacing: 10) {
                let placeholder = Text(hasOldPassword ? T("unchanged") : "").foregroundStyle(Color.mist)
                Group {
                    if showsPassword {
                        TextField("", text: $password, prompt: placeholder)
                    } else {
                        SecureField("", text: $password, prompt: placeholder)
                    }
                }
                .textContentType(.password)
                .keyboardType(.asciiCapable)
                .focused($focus, equals: .password)
                .submitLabel(.done)
                .accessibilityIdentifier("form.password")
                Button { showsPassword.toggle() } label: {
                    Image(systemName: showsPassword ? "eye.slash" : "eye").frame(width: 30, height: 30)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(showsPassword ? T("Hide the password") : T("Show the password"))
            }
        }
    }

    @ViewBuilder private var keyRows: some View {
        ForEach(store.keys) { key in
            Button { keyID = key.id } label: {
                HStack {
                    Text(key.name).foregroundStyle(Color.moon)
                    Spacer()
                    if keyID == key.id { Image(systemName: "checkmark").foregroundStyle(Color.glow) }
                }
            }
            .listRowBackground(Color.lift)
            .accessibilityAddTraits(keyID == key.id ? .isSelected : [])
        }
        NavigationLink(T("Make or paste a key")) { KeysScreen(chosen: $keyID) }
            .listRowBackground(Color.lift)
            .accessibilityIdentifier("form.keys")
    }

    // MARK: Saving

    private var portNumber: Int? { port.isEmpty ? Server.standardPort : Int(port) }

    private var isComplete: Bool {
        let hasLogin = usesKey ? store.keys.contains { $0.id == keyID } : !password.isEmpty || hasOldPassword
        return !address.trimmingCharacters(in: .whitespaces).isEmpty && !username.trimmingCharacters(in: .whitespaces).isEmpty
            && portNumber.map { (1...65535).contains($0) } == true && hasLogin
    }

    private func readLine() {
        guard address.contains(where: { $0 == "@" || $0 == " " || $0 == "/" || $0.isNewline }) else { return }
        guard let line = ServerLine(address) else { return }
        address = line.host
        if let number = line.port { port = String(number) }
        if let user = line.username { username = user }
        filledIn = line.username != nil
        if username.isEmpty { focus = .username } else if !usesKey, password.isEmpty { focus = .password }
    }

    private func save(connects: Bool) {
        readLine()
        guard isComplete, let portNumber else { return }
        var saved = existing ?? SavedServer(server: Server(host: "", username: ""))
        saved.server.host = address.trimmingCharacters(in: .whitespaces)
        saved.server.port = portNumber
        saved.server.username = username.trimmingCharacters(in: .whitespaces)
        saved.server.name = name.trimmingCharacters(in: .whitespaces)
        saved.server.keepWorkRunning = keepsRunning
        saved.login = usesKey ? keyID.map { .key($0) } ?? .password : .password
        do {
            try store.save(saved, password: usesKey || password.isEmpty ? nil : password)
        } catch {
            problem = T("The Keychain of the phone did not accept the password. Unlock the phone and try again.")
            return
        }
        password = ""
        dismiss()
        guard connects else { return }
        if let session = manager.session(for: saved) { manager.close(session) }
        withAnimation(.easeOut(duration: 0.25)) { manager.open(saved) }
    }
}

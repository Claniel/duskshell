import DuskLogic
import LocalAuthentication
import SwiftUI

extension View {
    /// What all lists and forms on the sky share.
    func screenLook(_ title: String) -> some View {
        scrollContentBackground(.hidden)
            .modifier(Middle())
            .background(Color.night.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.night, for: .navigationBar)
    }
}

/// What lies behind the settings.
enum SettingsPage: Hashable {
    case row, themes, keys, help, privacy, thanks
    case licence(name: String, file: String)
}

struct SettingsScreen: View {
    @Binding var pages: [SettingsPage]
    @Environment(AppSettings.self) private var settings
    @State private var needsCode = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $pages) {
            Form {
                Section { EmptyView() } header: {
                    ListTitle(title: T("Settings")) {}.textCase(nil).padding(.horizontal, -16).padding(.bottom, -8)
                }
                Group {
                    Section(T("Letters and colours")) {
                        NavigationLink(value: SettingsPage.themes) {
                            LabeledContent(T("Theme")) { Text(settings.theme.title).foregroundStyle(Color.mist) }
                        }
                        .accessibilityIdentifier("settings.themes")
                        Stepper(value: $settings.letterSize, in: AppSettings.letterSizes, step: 1) {
                            LabeledContent(T("Size"), value: settings.letterSize.formatted(.number))
                        }
                        .accessibilityIdentifier("settings.size")
                        Text(verbatim: "root@web:~# ls -la  0Oo 1lI")
                            .font(.custom(Mono.regular, fixedSize: settings.letterSize)).foregroundStyle(settings.look.text.color).lineLimit(1)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                            .background(settings.look.ground.color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .listRowInsets(EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12))
                            .accessibilityHidden(true)
                        Picker(T("Cursor"), selection: $settings.cursor) {
                            Text(T("Block")).tag(AppSettings.Cursor.block)
                            Text(T("Line")).tag(AppSettings.Cursor.bar)
                            Text(T("Underline")).tag(AppSettings.Cursor.underline)
                        }
                        Toggle(T("Cursor blinks"), isOn: $settings.cursorBlinks)
                    }
                    Section(T("Keys and fingers")) {
                        NavigationLink(T("Arrange the key row"), value: SettingsPage.row)
                            .accessibilityIdentifier("settings.row")
                        Picker(T("Double tap"), selection: $settings.doubleTap) {
                            Text("Tab").tag(AppSettings.DoubleTap.tab)
                            Text("Shift Tab").tag(AppSettings.DoubleTap.backTab)
                            Text("Escape").tag(AppSettings.DoubleTap.escape)
                            Text("Return").tag(AppSettings.DoubleTap.enter)
                            Text(T("nothing")).tag(AppSettings.DoubleTap.nothing)
                        }
                        Picker(T("Scrolling in programs"), selection: $settings.pace) {
                            Text(T("slow")).tag(AppSettings.Pace.slow)
                            Text(T("normal")).tag(AppSettings.Pace.normal)
                            Text(T("fast")).tag(AppSettings.Pace.fast)
                        }
                        Toggle(T("Suggestions while typing"), isOn: $settings.suggests)
                            .accessibilityIdentifier("settings.suggests")
                        Toggle(T("Vibration"), isOn: $settings.vibration)
                    }
                    Section {
                        Toggle(T("Fit a shared screen to this phone"), isOn: $settings.fitsScreen)
                            .accessibilityIdentifier("settings.fits")
                    } header: {
                        Text(T("Shared terminals"))
                    } footer: {
                        Text(T("When several people are in one session of screen, all of them see it in the size of your phone until you leave.")).foregroundStyle(Color.mist)
                    }
                    Section {
                        Toggle(T("Lock with %@", Lock.name), isOn: lock)
                            .accessibilityIdentifier("settings.lock")
                        Toggle(T("Screen stays on while connected"), isOn: $settings.staysAwake)
                        NavigationLink(T("Keys for logging in"), value: SettingsPage.keys)
                    } header: {
                        Text(T("Safety"))
                    } footer: {
                        Text(T("If that does not work, the phone asks for its code.")).foregroundStyle(Color.mist)
                    }
                    Section {
                        NavigationLink(T("Help"), value: SettingsPage.help)
                            .accessibilityIdentifier("settings.help")
                        NavigationLink(T("Privacy"), value: SettingsPage.privacy)
                            .accessibilityIdentifier("settings.privacy")
                        NavigationLink(T("Thanks and licences"), value: SettingsPage.thanks)
                            .accessibilityIdentifier("settings.thanks")
                        link(T("Questions and source code"), to: AppInfo.page)
                            .accessibilityIdentifier("settings.page")
                        link(T("Claniel on GitHub"), to: AppInfo.maker)
                            .accessibilityIdentifier("settings.maker")
                    } footer: {
                        Text(verbatim: "\(AppInfo.name) \(AppInfo.version) (\(AppInfo.build))").foregroundStyle(Color.mist)
                    }
                }
                .listRowBackground(Color.card)
                .foregroundStyle(Color.moon)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: FloatingBar.room) }
            .screenLook(T("Settings"))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .row: KeyRowEditor()
                case .themes: ThemesScreen()
                case .keys: KeysScreen(chosen: nil)
                case .help: HelpView(isSheet: false)
                case .privacy: PrivacyScreen()
                case .thanks: ThanksScreen()
                case .licence(let name, let file): LicenceText(name: name, file: file)
                }
            }
            .alert(T("The phone has no code"), isPresented: $needsCode) {
                Button(T("OK")) {}
            } message: { Text(T("Set one in the settings of the phone first. Without it there is nothing that could lock the app.")) }
        }
        .tint(.glow)
    }

    /// A row that leaves the app.
    private func link(_ title: String, to page: URL) -> some View {
        Link(destination: page) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.mist)
            }
        }
    }

    /// Switching it on and off both need the face, otherwise anybody could switch it off.
    private var lock: Binding<Bool> {
        Binding(
            get: { settings.locksApp },
            set: { wanted in
                guard Lock.isPossible else {
                    needsCode = true
                    return
                }
                Task { if await Lock.ask() { settings.locksApp = wanted } }
            })
    }
}

/// The same themes as in the panel, for whoever looks for them here.
struct ThemesScreen: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                LetterSize()
                ThemeGrid()
            }
            .padding(16)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .screenLook(T("Theme"))
    }
}

/// The keys above the keyboard, in the order that somebody likes.
struct KeyRowEditor: View {
    var isSheet = false
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(settings.keyRow.keys, id: \.self) { key in
                    label(key)
                }
                .onMove { from, to in
                    guard let from = from.first else { return }
                    settings.keyRow.move(from: from, to: to)
                }
                .onDelete { places in
                    for key in places.map({ settings.keyRow.keys[$0] }) { settings.keyRow.remove(key) }
                }
            } header: {
                Text(T("In the row")).foregroundStyle(Color.mist)
            }
            Section {
                ForEach(settings.keyRow.unused, id: \.self) { key in
                    Button { withAnimation { settings.keyRow.add(key) } } label: {
                        HStack {
                            label(key)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(Color.glow)
                        }
                    }
                    .listRowBackground(Color.card)
                }
            } header: {
                Text(T("More keys")).foregroundStyle(Color.mist)
            }
            Section {
                Button(T("Back to the usual row")) { withAnimation { settings.keyRow = KeyRow() } }
                    .foregroundStyle(Color.glow)
            }
            .listRowBackground(Color.card)
        }
        .environment(\.editMode, .constant(.active))
        .screenLook(T("Key row"))
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .confirmationAction) { Button(T("Done")) { dismiss() }.accessibilityIdentifier("row.done") }
            }
        }
        .tint(.glow)
        .presentationBackground(Color.night)
    }

    private func label(_ key: KeyID) -> some View {
        HStack(spacing: 14) {
            Group {
                if let symbol = key.symbol { Image(systemName: symbol) } else { Text(verbatim: key.label).font(.machine(.body)) }
            }
            .foregroundStyle(Color.moon).frame(minWidth: 52, alignment: .leading)
            Text(key.spoken == key.label ? "" : key.spoken).font(.footnote).foregroundStyle(Color.mist)
        }
        .listRowBackground(Color.card)
        .accessibilityElement(children: .combine)
    }
}

/// Face ID, Touch ID or the code of the phone.
@MainActor
enum Lock {
    /// What this phone has.
    static var name: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return T("the code of the phone")
        }
    }

    static var isPossible: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    static func ask(_ reason: String = T("To open your servers")) async -> Bool {
        let context = LAContext()
        var error: NSError?
        // A phone without a code cannot protect anything, so nobody may be locked out there.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

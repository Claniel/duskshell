import DuskLogic
import LocalAuthentication
import SwiftUI

extension View {
    /// What all lists and forms on the sky share.
    func screenLook(_ title: String) -> some View {
        scrollContentBackground(.hidden)
            .background(Color.sky.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.sky, for: .navigationBar)
    }
}

struct SettingsScreen: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var needsCode = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Group {
                    Section(T("Letters")) {
                        Stepper(value: $settings.letterSize, in: AppSettings.letterSizes, step: 1) {
                            LabeledContent(T("Size"), value: settings.letterSize.formatted(.number))
                        }
                        .accessibilityIdentifier("settings.size")
                        Text(verbatim: "root@web:~# ls  абвгд  0Oo 1lI")
                            .font(.custom(Mono.regular, fixedSize: settings.letterSize)).foregroundStyle(Color.moon).lineLimit(1)
                            .accessibilityHidden(true)
                        Picker(T("Cursor"), selection: $settings.cursor) {
                            Text(T("Block")).tag(AppSettings.Cursor.block)
                            Text(T("Line")).tag(AppSettings.Cursor.bar)
                            Text(T("Underline")).tag(AppSettings.Cursor.underline)
                        }
                        Toggle(T("Cursor blinks"), isOn: $settings.cursorBlinks)
                    }
                    Section(T("Keys and fingers")) {
                        NavigationLink(T("Arrange the key row")) { KeyRowEditor() }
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
                        Toggle(T("Vibration"), isOn: $settings.vibration)
                    }
                    Section {
                        Toggle(T("Lock with %@", Lock.name), isOn: lock)
                            .accessibilityIdentifier("settings.lock")
                        Toggle(T("Screen stays on while connected"), isOn: $settings.staysAwake)
                        NavigationLink(T("Keys for logging in")) { KeysScreen(chosen: nil) }
                    } header: {
                        Text(T("Safety"))
                    } footer: {
                        Text(T("If that does not work, the phone asks for its code.")).foregroundStyle(Color.mist)
                    }
                    Section {
                        NavigationLink(T("Help")) { HelpView(isSheet: false) }
                            .accessibilityIdentifier("settings.help")
                        NavigationLink(T("Privacy")) { PrivacyScreen() }
                            .accessibilityIdentifier("settings.privacy")
                        NavigationLink(T("Thanks and licences")) { ThanksScreen() }
                            .accessibilityIdentifier("settings.thanks")
                        Link(destination: AppInfo.page) {
                            HStack {
                                Text(T("Questions and source code"))
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.mist)
                            }
                        }
                        .accessibilityIdentifier("settings.page")
                    } footer: {
                        Text(verbatim: "\(AppInfo.name) \(AppInfo.version) (\(AppInfo.build))").foregroundStyle(Color.mist)
                    }
                }
                .listRowBackground(Color.lift)
                .foregroundStyle(Color.moon)
            }
            .screenLook(T("Settings"))
            .alert(T("The phone has no code"), isPresented: $needsCode) {
                Button(T("OK")) {}
            } message: { Text(T("Set one in the settings of the phone first. Without it there is nothing that could lock the app.")) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Done")) { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
        }
        .tint(.glow)
        .presentationBackground(Color.sky)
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

/// The keys above the keyboard, in the order that somebody likes.
struct KeyRowEditor: View {
    @Environment(AppSettings.self) private var settings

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
                    .listRowBackground(Color.lift)
                }
            } header: {
                Text(T("More keys")).foregroundStyle(Color.mist)
            }
            Section {
                Button(T("Back to the usual row")) { withAnimation { settings.keyRow = KeyRow() } }
                    .foregroundStyle(Color.glow)
            }
            .listRowBackground(Color.lift)
        }
        .environment(\.editMode, .constant(.active))
        .screenLook(T("Key row"))
    }

    private func label(_ key: KeyID) -> some View {
        HStack(spacing: 14) {
            Group {
                if let symbol = key.symbol { Image(systemName: symbol) } else { Text(verbatim: key.label).font(.machine(.body)) }
            }
            .foregroundStyle(Color.moon).frame(minWidth: 52, alignment: .leading)
            Text(key.spoken == key.label ? "" : key.spoken).font(.footnote).foregroundStyle(Color.mist)
        }
        .listRowBackground(Color.lift)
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

    static func ask() async -> Bool {
        let context = LAContext()
        var error: NSError?
        // A phone without a code cannot protect anything, so nobody may be locked out there.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: T("To open your servers"))) ?? false
    }
}

import DuskLogic
import SwiftUI
import TerminalCore
import UIKit

/// What the panel shows, and what it asks of `TerminalController`. The panel lies where the keyboard was.
@MainActor @Observable
final class PanelModel {
    enum Tab: String, CaseIterable, Identifiable {
        case keys, commands, history, themes
        var id: String { rawValue }

        var name: String {
            switch self {
            case .keys: T("Keys")
            case .commands: T("Commands")
            case .history: T("History")
            case .themes: T("Themes")
            }
        }
    }

    var tab = Tab.keys
    var session: Session?
    /// The search field has the keyboard. The panel then stands above it, over the text.
    var isSearching = false { didSet { if isSearching != oldValue { onSearch(isSearching) } } }

    @ObservationIgnored var onKeyboard: () -> Void = {}
    @ObservationIgnored var onSearch: (Bool) -> Void = { _ in }
    @ObservationIgnored var onPassword: () -> Void = {}
    @ObservationIgnored var hands = KeyHands(press: { _ in }, pasteTarget: { nil })
    /// The caps of the panel, so that ctrl and alt look the same here as in the row.
    @ObservationIgnored weak var grid: KeyGridView?
}

/// The bar with the four tabs. It takes the place of the key row, in the same height.
struct PanelTabs: View {
    static let height = KeyRowView.height

    @Bindable var model: PanelModel
    @Namespace private var glide
    private var look: Look { AppSettings.shared.look }

    var body: some View {
        HStack(spacing: 8) {
            EvenRoom {
                ForEach(PanelModel.Tab.allCases) { tab in
                    let isChosen = model.tab == tab
                    Button {
                        Feedback.keyPressed()
                        withAnimation(Animation.quiet) { model.tab = tab }
                    } label: {
                        Text(tab.name)
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(isChosen ? look.accent.color : look.quiet.color)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background { if isChosen { Capsule().fill(look.pressed.color).matchedGeometryEffect(id: "tab", in: glide) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                    .accessibilityIdentifier("tab.\(tab.rawValue)")
                }
            }
            .padding(3)
            .frame(maxWidth: 560)
            .background(look.raised.color, in: Capsule())
            Button {
                Feedback.keyPressed()
                model.onKeyboard()
            } label: {
                Image(systemName: "keyboard")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(look.accent.color)
                    .frame(width: 38, height: 38)
                    .background(look.raised.color, in: Circle())
                    .frame(width: 42, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Keyboard with letters"))
            .accessibilityIdentifier("keys.panel")
        }
        .padding(.leading, 10).padding(.trailing, 6)
        .frame(height: 38)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Side by side, each one as wide as its word, and what is left over is shared evenly.
private struct EvenRoom: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(
            width: proposal.width ?? sizes.map(\.width).reduce(0, +), height: proposal.height ?? sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        let more = (bounds.width - widths.reduce(0, +)) / CGFloat(max(subviews.count, 1))
        var x = bounds.minX
        for (view, width) in zip(subviews, widths) {
            let width = max(width + more, 0)
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

struct PanelBody: View {
    @Bindable var model: PanelModel
    private var look: Look { AppSettings.shared.look }

    var body: some View {
        ZStack {
            look.ground.color
            switch model.tab {
            case .keys: KeyGrid(model: model, look: look)
            case .commands: CommandsTab(model: model)
            case .history: if let session = model.session { HistoryTab(model: model, session: session).id(session.id) }
            case .themes: ThemesTab()
            }
        }
        .environment(\.look, look)
        .environment(\.colorScheme, look.isDark ? .dark : .light)
        .tint(look.accent.color)
        .mask { Fade() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel")
    }
}

/// What scrolls away under the tabs and at the lower edge fades instead of being cut.
private struct Fade: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom).frame(height: 7)
            Color.black
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 30)
        }
    }
}

private struct KeyGrid: UIViewRepresentable {
    let model: PanelModel
    let look: Look

    func makeUIView(context: Context) -> KeyGridView {
        let grid = KeyGridView(
            look: look, hands: model.hands, onArrange: { SessionManager.shared.wanted = .keyRow }, onPassword: { [weak model] in model?.onPassword() })
        model.grid = grid
        if let terminal = model.session?.terminal { grid.caps.show(control: terminal.control, alt: terminal.alt) }
        return grid
    }

    func updateUIView(_ grid: KeyGridView, context: Context) { grid.paint(look) }
}

// MARK: Commands

private struct CommandsTab: View {
    let model: PanelModel
    @Environment(\.look) private var look

    var body: some View {
        let commands = CommandStore.shared.book.commands
        if commands.isEmpty {
            PanelNote(text: T("Commands that you save here are typed with one tap.")) {
                Button(T("New command")) { new() }
                    .buttonStyle(StripButtonStyle(look: look, filled: true))
                    .accessibilityIdentifier("commands.new")
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(commands.reversed()) { command in
                        PanelRow(symbol: "chevron.right", title: command.name, text: command.text) {
                            model.session?.type(command.text)
                        }
                        .contextMenu {
                            Button { model.session?.type(command.text, runs: true) } label: { Label(T("Run"), systemImage: "play") }
                            Button { SessionManager.shared.wanted = .command(command) } label: { Label(T("Edit"), systemImage: "pencil") }
                            Button(role: .destructive) {
                                withAnimation(Animation.quiet) { CommandStore.shared.delete(command) }
                            } label: { Label(T("Delete"), systemImage: "trash") }
                        }
                        .accessibilityIdentifier("command.\(command.name.isEmpty ? command.text : command.name)")
                    }
                    Button { new() } label: {
                        Label(T("New command"), systemImage: "plus")
                            .font(.subheadline.weight(.medium)).foregroundStyle(look.accent.color)
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(PressedStyle(ground: look.ground.color, pressed: look.pressed.color, corner: 13))
                    .accessibilityIdentifier("commands.new")
                }
                .panelContent()
            }
        }
    }

    private func new() { SessionManager.shared.wanted = .command(nil) }
}

/// Adding and changing a command.
struct CommandForm: View {
    let existing: SavedCommand?
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var name: String
    @FocusState private var isTyping: Bool

    init(existing: SavedCommand?) {
        self.existing = existing
        _text = State(initialValue: existing?.text ?? "")
        _name = State(initialValue: existing?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("", text: $text, prompt: Text(verbatim: "sudo apt update").foregroundStyle(Color.hint), axis: .vertical)
                        .font(.machine(.body)).foregroundStyle(Color.moon)
                        .lineLimit(1...6)
                        .focused($isTyping)
                        .keyboardType(.asciiCapable)
                        .accessibilityLabel(T("Command"))
                        .accessibilityIdentifier("command.text")
                } header: {
                    Text(T("Command")).foregroundStyle(Color.mist)
                } footer: {
                    Text(T("One tap types it without running it. Hold it to run it at once. Do not put a password into it."))
                        .foregroundStyle(Color.mist)
                }
                Section {
                    TextField("", text: $name, prompt: Text(T("as you like")).foregroundStyle(Color.hint))
                        .foregroundStyle(Color.moon)
                        .accessibilityLabel(T("Name"))
                        .accessibilityIdentifier("command.name")
                } header: {
                    Text(T("Name")).foregroundStyle(Color.mist)
                }
            }
            .listRowBackground(Color.card)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .screenLook(existing == nil ? T("New command") : T("Change the command"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Save"), action: save)
                        .disabled(CommandBook.clean(text) == nil)
                        .accessibilityIdentifier("command.save")
                }
            }
            .onAppear { isTyping = true }
        }
        .tint(.glow)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.night)
    }

    private func save() {
        withAnimation(Animation.quiet) {
            CommandStore.shared.save(SavedCommand(id: existing?.id ?? UUID(), name: name, text: text))
        }
        dismiss()
    }
}

// MARK: History

/// Asked from the server when the tab is opened. Nothing of it is stored on the phone.
private struct HistoryTab: View {
    let model: PanelModel
    let session: Session
    @State private var answer: HistoryAnswer?
    @State private var query = ""
    @State private var attempt = 0
    @FocusState private var isFocused: Bool
    @Environment(\.look) private var look

    var body: some View {
        Group {
            switch answer {
            case nil:
                VStack(spacing: 12) {
                    ProgressView()
                    Text(T("Asking the server")).font(.subheadline).foregroundStyle(look.quiet.color)
                }
            case .commands(let commands): list(commands)
            case .nothing:
                PanelNote(text: T("The server has not written down any commands yet. Most shells do it when you log out.")) { again }
            case .notAllowed:
                PanelNote(text: T("The server does not let the app read the history.")) { EmptyView() }
            case .noAnswer:
                PanelNote(text: session.phase == .open ? T("The server did not answer in time.") : T("There is no connection to the server.")) { again }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: "\(attempt) \(session.phase == .open)") {
            let new = await session.history()
            guard !Task.isCancelled else { return }
            withAnimation(Animation.quiet) { answer = new }
        }
        .onChange(of: isFocused) { model.isSearching = isFocused }
        .onDisappear { if model.isSearching { model.isSearching = false } }
    }

    private var again: some View {
        Button(T("Ask again")) {
            answer = nil
            attempt += 1
        }
        .buttonStyle(StripButtonStyle(look: look, filled: false))
        .accessibilityIdentifier("history.again")
    }

    private func list(_ commands: [String]) -> some View {
        let found = query.isEmpty ? commands : commands.filter { Search.finds(query, in: [$0]) }
        return VStack(spacing: 0) {
            SearchField(query: $query, isFocused: $isFocused, prompt: T("Search in the history"))
                .padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 1)
                .frame(maxWidth: 700)
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(found, id: \.self) { command in
                        PanelRow(symbol: "clock", title: "", text: command) {
                            isFocused = false
                            session.type(command)
                        }
                        .contextMenu {
                            Button { session.type(command, runs: true) } label: { Label(T("Run"), systemImage: "play") }
                            Button { CommandStore.shared.save(SavedCommand(text: command)) } label: { Label(T("Save as a command"), systemImage: "plus") }
                            Button { UIPasteboard.general.string = command } label: { Label(T("Copy"), systemImage: "doc.on.doc") }
                        }
                        .accessibilityIdentifier("history.\(command)")
                    }
                    if found.isEmpty {
                        Text(T("Nothing found")).font(.subheadline).foregroundStyle(look.quiet.color).padding(.vertical, 18)
                    }
                }
                .panelContent()
            }
            .scrollDismissesKeyboard(.never)
        }
    }
}

// MARK: Themes

private struct ThemesTab: View {
    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 14) {
                    LetterSize()
                    ThemeGrid()
                }
                .panelContent()
            }
            .onAppear {
                let theme = AppSettings.shared.theme
                guard theme != Theme.all.first else { return }
                reader.scrollTo(theme.id, anchor: .center)
            }
        }
    }
}

/// Smaller, bigger, and what it is now.
struct LetterSize: View {
    @Environment(\.look) private var look

    var body: some View {
        let settings = AppSettings.shared
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                step(-1, 13, T("Smaller letters"), "letters.smaller", settings.letterSize > AppSettings.letterSizes.lowerBound)
                Rectangle().fill(look.line.color).frame(width: 1, height: 20)
                step(1, 21, T("Bigger letters"), "letters.bigger", settings.letterSize < AppSettings.letterSizes.upperBound)
            }
            .background(look.raised.color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(verbatim: "JetBrains Mono \(settings.letterSize.formatted(.number))")
                .font(Font(Mono.font(Mono.regular, 13)))
                .foregroundStyle(look.quiet.color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(look.raised.color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityIdentifier("letters.size")
        }
    }

    private func step(_ by: Double, _ size: CGFloat, _ name: String, _ identifier: String, _ isPossible: Bool) -> some View {
        Button {
            Feedback.keyPressed()
            AppSettings.shared.changeLetters(by: by)
        } label: {
            Text(verbatim: "A").font(.system(size: size, weight: .medium)).foregroundStyle(isPossible ? look.text.color : look.quiet.color)
                .frame(width: 66, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isPossible)
        .accessibilityLabel(name)
        .accessibilityIdentifier(identifier)
    }
}

/// Three columns of small terminals, more on a wide screen.
struct ThemeGrid: View {
    @Environment(\.look) private var look

    var body: some View {
        let settings = AppSettings.shared
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 170), spacing: 11, alignment: .top)], spacing: 13) {
            ForEach(Theme.all) { theme in
                let isChosen = settings.theme.id == theme.id
                Button {
                    Feedback.keyPressed()
                    withAnimation(.easeOut(duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2)) { settings.theme = theme }
                } label: {
                    VStack(spacing: 6) {
                        ThemePreview(theme: theme)
                            .padding(3)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isChosen ? look.accent.color : .clear, lineWidth: 2)
                            }
                        Text(theme.title)
                            .font(.system(size: 12, weight: isChosen ? .semibold : .regular))
                            .foregroundStyle(isChosen ? look.accent.color : look.quiet.color)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(theme.title)
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("theme.\(theme.id)")
            }
        }
    }
}

extension Theme {
    /// The names of others stay as they are. Ours are words.
    var title: String {
        switch id {
        case "dusk": T("Dusk")
        case "daylight": T("Daylight")
        case "green": T("Green")
        case "amber": T("Amber")
        default: name
        }
    }
}

/// A very small terminal: a line with a name and a path, some text, a cursor above the horizon.
struct ThemePreview: View {
    let theme: Theme

    var body: some View {
        let look = theme.look
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) { word(18, theme.ansi[2]); word(12, theme.ansi[4]); word(30, theme.text) }
            HStack(spacing: 4) { word(38, theme.text); word(16, theme.ansi[3]) }
            HStack(spacing: 4) { word(14, theme.ansi[5]); word(24, theme.ansi[6]); word(10, theme.ansi[1]) }
            HStack(spacing: 4) {
                word(18, theme.ansi[2]); word(12, theme.ansi[4])
                RoundedRectangle(cornerRadius: 1).fill(theme.cursor.color).frame(width: 5, height: 9)
            }
            .padding(.vertical, -2)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background(theme.ground.color)
        .overlay(alignment: .bottom) {
            LinearGradient(
                colors: [look.light[0].color.opacity(0), look.light[1].color, look.light[0].color.opacity(0)], startPoint: .leading, endPoint: .trailing
            )
            .frame(height: 1.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(look.line.color, lineWidth: 1) }
        .accessibilityHidden(true)
    }

    /// As it stands in the terminal: a colour that is too faint is lifted there too.
    private func word(_ width: CGFloat, _ tone: Tone) -> some View {
        Capsule().fill(tone.readable(on: [theme.ground]).color).frame(width: width, height: 5)
    }
}

// MARK: Parts

/// One line in the panel: a small sign, and what is typed when one taps it.
private struct PanelRow: View {
    let symbol: String
    let title: String
    let text: String
    let onTap: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button {
            Feedback.keyPressed()
            onTap()
        } label: {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(look.accent.color)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    if !title.isEmpty { Text(title).font(.subheadline.weight(.medium)).foregroundStyle(look.text.color) }
                    Text(verbatim: text.replacingOccurrences(of: "\n", with: " ⏎ "))
                        .font(.machine(title.isEmpty ? .footnote : .caption))
                        .foregroundStyle(title.isEmpty ? look.text.color : look.quiet.color)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 42)
        }
        .buttonStyle(PressedStyle(ground: look.raised.color, pressed: look.pressed.color, corner: 13))
        .accessibilityElement(children: .combine)
    }
}

/// One sentence in the middle, and what one can do about it.
private struct PanelNote<Action: View>: View {
    let text: String
    @ViewBuilder var action: Action
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: 16) {
            Text(text)
                .font(.subheadline).foregroundStyle(look.quiet.color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 24)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// The room around what scrolls in the panel. The home bar lies below.
    fileprivate func panelContent() -> some View {
        padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 44)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
    }
}

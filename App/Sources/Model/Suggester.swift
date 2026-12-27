import DuskLogic
import Foundation
import TerminalCore

/// Watches the line that is typed in one terminal and finds what it may become.
///
/// What it knows lies in memory only and goes away with the terminal: the history of the server, and what was typed here.
@MainActor
final class Suggester {
    private(set) var chips: [Suggestion] = [] { didSet { if chips != oldValue { onChange?() } } }
    var onChange: (() -> Void)?

    weak var session: Session?
    private var line = TypedLine()
    private var past = PastCommands()
    private var hasAskedForPast = false
    private var names: [NameQuestion.Program: (answer: RunningNames, at: Date)] = [:]
    private var patience: Task<Void, Never>?
    /// The number of the connection. Answers of an old one are thrown away.
    private var round = 0

    var isOn: Bool { AppSettings.shared.suggests }

    // MARK: What happens

    /// A new connection: nothing that is known about the server has to be true any more.
    func begin() {
        round += 1
        line.beginAgain()
        names = [:]
        hasAskedForPast = false
        hide()
    }

    func settingsChanged() {
        guard !isOn else { return }
        line.beginAgain()
        past = PastCommands()
        hasAskedForPast = false
        hide()
    }

    /// Everything that is sent comes by here first.
    func sent(_ bytes: [UInt8]) {
        guard isOn else { return }
        if let done = line.sent(bytes, rows: { [weak session] in session?.rowsWhileTyping }) { past.add(done) }
        if line.typed == nil { hide() } else { wait() }
    }

    /// The app itself types the saved password.
    func beSilent() {
        line.beSilent()
        hide()
    }

    /// The server has written something.
    func screenChanged() {
        guard isOn, line.typed != nil else { return }
        guard let rows = session?.rowsWhileTyping, let text = line.shown(in: rows) else { return wait() }
        patience?.cancel()
        patience = nil
        if !hasAskedForPast { askForPast() }
        find(text)
    }

    /// The letters come back from the server in a moment. If not, the old suggestions leave, and after two seconds the
    /// letters are forgotten: then they were not meant to be seen.
    private func wait() {
        patience?.cancel()
        patience = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.hide()
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            self?.line.forget()
        }
    }

    private func hide() {
        if !chips.isEmpty { chips = [] }
    }

    // MARK: Taking one

    /// Types what is missing, without Return. Whoever was faster than the screen gets the right letters too.
    func take(_ suggestion: Suggestion) {
        let rest = line.typed.flatMap { suggestion.rest(behind: $0) }
        hide()
        guard let rest else { return }
        session?.type(rest)
    }

    // MARK: Finding

    private func find(_ text: String) {
        let running = NameQuestion(text).map { ask($0.program) } ?? .unknown
        chips = Suggestions.find(for: text, names: running, saved: CommandStore.shared.book.commands.map(\.text), past: past)
    }

    /// An answer has come, and the line may still stand there.
    private func again() {
        if isOn, line.agrees, let text = line.typed { find(text) }
    }

    /// Once for each connection, when somebody begins to type.
    private func askForPast() {
        hasAskedForPast = true
        let number = round
        Task { [weak self] in
            guard let lines = await self?.session?.typedBefore(), let self, number == round, isOn else { return }
            past.replace(oldestFirst: lines)
            again()
        }
    }

    /// The names of the sessions that run right now. Sessions come and go, so an answer is only good for some seconds.
    private func ask(_ program: NameQuestion.Program) -> RunningNames {
        if let known = names[program], known.at.timeIntervalSinceNow > -8 { return known.answer }
        // While it is asked again the old names are still the best that there is.
        let before: RunningNames = if let old = names[program]?.answer, case .known = old { old } else { .asked }
        names[program] = (before, .now)
        let number = round
        Task { [weak self] in
            let found = await self?.session?.sessions(of: program == .screen ? .screen : .tmux)
            guard let self, number == round else { return }
            var answer = RunningNames.unknown
            if let found {
                answer = .known(found.map { one in RunningName(name: one.name, others: one.others, isAttached: one.isAttached) })
            }
            names[program] = (answer, .now)
            again()
        }
        Task { [weak self] in
            // A slow server: until it answers, what was typed before is better than nothing.
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, number == round, names[program]?.answer == .asked else { return }
            names[program]?.answer = .unknown
            again()
        }
        return before
    }
}

import Foundation

/// A small pretended Linux. It knows nothing about time or threads: bytes go in, text comes out,
/// and while something runs, `tick()` has to be called after `nextTick`.
struct PracticeShell {
    private enum Program {
        case ping(sent: Int)
        case sleep
        case top(selected: Int)
    }

    private struct Search {
        var query = ""
        var skip = 0
    }

    static let commands = [
        "cat", "cd", "clear", "colors", "date", "echo", "exit", "help", "history", "ls", "ping", "pwd", "seq", "sleep",
        "stty", "top", "uname", "whoami",
    ]

    private let language: CoreLanguage
    private let files: PracticeFiles
    private var folder = PracticeFiles.home
    private var size: TerminalSize
    private var decoder = InputDecoder()
    private var editor = LineEditor()
    private var program: Program?
    private var search: Search?
    private var lastWasTab = false

    /// How long until `tick()` wants to be called, or nil if nothing runs.
    private(set) var nextTick: Duration?
    /// Set as soon as the person has logged out.
    private(set) var exitStatus: Int?

    init(size: TerminalSize, language: CoreLanguage) {
        self.size = size.sane
        self.language = language
        files = PracticeFiles(language: language)
        editor.columns = self.size.columns
        for line in Self.before { editor.remember(line) }
    }

    /// What somebody has typed here before, so that there is something to look at. The oldest first.
    private static let before = [
        "uname", "pwd", "ls -l", "cat pictures/sunset.txt", "cd logs", "cat server.log", "cd ~", "seq 1 300", "colors",
        "top", "echo hello", "ls", "cat notes.txt", "ping",
    ]

    /// Everything that was typed, the oldest first.
    var typed: [String] { editor.history }

    // MARK: From outside

    mutating func start() -> String {
        let title = language("This is a practice server.", "Това е сървър за упражнение.")
        let text = language(
            "It lives inside your phone. Nothing here is real,\nnothing can break, nothing is sent anywhere.",
            "Той живее в телефона ти. Нищо тук не е истинско,\nне може да се счупи и не се изпраща никъде.")
        let hint = language("Type help to see what it can do.", "Напиши help, за да видиш какво може.")
        return Self.lines("\u{1B}[1;33m\(title)\u{1B}[0m\n\(text)\n\(hint)\n\n") + newPrompt()
    }

    mutating func input(_ bytes: [UInt8]) -> String {
        var out = ""
        for key in decoder.feed(bytes) {
            guard exitStatus == nil else { break }
            out += press(key)
        }
        return out
    }

    mutating func resize(_ new: TerminalSize) -> String {
        size = new.sane
        editor.columns = size.columns
        if case .top(let selected) = program { return drawTop(selected: selected) }
        return ""
    }

    mutating func tick() -> String {
        switch program {
        case .ping(let sent):
            program = .ping(sent: sent + 1)
            nextTick = .seconds(1)
            let time = 11 + (sent * 7) % 5
            return Self.lines("64 bytes from practice: icmp_seq=\(sent + 1) time=\(time).\(sent % 10) ms\n")
        case .sleep: return stopProgram()
        case .top(let selected):
            nextTick = .seconds(2)
            return drawTop(selected: selected)
        case nil:
            nextTick = nil
            return ""
        }
    }

    // MARK: Keys

    private mutating func press(_ key: PracticeKey) -> String {
        if program != nil { return pressInProgram(key) }
        if search != nil { return pressInSearch(key) }
        let tabBefore = lastWasTab
        lastWasTab = key == .tab
        switch key {
        case .text(let letter): return editor.insert(String(letter))
        case .tab: return complete(second: tabBefore)
        case .enter: return run()
        case .control("c"):
            let out = "^C" + editor.leave()
            editor.clear()
            return out + newPrompt()
        case .control("d") where editor.letters.isEmpty:
            return logOut(status: 0, typed: "logout")
        case .control("l"): return "\u{1B}[H\u{1B}[2J" + editor.drawing()
        case .control("r"):
            search = Search()
            return drawSearch()
        default: return editor.perform(key)
        }
    }

    private mutating func pressInProgram(_ key: PracticeKey) -> String {
        guard let running = program else { return "" }
        if case .top(let selected) = running {
            switch key {
            case .text("q"), .text("я"), .control("c"), .escape: return stopProgram()
            case .up, .mouseWheelUp: return moveTop(to: selected - 1)
            case .down, .mouseWheelDown: return moveTop(to: selected + 1)
            default: return ""
            }
        }
        switch key {
        case .control("c"):
            var out = "^C\r\n"
            if case .ping(let sent) = running {
                out += Self.lines(
                    "\n--- practice ping statistics ---\n\(sent) packets transmitted, \(sent) received, 0% packet loss\n")
            }
            return out + stopProgram()
        case .control("z"): return "^Z\r\n[1]+  Stopped\r\n" + stopProgram()
        case .enter: return "\r\n"
        case .text(let letter): return String(letter)
        default: return ""
        }
    }

    private mutating func stopProgram() -> String {
        var out = ""
        if case .top = program { out = "\u{1B}[?1006l\u{1B}[?1000l\u{1B}[?25h\u{1B}[?1049l" }
        program = nil
        nextTick = nil
        return out + newPrompt()
    }

    private mutating func newPrompt() -> String {
        editor.clear()
        let place = PracticeFiles.shown(folder)
        editor.prompt = "\u{1B}[1;32myou@practice\u{1B}[0m:\u{1B}[1;34m\(place)\u{1B}[0m$ "
        editor.promptWidth = TextWidth.of("you@practice:\(place)$ ")
        return editor.drawing()
    }

    private mutating func logOut(status: Int, typed: String) -> String {
        exitStatus = status
        nextTick = nil
        return typed.isEmpty ? "" : typed + "\r\n"
    }

    // MARK: Search in the history (Ctrl+R)

    private func found(_ search: Search) -> String? {
        guard !search.query.isEmpty else { return nil }
        return editor.history.reversed().filter { $0.contains(search.query) }.dropFirst(search.skip).first
    }

    private func drawSearch() -> String {
        guard let search else { return "" }
        return "\r\u{1B}[J(reverse-i-search)`\(search.query)': \(found(search) ?? "")"
    }

    private mutating func pressInSearch(_ key: PracticeKey) -> String {
        guard var current = search else { return "" }
        switch key {
        case .text(let letter):
            current.query.append(letter)
            current.skip = 0
        case .backspace:
            if !current.query.isEmpty { current.query.removeLast() }
            current.skip = 0
        case .control("r"):
            current.skip += 1
            if found(current) == nil { return "\u{7}" }
        case .control("c"), .control("g"):
            search = nil
            return "\r\u{1B}[J" + newPrompt()
        default:
            let line = found(current) ?? ""
            search = nil
            editor.clear()
            _ = editor.insert(line)
            let out = "\r\u{1B}[J" + editor.drawing()
            return key == .enter ? out + run() : out
        }
        search = current
        return drawSearch()
    }

    // MARK: Tab

    private mutating func complete(second: Bool) -> String {
        let before = String(editor.letters.prefix(editor.cursor))
        let word = before.split(separator: " ", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        let isCommand = !before.dropLast(word.count).contains { $0 != " " }

        var candidates: [(name: String, isFolder: Bool)]
        let typed: String
        if isCommand {
            typed = word
            candidates = Self.commands.map { ($0, false) }
        } else {
            let split = word.lastIndex(of: "/").map { word.index(after: $0) } ?? word.startIndex
            typed = String(word[split...])
            let place = PracticeFiles.resolve(String(word[..<split]), from: folder)
            guard case .folder(let children)? = files.node(at: place) else { return "\u{7}" }
            candidates = children.map { name, node in
                if case .folder = node { return (name, true) }
                return (name, false)
            }
        }
        candidates = candidates.filter { $0.name.hasPrefix(typed) }.sorted { $0.name < $1.name }
        guard let first = candidates.first else { return "\u{7}" }
        if candidates.count == 1 {
            return editor.insert(String(first.name.dropFirst(typed.count)) + (first.isFolder ? "/" : " "))
        }
        let common = candidates.dropFirst().reduce(first.name) { $0.commonPrefix(with: $1.name) }
        if common.count > typed.count { return editor.insert(String(common.dropFirst(typed.count))) }
        guard second else { return "\u{7}" }
        let list = candidates.map { $0.name + ($0.isFolder ? "/" : "") }.joined(separator: "  ")
        return editor.leave() + list + "\r\n" + editor.drawing()
    }

    // MARK: Commands

    private mutating func run() -> String {
        let line = editor.text
        let start = editor.leave()
        editor.remember(line)
        let words = line.split(separator: " ").map(String.init)
        guard let command = words.first else { return start + newPrompt() }
        let arguments = Array(words.dropFirst())

        var text = ""
        switch command {
        case "help", "?": text = help
        case "ls", "ll": text = list(arguments, long: command == "ll")
        case "cat", "less", "more": text = arguments.map(read).joined()
        case "cd": text = change(to: arguments.first ?? "~")
        case "pwd": text = "/" + folder.joined(separator: "/") + "\n"
        case "echo": text = arguments.joined(separator: " ") + "\n"
        case "clear": return "\u{1B}[H\u{1B}[2J\u{1B}[3J" + newPrompt()
        case "colors", "colours": text = colours
        case "date": text = Date().description + "\n"
        case "whoami": text = "you\n"
        case "uname": text = "Practice (not a real Linux)\n"
        case "history":
            text = editor.history.enumerated().map { "  \($0.offset + 1)  \($0.element)\n" }.joined()
        case "stty": text = arguments == ["size"] ? "\(size.rows) \(size.columns)\n" : "stty: size\n"
        case "seq": text = count(arguments)
        case "ping":
            program = .ping(sent: 0)
            nextTick = .milliseconds(300)
            let hint = language("Stop it with ctrl and c.", "Спри го с ctrl и c.")
            return start + Self.lines("PING practice (127.0.0.1): 56 data bytes\n\(hint)\n")
        case "sleep":
            let seconds = min(max(arguments.first.flatMap { Double($0) } ?? 1, 0), 86400)
            program = .sleep
            nextTick = .milliseconds(Int(seconds * 1000))
            return start
        case "top", "htop":
            program = .top(selected: 0)
            nextTick = .seconds(2)
            return start + "\u{1B}[?1049h\u{1B}[?25l\u{1B}[?1000h\u{1B}[?1006h" + drawTop(selected: 0)
        case "exit", "logout":
            return start + logOut(status: arguments.first.flatMap { Int($0) } ?? 0, typed: "logout")
        default:
            text = command + ": " + language(
                "command not found.\nType help to see what this server can do.",
                "няма такава команда.\nНапиши help, за да видиш командите тук.") + "\n"
        }
        return start + Self.lines(text) + newPrompt()
    }

    /// A terminal needs "carriage return" too, not only "next line".
    private static func lines(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: "\r\n")
    }

    private func list(_ arguments: [String], long: Bool) -> String {
        let options = arguments.filter { $0.hasPrefix("-") }.joined()
        let path = arguments.first { !$0.hasPrefix("-") }
        let place = path.map { PracticeFiles.resolve($0, from: folder) } ?? folder
        switch files.node(at: place) {
        case nil: return missing("ls", path ?? "")
        case .file: return (path ?? "") + "\n"
        case .folder(let children):
            let names = children.sorted { $0.key < $1.key }.map { name, node -> (String, Int, String) in
                switch node {
                case .folder: return ("\u{1B}[1;34m\(name)\u{1B}[0m", 4096, "drwxr-xr-x")
                case .file(let text): return (name, text.utf8.count, "-rw-r--r--")
                }
            }
            if names.isEmpty { return "" }
            if long || options.contains("l") {
                return names.map { name, bytes, rights in
                    let number = String(bytes)
                    let pad = String(repeating: " ", count: max(0, 7 - number.count))
                    return "\(rights) you \(pad)\(number) Dec 24 18:00 \(name)\n"
                }.joined()
            }
            // As many names in a row as there is room for.
            var out = ""
            var used = 0
            for (name, shown) in zip(children.keys.sorted(), names.map(\.0)) {
                let width = TextWidth.of(name)
                if used > 0, used + 2 + width > size.columns {
                    out += "\n"
                    used = 0
                }
                out += (used > 0 ? "  " : "") + shown
                used += (used > 0 ? 2 : 0) + width
            }
            return out + "\n"
        }
    }

    private func read(_ path: String) -> String {
        switch files.node(at: PracticeFiles.resolve(path, from: folder)) {
        case nil: return missing("cat", path)
        case .folder: return "cat: \(path): " + language("is a folder", "това е папка") + "\n"
        case .file(let text): return text + "\n"
        }
    }

    private mutating func change(to path: String) -> String {
        let place = PracticeFiles.resolve(path, from: folder)
        guard case .folder? = files.node(at: place) else { return missing("cd", path) }
        folder = place
        return ""
    }

    private func missing(_ command: String, _ path: String) -> String {
        "\(command): \(path): " + language("no such file or folder", "няма такъв файл или папка") + "\n"
    }

    private func count(_ arguments: [String]) -> String {
        let numbers = arguments.compactMap { Int($0) }
        let from = numbers.count > 1 ? numbers[0] : 1
        let to = numbers.last ?? 10
        guard from <= to else { return "" }
        let end = min(to, from.addingReportingOverflow(9999).partialValue)
        return (from...max(from, end)).map { "\($0)\n" }.joined()
    }

    private var colours: String {
        let words = [
            language("black", "черно"), language("red", "червено"), language("green", "зелено"),
            language("yellow", "жълто"), language("blue", "синьо"), language("magenta", "лилаво"),
            language("cyan", "небесно"), language("white", "бяло"),
        ]
        var out = ""
        for (index, word) in words.enumerated() {
            let pad = String(repeating: " ", count: max(1, 10 - word.count))
            out += "\u{1B}[3\(index)m\(word)\(pad)\u{1B}[0m\u{1B}[9\(index)m\(word)\(pad)\u{1B}[0m"
            out += "\u{1B}[4\(index)m      \u{1B}[0m\u{1B}[10\(index)m      \u{1B}[0m\n"
        }
        for step in 0..<36 { out += "\u{1B}[48;2;\(40 + step * 6);\(30 + step * 3);\(90 - step)m \u{1B}[0m" }
        out += "\n\u{1B}[1m" + language("bold", "удебелено") + "\u{1B}[0m \u{1B}[3m" + language("italic", "наклонено")
        out += "\u{1B}[0m \u{1B}[4m" + language("underlined", "подчертано") + "\u{1B}[0m \u{1B}[7m"
        return out + language("reversed", "обърнато") + "\u{1B}[0m\n"
    }

    private var help: String {
        let rows: [(String, String)] = [
            ("ls, cd, pwd", language("look around", "разгледай")),
            ("cat notes.txt", language("read a file", "прочети файл")),
            ("cat a + Tab", language("let Tab finish a long name", "Tab довършва дългото име")),
            ("colors", language("all colours of the terminal", "всички цветове на терминала")),
            ("ping", language("runs until ctrl and c", "върви, докато не натиснеш ctrl и c")),
            ("sleep 100", language("waits, stop it the same way", "чака, спира се по същия начин")),
            ("top", language("fills the screen, q ends it", "заема целия екран, q го спира")),
            ("seq 1 300", language("many lines, for scrolling", "много редове, за превъртане")),
            ("history", language("what was typed, or the arrow up", "писаното досега, или стрелка нагоре")),
            ("clear", language("clean the screen", "изчисти екрана")),
            ("exit", language("leave", "излез")),
        ]
        return rows.map { command, meaning in
            "  \u{1B}[1;36m\(command)\u{1B}[0m\(String(repeating: " ", count: max(1, 16 - command.count)))\(meaning)\n"
        }.joined()
    }

    // MARK: top, a program that fills the screen and wants the mouse

    private static let processes = [
        ("nginx", 3.1), ("postgres", 12.4), ("sshd", 0.3), ("backup", 24.0), ("cron", 0.1), ("redis", 1.8),
        ("node", 8.6), ("python3", 5.2), ("systemd", 0.2), ("journald", 0.4), ("mailer", 0.9), ("bash", 0.1),
    ]

    private mutating func moveTop(to index: Int) -> String {
        let selected = min(max(index, 0), Self.processes.count - 1)
        program = .top(selected: selected)
        return drawTop(selected: selected)
    }

    private func drawTop(selected: Int) -> String {
        func row(_ text: String) -> String {
            String(text.prefix(size.columns)) + String(repeating: " ", count: max(0, size.columns - text.count))
        }
        let title = language("practice top, arrows move, q ends", "упражнение top, стрелките местят, q спира")
        var out = "\u{1B}[H\u{1B}[1;33m\(row(title))\u{1B}[0m\r\n\u{1B}[7m\(row("  PID   CPU%  COMMAND"))\u{1B}[0m"
        let first = max(0, selected - max(0, size.rows - 3))
        for (index, process) in Self.processes.enumerated().dropFirst(first).prefix(max(0, size.rows - 2)) {
            let number = String(process.1)
            let pad = String(repeating: " ", count: max(0, 6 - number.count))
            let text = row(" \(1000 + index * 37) \(pad)\(number)  \(process.0)")
            out += "\r\n" + (index == selected ? "\u{1B}[30;43m\(text)\u{1B}[0m" : text)
        }
        return out + "\u{1B}[J"
    }
}

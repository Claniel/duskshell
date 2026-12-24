/// The files of the practice server. They exist only in memory.
struct PracticeFiles {
    indirect enum Node {
        case file(String)
        case folder([String: Node])
    }

    /// Has to be long enough that one is glad about the Tab key. The tests of the app complete it from `a`.
    static let longName = "a-very-long-file-name-that-nobody-wants-to-type.txt"
    static let home = ["home", "you"]

    let root: Node

    init(language: CoreLanguage) {
        let log = (1...120).map { number in
            let level = number % 17 == 0 ? "WARN " : "INFO "
            return "2026-12-24 18:\(Self.two(number / 60)):\(Self.two(number % 60)) \(level) request \(1000 + number) done"
        }.joined(separator: "\n")
        let home: [String: Node] = [
            Self.longName: .file(
                language(
                    "Well done! You typed one letter and the Tab key did the rest.",
                    "Браво! Ти написа една буква, а клавишът Tab довърши останалото.")),
            "notes.txt": .file(
                language(
                    """
                    Things to try here:
                      1. Type  cat a  and tap the terminal twice: the name completes itself.
                      2. Type  ping  and stop it with ctrl and c.
                      3. Hold a word with your finger, then copy it.
                      4. Hide the keyboard and type  top  before that.
                    More about SSH: https://www.openssh.com
                    """,
                    """
                    Какво да пробваш тук:
                      1. Напиши  cat a  и докосни терминала два пъти: името се довършва само.
                      2. Напиши  ping  и го спри с ctrl и c.
                      3. Задръж пръст върху дума и я копирай.
                      4. Напиши  top  и скрий клавиатурата.
                    Повече за SSH: https://www.openssh.com
                    """)),
            "бележки.txt": .file("Кирилицата работи: абвгдежзийклмнопрстуфхцчшщъьюя АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЬЮЯ"),
            "logs": .folder(["server.log": .file(log), "old": .folder([:])]),
            "pictures": .folder(["sunset.txt": .file(Self.sunset)]),
        ]
        root = .folder([
            "home": .folder(["you": .folder(home)]),
            "etc": .folder(["hostname": .file("practice")]),
        ])
    }

    private static func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }

    private static let sunset: String = {
        let colours = [53, 89, 125, 161, 167, 173, 179, 222]
        return colours.enumerated().map { index, colour in
            let sun = max(0, index - 2) * 4
            let side = String(repeating: " ", count: 20 - sun / 2)
            return "\u{1B}[48;5;\(colour)m\(side)\u{1B}[48;5;229m\(String(repeating: " ", count: sun))"
                + "\u{1B}[48;5;\(colour)m\(side)\u{1B}[0m"
        }.joined(separator: "\n")
    }()

    /// `~/logs/../notes.txt` seen from `folder` becomes the plain list of names from the root.
    static func resolve(_ path: String, from folder: [String]) -> [String] {
        var result = folder
        var rest = Substring(path)
        if path == "~" || path.hasPrefix("~/") {
            result = home
            rest = path.dropFirst(1)
        } else if path.hasPrefix("/") {
            result = []
        }
        for part in rest.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if !result.isEmpty { result.removeLast() }
            default: result.append(String(part))
            }
        }
        return result
    }

    func node(at path: [String]) -> Node? {
        var node = root
        for name in path {
            guard case .folder(let children) = node, let next = children[name] else { return nil }
            node = next
        }
        return node
    }

    static func shown(_ path: [String]) -> String {
        if path.starts(with: home) {
            return (["~"] + path.dropFirst(home.count)).joined(separator: "/")
        }
        return "/" + path.joined(separator: "/")
    }
}

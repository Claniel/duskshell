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
                    "Well done! You typed one letter,\nthe Tab key did the rest.",
                    "Браво! Ти написа една буква,\nа клавишът Tab довърши останалото.")),
            "notes.txt": .file(
                language(
                    """
                    Things to try here:
                      1. Type  cat a  and tap the text twice:
                         Tab completes the name.
                      2. Type  ping  and stop it with ctrl and c.
                      3. Hold a word with your finger, then copy it.
                      4. Type  top  and hide the keyboard.
                    More about SSH: https://www.openssh.com
                    """,
                    """
                    Какво да пробваш тук:
                      1. Напиши  cat a  и докосни текста два пъти:
                         Tab довършва името.
                      2. Напиши  ping  и го спри с ctrl и c.
                      3. Задръж пръст върху дума и я копирай.
                      4. Напиши  top  и скрий клавиатурата.
                    Повече за SSH: https://www.openssh.com
                    """)),
            "бележки.txt": .file("Кирилицата работи:\nабвгдежзийклмнопрстуфхцчшщъьюя\nАБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЬЮЯ"),
            "logs": .folder(["server.log": .file(log), "old": .folder([:])]),
            "pictures": .folder(["sunset.txt": .file(Self.sunset)]),
        ]
        root = .folder([
            "home": .folder(["you": .folder(home)]),
            "etc": .folder(["hostname": .file("practice")]),
        ])
    }

    private static func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }

    /// The sun going down behind the sea. Each letter "▀" holds two points, one above the other, so they are square.
    private static let sunset: String = {
        typealias Colour = (Int, Int, Int)
        let width = 40
        let horizon = 14
        let sky: [Colour] = [(43, 49, 88), (112, 76, 122), (214, 118, 140), (255, 180, 140)]

        func between(_ a: Colour, _ b: Colour, _ part: Int, of whole: Int) -> Colour {
            func mix(_ x: Int, _ y: Int) -> Int { x + (y - x) * part / whole }
            return (mix(a.0, b.0), mix(a.1, b.1), mix(a.2, b.2))
        }
        func colour(_ x: Int, _ y: Int) -> Colour {
            // Twice the distance from the middle, so that no halves are needed.
            let across = 2 * x - (width - 1)
            if y < horizon {
                let down = 2 * (horizon - y) - 1
                if across * across + down * down <= 17 * 17 { return between((255, 236, 190), (255, 205, 150), y, of: horizon) }
                let step = y * (sky.count - 1)
                let index = step / horizon
                return between(sky[index], sky[index + 1], step % horizon, of: horizon)
            }
            let deep = y - horizon
            if abs(across) < 15 - 4 * deep, deep % 2 == 0 { return between((255, 190, 150), (196, 110, 130), deep, of: 4) }
            return between((74, 56, 92), (43, 38, 70), deep, of: 4)
        }
        return stride(from: 0, to: horizon + 4, by: 2).map { y in
            (0..<width).map { x in
                let (above, below) = (colour(x, y), colour(x, y + 1))
                return "\u{1B}[38;2;\(above.0);\(above.1);\(above.2);48;2;\(below.0);\(below.1);\(below.2)m▀"
            }.joined() + "\u{1B}[0m"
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

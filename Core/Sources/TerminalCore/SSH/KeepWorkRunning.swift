/// The switch "Keep my work running": what is said to the server so that the work goes on in `tmux`.
enum KeepWorkRunning {
    /// Programs that people installed themselves are often in places that a login without a terminal does not know.
    private static let path =
        "PATH=\"$PATH:/usr/local/bin:/opt/homebrew/bin:/opt/local/bin:/usr/pkg/bin:$HOME/.local/bin:$HOME/bin\"; export PATH; "

    private static let managers = ["apt-get", "dnf", "yum", "pacman", "apk", "zypper", "brew", "pkg", "opkg"]

    /// Wrapped in `sh`, because the shell of the person may be fish or csh, which read this differently.
    private static func inShell(_ script: String) -> String { "exec sh -c '\(script)'" }

    /// Asks whether there is a `tmux`. Answers `=tmux 3.5a`, or `=` and the first package manager that it finds.
    static let question = inShell(
        path + "if command -v tmux >/dev/null 2>&1; then echo \"=$(tmux -V)\"; else "
            + "for p in \(managers.joined(separator: " ")); do "
            + "if command -v $p >/dev/null 2>&1; then echo \"=$p\"; exit; fi; done; echo =; fi")

    enum Answer: Equatable {
        case tmux(major: Int, minor: Int)
        /// No `tmux`. The command that installs it, if we know one.
        case missing(install: String?)
        /// The server did not give a sensible answer. Then we do without and stay quiet.
        case unknown
    }

    static func read(_ output: String, username: String) -> Answer {
        // Files like .bashrc may print something of their own, so look for our sign.
        guard let line = output.split(whereSeparator: \.isNewline).last(where: { $0.hasPrefix("=") })?.dropFirst()
        else { return .unknown }
        if line.hasPrefix("tmux") {
            // "tmux 3.5a", "tmux next-3.6", "tmux master"
            let numbers = line.drop { !$0.isNumber }.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
            return .tmux(major: numbers.first ?? 99, minor: numbers.dropFirst().first ?? 0)
        }
        let admin = username == "root" ? "" : "sudo "
        switch line {
        case "apt-get": return .missing(install: admin + "apt install tmux")
        case "dnf", "yum", "zypper", "opkg": return .missing(install: admin + "\(line) install tmux")
        case "pacman": return .missing(install: admin + "pacman -S tmux")
        case "apk": return .missing(install: admin + "apk add tmux")
        case "brew": return .missing(install: "brew install tmux")
        case "pkg": return .missing(install: admin + "pkg install tmux")
        default: return .missing(install: nil)
        }
    }

    /// Goes into the session, or makes it if it is not there yet.
    ///
    /// `-D` puts out the old connection, which the server may still believe to be alive. Without that an old
    /// `tmux` keeps the window as small as the old screen was. If `tmux` cannot start for any reason, there is
    /// a normal shell instead: nobody may be locked out of a server by this switch.
    static func command(session: String, major: Int, minor: Int) -> String {
        let name = safeName(session)
        // Lets a finger scroll. The option has this name since 2.1.
        let mouse = major > 2 || (major == 2 && minor >= 1) ? " \";\" set-option -t \(name) mouse on" : ""
        // Without being told, `tmux` turns every colour into the nearest of 256.
        let colours = major > 3 || (major == 3 && minor >= 2) ? "-T RGB " : ""
        return inShell(
            path + "COLORTERM=truecolor; export COLORTERM; tmux -u \(colours)new-session -A -D -s \(name)\(mouse) || "
                + "exec \"${SHELL:-/bin/sh}\" -l")
    }

    /// The name goes into a command, and `tmux` itself does not allow `.` and `:`.
    static func safeName(_ name: String) -> String {
        let letters = name.unicodeScalars.filter {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-"
        }
        let result = String(String.UnicodeScalarView(letters.prefix(64))).drop { $0 == "-" }
        return result.isEmpty ? "phone" : String(result)
    }

    static func advice(install: String?, language: CoreLanguage) -> String {
        var text = language(
            "This server has no tmux, so your work will not survive a broken connection.",
            "На този сървър няма tmux, затова работата ти няма да оцелее, ако връзката прекъсне.")
        if let install {
            text += "\r\n" + language("You can install it with:", "Можеш да го инсталираш с:") + " \u{1B}[1m\(install)\u{1B}[22m"
        }
        return "\u{1B}[33m\(text)\u{1B}[39m\r\n\r\n"
    }
}

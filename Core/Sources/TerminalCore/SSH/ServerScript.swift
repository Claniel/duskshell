/// What all questions share that are asked on the server, in a second channel next to the terminal.
enum ServerScript {
    /// Programs that people installed themselves are often in places that a login without a terminal does not know.
    static let path =
        "PATH=\"$PATH:/usr/local/bin:/opt/homebrew/bin:/opt/local/bin:/usr/pkg/bin:$HOME/.local/bin:$HOME/bin\"; export PATH; "

    /// Wrapped in `sh`, because the shell of the person may be fish or csh, which read this differently. For the same
    /// reason there may be no single quotes and no exclamation marks inside.
    static func inShell(_ script: String) -> String { "exec sh -c '\(script)'" }

    /// The same as somebody else. Only `root` may do that without being asked for a password.
    static func inShell(_ script: String, as user: Int?) -> String {
        guard let user else { return inShell(script) }
        return "exec sh -c 'exec su -s /bin/sh \"$(id -nu \"$0\")\" -c \"$1\"' \(user) '\(script)'"
    }

    /// The lines that come after our sign. A `.bashrc` may print something of its own before it. nil: the sign is not
    /// there, so the server ran something else.
    static func answer(_ output: [UInt8], after sign: String) -> (first: String, lines: [String])? {
        let lines = String(decoding: output, as: UTF8.self).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard let start = lines.firstIndex(where: { $0 == sign || $0.hasPrefix(sign + " ") }) else { return nil }
        return (String(lines[start].dropFirst(sign.count + 1)), lines[(start + 1)...].map(String.init))
    }
}

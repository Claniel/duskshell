/// Adds the public half of a key to the file in which the server looks when somebody logs in with a key.
enum AuthorizedKeys {
    enum Answer: Equatable {
        case added
        /// It stands there already.
        case wasThere
        /// The file cannot be written.
        case failed
    }

    private static let sign = "=duskshell-key"

    /// `line`: `ssh-ed25519 AAAA... phone`. nil if there is anything in it that does not belong into such a line.
    ///
    /// Only adds to the end. If the last line of the file has no end, it gets one first, otherwise two keys would become
    /// one and both would be lost. Rights are only set for what is made here: `umask 077` gives 700 and 600, and that is
    /// what `sshd` asks for. On systems with SELinux a new file needs the right label.
    static func command(adding line: String) -> String? {
        let parts = line.split(separator: " ")
        let letters = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=-@._")
        guard parts.count >= 2, parts[0] == "ssh-ed25519", parts.allSatisfy({ $0.allSatisfy(letters.contains) }), line.utf8.count < 500 else { return nil }
        let key = parts.joined(separator: " "), blob = parts[1]
        return ServerScript.inShell(
            [
                "umask 077",
                "say() { echo \"\(sign) $1\"; exit 0; }",
                "cd \"$HOME\" 2>/dev/null || say failed",
                "f=.ssh/authorized_keys",
                "there() { grep -v \"^[[:space:]]*#\" \"$f\" 2>/dev/null | grep -qF \"\(blob)\"; }",
                "there && say there",
                "[ -d .ssh ] || mkdir .ssh 2>/dev/null || say failed",
                "e=; if [ -s \"$f\" ] && [ -n \"$(tail -c 1 \"$f\")\" ]; then e=1; fi",
                "{ if [ -n \"$e\" ]; then echo; fi; echo \"\(key)\"; } 2>/dev/null >> \"$f\" || say failed",
                "if command -v restorecon >/dev/null 2>&1; then restorecon -R .ssh >/dev/null 2>&1; fi",
                "there && say added; say failed",
            ].joined(separator: "; "))
    }

    /// nil: the server ran something else.
    static func read(_ output: [UInt8]) -> Answer? {
        switch ServerScript.answer(output, after: sign)?.first {
        case "added": .added
        case "there": .wasThere
        case nil: nil
        default: .failed
        }
    }
}

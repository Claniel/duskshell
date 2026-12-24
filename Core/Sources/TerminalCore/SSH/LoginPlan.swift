/// Something that a server wants to know during the login.
public struct LoginPrompt: Sendable, Hashable {
    /// The words of the server, for example `Verification code: `.
    public var text: String
    /// Whether the answer must not be visible while typing.
    public var isSecret: Bool

    public init(text: String, isSecret: Bool) {
        self.text = text
        self.isSecret = isSecret
    }

    /// Whether the saved password is the answer, and not a code from another device.
    var wantsPassword: Bool {
        guard isSecret else { return false }
        let text = text.lowercased()
        let other = ["code", "token", "otp", "one-time", "verification", "passcode", "2fa", "authenticator", "duo", "new "]
        return !other.contains { text.contains($0) }
    }
}

/// Decides what to try next. Never the same thing twice: servers count wrong tries and lock people out.
struct LoginPlan {
    enum Step: Equatable {
        /// Ask which ways there are.
        case ask
        case password
        case key
        case interactive
        case giveUp(CloseReason)
    }

    let hasKey: Bool
    let hasPassword: Bool

    private var last: Step?
    private var done: Set<String> = []

    init(hasKey: Bool, hasPassword: Bool) {
        self.hasKey = hasKey
        self.hasPassword = hasPassword
    }

    /// Whether the password was already accepted in this login.
    var passwordIsDone: Bool { done.contains("password") }

    mutating func next(after failure: LoginFailure?) -> Step {
        let step = choose(after: failure)
        last = step
        return step
    }

    private mutating func choose(after failure: LoginFailure?) -> Step {
        guard let failure else { return last == nil ? .ask : .giveUp(.closedByServer("")) }
        switch last {
        case .password where failure.partial: done.insert("password")
        case .key where failure.partial: done.insert("publickey")
        case .interactive where failure.partial: done.insert("keyboard-interactive")
        case .password, .interactive: return .giveUp(.wrongPassword)
        case .key: return .giveUp(.keyNotAccepted)
        case .ask, .giveUp, nil: break
        }
        let open = Set(failure.methods).subtracting(done)
        if hasKey, !done.contains("publickey") {
            return open.contains("publickey") ? .key : .giveUp(.keyNotAccepted)
        }
        if hasPassword, open.contains("password") { return .password }
        if open.contains("keyboard-interactive"), hasPassword || !done.isEmpty { return .interactive }
        return .giveUp(done.isEmpty ? .passwordNotAllowed : .moreStepsNeeded)
    }
}

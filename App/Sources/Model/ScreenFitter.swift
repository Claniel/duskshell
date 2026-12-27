import DuskLogic
import Foundation
import Observation
import TerminalCore

/// Gives a shared session of `screen` the size of this phone, and gives it back afterwards.
///
/// Everything is asked and told in a second channel next to the terminal. Nothing is typed into the program that runs
/// there. Only if somebody asks for it by hand and there is no other way, the keys of `screen` are pressed.
@MainActor @Observable
final class ScreenFitter {
    enum Outcome: Equatable {
        case fits
        case tmux
        /// The server says that this terminal is in no shared session.
        case nothingShared
        /// The server cannot see it, or `screen` does not listen from outside.
        case cannot
    }

    /// Why it did not work by hand, until somebody has read it.
    var trouble: Outcome?
    @ObservationIgnored weak var session: Session?
    /// It was asked for by hand and has worked.
    @ObservationIgnored var onFit: (() -> Void)?

    @ObservationIgnored private(set) var surroundings = Surroundings.nothingShared
    /// The session that has our size now, and whose others get theirs back.
    @ObservationIgnored private var stay: SharedScreen?
    @ObservationIgnored private var fitted: TerminalSize?
    @ObservationIgnored private var signs = ScreenSigns()
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var wasPrefix = false
    @ObservationIgnored private var round = 0

    private var isAutomatic: Bool { AppSettings.shared.fitsScreen }

    /// The whole terminal belongs to `screen` or `tmux`, and a shell may be in it.
    var isShared: Bool {
        switch surroundings {
        case .screen, .tmux: true
        default: false
        }
    }

    // MARK: What happens

    /// A new connection.
    func begin() {
        round += 1
        later?.cancel()
        surroundings = .nothingShared
        stay = nil
        fitted = nil
        signs = ScreenSigns()
    }

    /// The output is only a hint that something has changed. What it is, the server says.
    func output(_ bytes: [UInt8]) {
        let found = signs.read(bytes)
        guard !found.isEmpty else { return }
        if found.contains(.began) {
            look(after: 0.7, fits: isAutomatic)
        } else if found.contains(.ended), isShared {
            surroundings = .nothingShared
            look(after: 0.4, fits: false)
        } else if found.contains(.mayHaveEnded), case .screen = surroundings {
            look(after: 0.7, fits: false)
        }
    }

    /// The server knows a new size: the keyboard came or went, or the phone was turned.
    func sizeSent() {
        guard isAutomatic, case .screen = surroundings else { return }
        look(after: 0.35, fits: true)
    }

    /// Ctrl+A and another key may show another window, and that one has its own size.
    func sent(_ bytes: [UInt8]) {
        if surroundings == .tmux, bytes.contains(0x0D), session?.terminal.cursorLine.contains("screen") == true {
            // What happens inside of tmux leaves no sign in the output. The word is only a reason to ask the server.
            look(after: 1, fits: isAutomatic)
        }
        guard isAutomatic, case .screen = surroundings, bytes.count <= 4 else { return }
        for byte in bytes {
            if wasPrefix {
                wasPrefix = false
                fitted = nil
                look(after: 0.6, fits: true)
            } else if byte == 0x01 {
                wasPrefix = true
            }
        }
    }

    private func look(after seconds: Double, fits: Bool) {
        guard isAutomatic || AppSettings.shared.suggests || stay != nil else { return }
        later?.cancel()
        later = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            _ = await self?.work(fits: fits)
        }
    }

    // MARK: By hand

    func fitByHand() async {
        later?.cancel()
        fitted = nil
        switch await work(fits: true) {
        case .fits: onFit?()
        case let other: trouble = other
        }
    }

    /// Ctrl+A F, as one would press it.
    func pressKeys() { session?.send([0x01, UInt8(ascii: "F")]) }

    // MARK: Asking and telling

    private func work(fits: Bool) async -> Outcome {
        guard let session, let connection = session.openConnection else { return .cannot }
        let number = round, size = session.letters
        let found = await connection.surroundings()
        guard number == round else { return .cannot }
        surroundings = found
        guard case .screen(let place) = found else {
            // We are out. The others get their size back.
            if found != .unknown, let left = stay {
                (stay, fitted) = (nil, nil)
                await connection.giveSizeBack(left)
            }
            return found == .tmux ? .tmux : found == .nothingShared ? .nothingShared : .cannot
        }
        guard fits, place.isSame(as: stay) == false || fitted != size else { return .fits }
        switch await connection.fit(place) {
        case .fits(let now):
            guard number == round else { return .cannot }
            (stay, fitted) = (now, size)
            return .fits
        case .left: return .nothingShared
        case .cannot: return .cannot
        }
    }

    /// The connection is about to end. Whoever closes it gives the size back first.
    func takeStay() -> SharedScreen? {
        later?.cancel()
        defer { (stay, fitted) = (nil, nil) }
        return stay
    }
}

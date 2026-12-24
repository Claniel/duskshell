import DuskLogic
import SwiftUI
import TerminalCore
import UIKit

/// How the lower half looks.
enum GroundMode: Equatable {
    /// Key row and the keyboard of the iPhone.
    case typing
    /// Key row and the mini keyboard.
    case panel
    /// Only the line. Everything else belongs to the text.
    case reading
}

/// The terminal, the horizon and the ground below it.
final class TerminalController: UIViewController {
    private(set) var session: Session?
    private(set) var mode: GroundMode = .typing
    var onMode: ((GroundMode) -> Void)?

    private let place = UIView()
    private let horizon = HorizonView()
    private let ground = UIView()
    private let stack = UIStackView()
    private var strip: UIHostingController<StateStrip>?
    private var stripBox = UIView()
    private lazy var keyRow = KeyRowView(
        onPanel: { [weak self] in self?.go(self?.mode == .panel ? .typing : .panel) },
        onHide: { [weak self] in self?.go(.reading) })
    private lazy var panel = KeyPanelView { [weak self] in self?.press($0) }
    private lazy var readingBar = ReadingBar { [weak self] in self?.go(.typing) }
    private let endButton = UIButton(configuration: .filled())
    private let sizeLabel = UILabel()
    private var hideSizeLabel: Task<Void, Never>?

    private var aboveKeyboard: NSLayoutConstraint!
    private var atTheBottom: NSLayoutConstraint!
    private var panelHeight: NSLayoutConstraint!
    private var readingHeight: NSLayoutConstraint!
    private var padHeight: NSLayoutConstraint!
    private var topGap: NSLayoutConstraint!
    private let pad = UIView()
    private var shownRow: KeyRow?
    private var watching = 0
    /// Where the keyboard begins, as it says itself. Only looked at on the iPad.
    private var keyboardTop = CGFloat.infinity
    /// Nothing can be typed any more, so there is no need for keys.
    private var isDead = false
    private let noKeyboard = UIView(frame: .zero)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.sky.ui
        ground.backgroundColor = Palette.ground.ui
        place.clipsToBounds = true

        stack.axis = .vertical
        for part in [place, ground, stack, horizon, sizeLabel] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        for part in [keyRow, panel, readingBar, pad] { stack.addArrangedSubview(part) }

        sizeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        sizeLabel.textColor = Palette.moon.ui
        sizeLabel.backgroundColor = Palette.ground.ui
        sizeLabel.textAlignment = .center
        sizeLabel.layer.cornerRadius = 10
        sizeLabel.clipsToBounds = true
        sizeLabel.alpha = 0

        endButton.configuration?.image = UIImage(
            systemName: "arrow.down.to.line", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        endButton.configuration?.baseBackgroundColor = Palette.key.ui
        endButton.configuration?.baseForegroundColor = Palette.glow.ui
        endButton.configuration?.cornerStyle = .capsule
        endButton.accessibilityLabel = T("Back to the end")
        endButton.accessibilityIdentifier = "scroll.end"
        endButton.alpha = 0
        endButton.translatesAutoresizingMaskIntoConstraints = false
        endButton.addAction(UIAction { [weak self] _ in self?.session?.terminal.backToTheEnd() }, for: .touchUpInside)
        view.addSubview(endButton)

        aboveKeyboard = stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        atTheBottom = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        panelHeight = panel.heightAnchor.constraint(equalToConstant: 200)
        readingHeight = readingBar.heightAnchor.constraint(equalToConstant: ReadingBar.height)
        topGap = place.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
        padHeight = pad.heightAnchor.constraint(equalToConstant: 0)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topGap,
            place.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 6),
            place.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -4),
            place.bottomAnchor.constraint(equalTo: stack.topAnchor, constant: -HorizonView.line - 1),

            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            aboveKeyboard,
            panelHeight,
            readingHeight,
            padHeight,

            horizon.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            horizon.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            horizon.bottomAnchor.constraint(equalTo: stack.topAnchor),
            horizon.heightAnchor.constraint(equalToConstant: HorizonView.reach),

            ground.topAnchor.constraint(equalTo: stack.topAnchor),
            ground.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ground.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ground.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            endButton.trailingAnchor.constraint(equalTo: place.trailingAnchor, constant: -8),
            endButton.bottomAnchor.constraint(equalTo: place.bottomAnchor, constant: -10),
            endButton.widthAnchor.constraint(equalToConstant: 46),
            endButton.heightAnchor.constraint(equalToConstant: 46),

            sizeLabel.centerXAnchor.constraint(equalTo: place.centerXAnchor),
            sizeLabel.centerYAnchor.constraint(equalTo: place.centerYAnchor),
            sizeLabel.widthAnchor.constraint(equalToConstant: 180),
            sizeLabel.heightAnchor.constraint(equalToConstant: 40),
        ])
        arrange()
        showKeys()
        watch()
        if traitCollection.userInterfaceIdiom == .pad {
            NotificationCenter.default.addObserver(
                self, selector: #selector(keyboardMoved), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        }
    }

    @objc private func keyboardMoved(_ note: Notification) {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let window = view.window else { return }
        keyboardTop = view.convert(frame, from: window.screen.coordinateSpace).minY
        view.setNeedsLayout()
    }

    /// After an iPad was turned, the guide for the keyboard forgets the round rim above the letters (iOS 26), and the keys would lie half behind it.
    private func keepClearOfTheKeyboard() {
        guard traitCollection.userInterfaceIdiom == .pad else { return }
        let guide = view.keyboardLayoutGuide.layoutFrame.minY
        let hidden = guide - keyboardTop
        let wanted = hidden > 0.5 && hidden < 40 ? -hidden : 0
        if abs(aboveKeyboard.constant - wanted) > 0.5 { aboveKeyboard.constant = wanted }
        session?.terminal.layoutNotes = "guide \(guide), keyboard \(keyboardTop), height \(view.bounds.height)"
    }

    // MARK: Which terminal

    func show(_ new: Session) {
        loadViewIfNeeded()
        guard new.id != session?.id else { return }
        let old = session
        session = new
        let terminal = new.terminal
        terminal.frame = place.bounds
        terminal.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        place.addSubview(terminal)
        terminal.onSticky = { [weak self] in self?.showSticky() }
        terminal.onCursor = { [weak self] in self?.moveLight($0) }
        terminal.onLetterSize = { [weak self] in self?.tellSize($0) }
        panel.pasteTarget = terminal
        terminal.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        focus()
        old?.terminal.removeFromSuperview()

        strip?.view.removeFromSuperview()
        strip?.removeFromParent()
        stripBox.removeFromSuperview()
        stripBox = UIView()
        stripBox.clipsToBounds = true
        // Never quite zero: a view without any height would not be laid out and could not tell how much it needs.
        let height = stripBox.heightAnchor.constraint(equalToConstant: 44)
        let host = UIHostingController(rootView: StateStrip(session: new) { height.constant = max($0.rounded(.up), 1) })
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        stripBox.addSubview(host.view)
        stack.insertArrangedSubview(stripBox, at: 0)
        host.didMove(toParent: self)
        strip = host
        NSLayoutConstraint.activate([
            height,
            host.view.topAnchor.constraint(equalTo: stripBox.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: stripBox.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: stripBox.safeAreaLayoutGuide.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: stripBox.safeAreaLayoutGuide.trailingAnchor),
        ])

        showSticky()
        watch()
        view.setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bottom = view.safeAreaInsets.bottom
        panelHeight.constant = KeyPanelView.height(width: view.bounds.width, window: view.bounds.height) + max(bottom - 10, 0)
        readingHeight.constant = ReadingBar.height + max(bottom - 16, 0)
        padHeight.constant = bottom
        keepClearOfTheKeyboard()
        if let session, place.bounds.height > 40, view.window != nil { session.begin() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        focus()
    }

    // MARK: Keyboard, mini keyboard, nothing

    func go(_ new: GroundMode?) {
        guard let new, new != mode else { return }
        mode = new
        session?.terminal.unmark()
        focus()
        arrange()
        onMode?(new)
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25, delay: 0, options: [.beginFromCurrentState]) {
            self.view.layoutIfNeeded()
        }
        UIAccessibility.post(notification: .layoutChanged, argument: new == .reading ? readingBar.showButton : keyRow.hideButton)
    }

    /// The terminal always has the focus, so that a Bluetooth keyboard works while the one on the screen is hidden.
    func focus() {
        guard let terminal = session?.terminal, view.window != nil else { return }
        terminal.inputView = mode == .typing && !isDead ? nil : noKeyboard
        if terminal.isFirstResponder { terminal.reloadInputViews() } else { _ = terminal.becomeFirstResponder() }
    }

    private func arrange() {
        keyRow.isHidden = mode == .reading || isDead
        panel.isHidden = mode != .panel || isDead
        readingBar.isHidden = mode != .reading || isDead
        pad.isHidden = !isDead
        if mode == .typing, !isDead {
            atTheBottom.isActive = false
            aboveKeyboard.isActive = true
        } else {
            aboveKeyboard.isActive = false
            atTheBottom.isActive = true
        }
        // Without the title the first row would touch the edge of a phone that has no notch.
        topGap.constant = mode == .reading ? 5 : 0
        let isPanel = mode == .panel
        keyRow.panelButton.change(
            symbol: isPanel ? "keyboard" : "square.grid.3x2", name: isPanel ? T("Keyboard with letters") : T("Mini keyboard"))
    }

    // MARK: Keys

    private func press(_ key: KeyID) {
        guard let terminal = session?.terminal else { return }
        switch key.kind {
        case .modifierControl:
            terminal.control.tap()
        case .modifierAlt:
            terminal.alt.tap()
        case .control(let letter):
            terminal.press(text: String(letter), control: true)
        case .text(let text):
            terminal.press(text: text)
        case .special:
            terminal.press(key: key)
        }
    }

    private func showKeys() {
        let row = AppSettings.shared.keyRow
        guard row != shownRow else { return }
        shownRow = row
        keyRow.strip.show(row.keys) { [weak self] in self?.press($0) }
        showSticky()
    }

    private func showSticky() {
        guard let terminal = session?.terminal else { return }
        keyRow.show(control: terminal.control, alt: terminal.alt)
    }

    // MARK: State

    /// Called again whenever something changes that is read in it.
    private func watch() {
        watching += 1
        let number = watching
        withObservationTracking {
            showState()
            showKeys()
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.watching == number else { return }
                self.watch()
            }
        }
    }

    private func showState() {
        guard let session else { return }
        horizon.light =
            switch session.phase {
            case .open: .on
            case .connecting, .reconnecting, .asking: .wandering
            case .asleep, .over, .noSecret: .out
            }
        readingBar.name = session.title
        let showsEnd = session.isScrolledUp
        UIView.animate(withDuration: 0.15) { self.endButton.alpha = showsEnd ? 1 : 0 }
        stripBox.isHidden = session.phase == .open
        if session.phase == .open { moveLight(session.terminal.caretFrame.midX) }
        if isDead == session.isLive {
            isDead = !session.isLive
            arrange()
            focus()
        } else if session.phase == .open, !session.terminal.isFirstResponder {
            // The question about the fingerprint has taken the keyboard. It needs a moment to go away.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                // Never away from something that is open above the terminal.
                guard let self, view.window?.rootViewController?.presentedViewController == nil else { return }
                focus()
            }
        }
    }

    private func moveLight(_ x: CGFloat) { horizon.position = x + place.frame.minX }

    private func tellSize(_ size: CGFloat) {
        let grid = session?.terminal.terminalDimensions
        sizeLabel.text = T("%@ pt, %d × %d", Double(size).formatted(.number), grid?.cols ?? 0, grid?.rows ?? 0)
        sizeLabel.alpha = 1
        hideSizeLabel?.cancel()
        hideSizeLabel = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            UIView.animate(withDuration: 0.2) { self?.sizeLabel.alpha = 0 }
        }
    }

    // MARK: Bluetooth keyboard

    override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(title: T("Bigger letters"), action: #selector(bigger), input: "+", modifierFlags: .command),
            UIKeyCommand(title: T("Bigger letters"), action: #selector(bigger), input: "=", modifierFlags: .command, attributes: .hidden),
            UIKeyCommand(title: T("Smaller letters"), action: #selector(smaller), input: "-", modifierFlags: .command),
            UIKeyCommand(title: T("Next server"), action: #selector(nextServer), input: "]", modifierFlags: [.command, .shift]),
            UIKeyCommand(title: T("Previous server"), action: #selector(previousServer), input: "[", modifierFlags: [.command, .shift]),
        ]
    }

    @objc private func bigger() { change(by: 1) }
    @objc private func smaller() { change(by: -1) }
    @objc private func nextServer() { SessionManager.shared.step(1) }
    @objc private func previousServer() { SessionManager.shared.step(-1) }

    private func change(by step: Double) {
        let sizes = AppSettings.letterSizes
        AppSettings.shared.letterSize = min(max(AppSettings.shared.letterSize + step, sizes.lowerBound), sizes.upperBound)
        tellSize(AppSettings.shared.letterSize)
    }
}

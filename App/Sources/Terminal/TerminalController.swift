import DuskLogic
import SwiftUI
import TerminalCore
import UIKit

/// How the lower half looks.
enum GroundMode: Equatable {
    /// Key row and the keyboard of the iPhone.
    case typing
    /// The four tabs, where the keyboard was, in the same height.
    case panel
    /// Only the line. Everything else belongs to the text.
    case reading
}

/// The terminal, the horizon, and what the fingers press below it.
final class TerminalController: UIViewController {
    /// A finger pulls the terminal away from the left edge.
    enum Pulled { case by(CGFloat), back, away }

    private(set) var session: Session?
    private(set) var mode: GroundMode = .typing
    var onMode: ((GroundMode) -> Void)?
    var onPull: ((Pulled) -> Void)?

    private let place = UIView()
    private let horizon = HorizonView()
    private let ground = UIView()
    private let stack = UIStackView()
    private var strip: UIHostingController<StateStrip>?
    private var stripBox = UIView()
    private lazy var keyRow = KeyRowView(
        onPanel: { [weak self] in self?.go(.panel) },
        onHide: { [weak self] in self?.go(.reading) })
    private let model = PanelModel()
    private lazy var tabs = UIHostingController(rootView: PanelTabs(model: model))
    private lazy var panel = UIHostingController(rootView: PanelBody(model: model))
    private lazy var readingBar = ReadingBar { [weak self] in self?.go(.typing) }
    private let endButton = UIButton(configuration: .filled())
    private let chips = ChipsView()
    private var chipsHeight: NSLayoutConstraint!
    /// How many rows the text is moved up, so that the suggestions do not lie on the line that is typed.
    private var lift = 0
    private let sizeLabel = UILabel()
    private var hideSizeLabel: Task<Void, Never>?

    /// The lower edge of the keys follows the keyboard, lies at the edge of the screen, or stands above the keyboard
    /// that belongs to a search field.
    private var aboveKeyboard: NSLayoutConstraint!
    private var atTheBottom: NSLayoutConstraint!
    private var aboveSearch: NSLayoutConstraint!
    /// The text ends above the keys. While somebody searches, the panel rises over it and the text stays where it is.
    private var textAboveKeys: NSLayoutConstraint!
    private var textStays: NSLayoutConstraint!
    private var panelHeight: NSLayoutConstraint!
    private var readingHeight: NSLayoutConstraint!
    private var padHeight: NSLayoutConstraint!
    private var topGap: NSLayoutConstraint!
    private let pad = UIView()
    private var shownRow: KeyRow?
    private var shownLook: Look?
    private var watching = 0
    /// Nothing can be typed any more, so there is no need for keys.
    private var isDead = false
    /// The keyboard is on its way up over the panel. Until it is there, the panel keeps the place.
    private var isArriving = false
    private var arrival: Task<Void, Never>?
    private var isRaised = false
    private var keyboardHeight: CGFloat = 0
    private let noKeyboard = UIView(frame: .zero)
    private let edge = UIScreenEdgePanGestureRecognizer()
    private let settings = AppSettings.shared

    override func viewDidLoad() {
        super.viewDidLoad()
        place.clipsToBounds = true

        model.hands = KeyHands(press: { [weak self] in self?.press($0) }, pasteTarget: { [weak self] in self?.session?.terminal })
        model.onKeyboard = { [weak self] in self?.go(.typing) }
        model.onSearch = { [weak self] in self?.search($0) }
        model.onPassword = { [weak self] in self?.password() }

        stack.axis = .vertical
        for part in [place, ground, stack, horizon, sizeLabel] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        for host in [tabs, panel] as [UIViewController] { addChild(host) }
        tabs.safeAreaRegions = []
        panel.safeAreaRegions = []
        tabs.sizingOptions = []
        panel.sizingOptions = []
        let tabsBox = SidesOnly(tabs.view), panelBox = SidesOnly(panel.view)
        for part in [keyRow, tabsBox, panelBox, readingBar, pad] { stack.addArrangedSubview(part) }
        for host in [tabs, panel] as [UIViewController] {
            host.view.backgroundColor = .clear
            host.didMove(toParent: self)
        }

        sizeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        sizeLabel.textAlignment = .center
        sizeLabel.layer.cornerRadius = 12
        sizeLabel.clipsToBounds = true
        sizeLabel.alpha = 0

        endButton.configuration?.image = UIImage(
            systemName: "arrow.down.to.line", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        endButton.configuration?.cornerStyle = .capsule
        endButton.accessibilityLabel = T("Back to the end")
        endButton.accessibilityIdentifier = "scroll.end"
        endButton.alpha = 0
        endButton.translatesAutoresizingMaskIntoConstraints = false
        endButton.addAction(UIAction { [weak self] _ in self?.session?.terminal.backToTheEnd() }, for: .touchUpInside)
        view.insertSubview(endButton, aboveSubview: place)
        chips.translatesAutoresizingMaskIntoConstraints = false
        chips.onTake = { [weak self] in self?.session?.suggester.take($0) }
        view.insertSubview(chips, aboveSubview: place)

        edge.addTarget(self, action: #selector(pulledFromTheEdge))
        edge.edges = .left
        edge.delegate = self

        aboveKeyboard = stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        atTheBottom = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        aboveSearch = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        textAboveKeys = place.bottomAnchor.constraint(equalTo: stack.topAnchor, constant: -HorizonView.line - 1.5)
        textStays = place.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        panelHeight = panelBox.heightAnchor.constraint(equalToConstant: 300)
        readingHeight = readingBar.heightAnchor.constraint(equalToConstant: ReadingBar.height)
        topGap = place.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: PillBar.height)
        padHeight = pad.heightAnchor.constraint(equalToConstant: 0)
        chipsHeight = chips.heightAnchor.constraint(equalToConstant: 32)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topGap,
            place.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 6),
            place.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -4),
            textAboveKeys,

            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            aboveKeyboard,
            tabsBox.heightAnchor.constraint(equalToConstant: PanelTabs.height),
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

            chips.leadingAnchor.constraint(equalTo: place.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: place.trailingAnchor),
            chips.bottomAnchor.constraint(equalTo: place.bottomAnchor),
            chipsHeight,

            endButton.trailingAnchor.constraint(equalTo: place.trailingAnchor, constant: -8),
            endButton.bottomAnchor.constraint(equalTo: place.bottomAnchor, constant: -10),
            endButton.widthAnchor.constraint(equalToConstant: 46),
            endButton.heightAnchor.constraint(equalToConstant: 46),

            sizeLabel.centerXAnchor.constraint(equalTo: place.centerXAnchor),
            sizeLabel.centerYAnchor.constraint(equalTo: place.centerYAnchor),
            sizeLabel.widthAnchor.constraint(equalToConstant: 180),
            sizeLabel.heightAnchor.constraint(equalToConstant: 40),
        ])
        self.tabsBox = tabsBox
        self.panelBox = panelBox
        arrange()
        paint()
        showKeys()
        watch()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardIsThere), name: UIResponder.keyboardDidShowNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardMoves), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(clipboardChanged), name: UIPasteboard.changedNotification, object: nil)
        center.addObserver(self, selector: #selector(clipboardChanged), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(leavesTheApp), name: UIApplication.willResignActiveNotification, object: nil)
        clipboardChanged()
    }

    private var tabsBox: UIView!
    private var panelBox: UIView!

    /// On a lying iPad iOS 26 counts the keyboard without the round rim above the letters, and the keys would lie half behind it.
    private func keepClearOfTheRim() {
        guard #available(iOS 26, *), traitCollection.userInterfaceIdiom == .pad else { return }
        let keyboard = view.keyboardLayoutGuide.layoutFrame
        // With a Bluetooth keyboard there is only a low bar, or nothing.
        let wanted: CGFloat = view.bounds.width > view.bounds.height && keyboard.height > 200 ? -17 : 0
        if aboveKeyboard.constant != wanted { aboveKeyboard.constant = wanted }
    }

    // MARK: Which terminal

    func show(_ new: Session) {
        loadViewIfNeeded()
        guard new.id != session?.id else { return }
        let old = session
        let step = Self.direction(from: old, to: new)
        let picture = step == 0 ? nil : place.snapshotView(afterScreenUpdates: false)
        session = new
        model.isSearching = false
        model.session = new
        let terminal = new.terminal
        lift = 0
        terminal.frame = place.bounds
        terminal.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        place.addSubview(terminal)
        terminal.onSticky = { [weak self] in self?.showSticky() }
        terminal.onCursor = { [weak self] in
            self?.moveLight($0)
            self?.placeChips()
        }
        old?.suggester.onChange = nil
        new.suggester.onChange = { [weak self] in self?.placeChips() }
        new.fitter.onFit = { [weak self] in self?.tellFit() }
        terminal.onLetterSize = { [weak self] in self?.tellSize($0) }
        terminal.onPaste = { [weak self] in self?.pasted() }
        terminal.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        focus()
        old?.terminal.removeFromSuperview()
        slide(picture, step)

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

        shownLook = nil
        paint()
        showSticky()
        watch()
        view.setNeedsLayout()
        placeChips()
    }

    /// 1: the new one lies to the right, -1: to the left, 0: nothing to slide.
    private static func direction(from old: Session?, to new: Session) -> CGFloat {
        guard let old, !UIAccessibility.isReduceMotionEnabled else { return 0 }
        let open = SessionManager.shared.open
        guard let a = open.firstIndex(where: { $0.id == old.id }), let b = open.firstIndex(where: { $0.id == new.id }) else { return 0 }
        // From the last one to the first it goes on in the same direction, so that a swipe always feels like a swipe.
        if open.count > 2, abs(a - b) == open.count - 1 { return a > b ? 1 : -1 }
        return b > a ? 1 : -1
    }

    private func slide(_ picture: UIView?, _ step: CGFloat) {
        guard let picture, let terminal = session?.terminal, place.bounds.width > 0 else { return }
        let way = place.bounds.width + 20
        picture.frame = place.bounds
        place.addSubview(picture)
        terminal.transform = CGAffineTransform(translationX: way * step, y: 0)
        UIView.animate(springDuration: 0.34, bounce: 0) {
            terminal.transform = .identity
            picture.transform = CGAffineTransform(translationX: -way * step, y: 0)
        } completion: { _ in
            picture.removeFromSuperview()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bottom = view.safeAreaInsets.bottom
        topGap.constant = PillBar.height - PillBar.rise
        rememberKeyboard()
        panelHeight.constant = isRaised ? raisedHeight : settings.keyboardRoom.height(width: view.bounds.width, window: view.bounds.height, bottom: bottom)
        readingHeight.constant = ReadingBar.height + max(bottom - 16, 0)
        padHeight.constant = bottom
        keepClearOfTheRim()
        guard view.window != nil, place.bounds.height > 40 else { return }
        if mode == .typing, !isDead { SessionManager.shared.area = place.bounds.size }
        session?.begin()
        placeChips()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // It belongs to the window: this view moves with the finger, and while it glides back its own edge is not where
        // the next finger comes down.
        view.window?.addGestureRecognizer(edge)
        focus()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        edge.view?.removeGestureRecognizer(edge)
    }

    // MARK: Keyboard, panel, nothing

    func go(_ new: GroundMode) {
        guard new != mode else { return }
        let old = mode
        mode = new
        model.isSearching = false
        session?.terminal.unmark()
        arrival?.cancel()
        isArriving = old == .panel && new == .typing
        focus()
        arrange()
        placeChips()
        onMode?(new)
        let isStill = UIAccessibility.isReduceMotionEnabled
        if old == .reading || new == .reading {
            UIView.animate(withDuration: isStill ? 0 : 0.25, delay: 0, options: [.beginFromCurrentState]) { self.view.layoutIfNeeded() }
        } else {
            // The text keeps its place. The keyboard slides away from the panel, or back over it.
            view.layoutIfNeeded()
            let bar: UIView = new == .panel ? tabsBox : keyRow
            bar.alpha = 0
            UIView.animate(withDuration: isStill ? 0 : 0.22) { bar.alpha = 1 }
        }
        if isArriving {
            arrival = Task { [weak self] in
                // With a Bluetooth keyboard none appears on the screen.
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                self?.arrived()
            }
        }
        let next: UIView = switch new {
        case .reading: readingBar.showButton
        case .typing: keyRow.hideButton
        case .panel: tabsBox
        }
        UIAccessibility.post(notification: .layoutChanged, argument: next)
    }

    @objc private func keyboardIsThere() { arrived() }

    private func arrived() {
        guard isArriving else { return }
        isArriving = false
        arrival?.cancel()
        arrange()
        view.layoutIfNeeded()
    }

    /// The panel will take the place of the keyboard, so its height is remembered.
    private func rememberKeyboard() {
        guard mode == .typing, !isDead, !isArriving, view.window != nil, session?.terminal.isFirstResponder == true else { return }
        settings.keyboardRoom.saw(view.bounds.maxY - stack.frame.maxY, width: view.bounds.width, window: view.bounds.height)
    }

    /// The terminal always has the focus, so that a Bluetooth keyboard works while the one on the screen is hidden.
    func focus() {
        guard let terminal = session?.terminal, view.window != nil, !model.isSearching else { return }
        terminal.inputView = mode == .typing && !isDead ? nil : noKeyboard
        if terminal.isFirstResponder { terminal.reloadInputViews() } else { _ = terminal.becomeFirstResponder() }
    }

    private func arrange() {
        keyRow.isHidden = mode != .typing || isDead
        tabsBox.isHidden = mode != .panel || isDead
        panelBox.isHidden = !(mode == .panel || isArriving) || isDead
        readingBar.isHidden = mode != .reading || isDead
        pad.isHidden = !isDead
        let lower: NSLayoutConstraint = isRaised ? aboveSearch : mode == .typing && !isDead && !isArriving ? aboveKeyboard : atTheBottom
        for one in [aboveKeyboard, atTheBottom, aboveSearch] as [NSLayoutConstraint] where one !== lower { one.isActive = false }
        lower.isActive = true
        let text: NSLayoutConstraint = isRaised ? textStays : textAboveKeys
        (isRaised ? textAboveKeys : textStays).isActive = false
        text.isActive = true
    }

    // MARK: Suggestions

    /// They lie over the last rows, directly above the keys. If the line that is typed stands there, the whole text moves
    /// up once and stays, so nothing jumps while they come and go. Its size does not change.
    private func placeChips() {
        guard let session, place.bounds.height > 40, !session.terminal.isMarking else { return }
        let terminal = session.terminal, found = session.suggester.chips
        let isPossible = mode == .typing && !isDead && !session.isScrolledUp && settings.suggests && !session.hasFullScreenProgram
        guard isPossible, lift > 0 || !found.isEmpty else {
            chips.show([], look: settings.look, isSolid: false)
            return move(terminal, by: 0, height: 0)
        }
        let cell = terminal.cell.height, count = terminal.terminalDimensions.rows
        // What is left of the height after the last whole row. If the text can be scrolled, it is at the top, as a piece of a row.
        let rest = max(0, min(place.bounds.height - CGFloat(count) * cell, cell))
        let restAbove = terminal.contentSize.height > place.bounds.height ? rest : 0
        let rows = ChipRoom.rows(cell: Double(cell), rest: Double(rest)), cursor = terminal.cursorRow
        // On a lying phone there may be hardly any room.
        let shown = count >= rows + 3 ? found : []
        let wanted = ChipRoom.lift(now: lift, rows: rows, below: count - 1 - cursor, above: cursor, hasChips: !shown.isEmpty)
        let isHidingTheLine = wanted == 0 && count - 1 - cursor < rows
        let height = CGFloat(rows) * cell + rest
        if chipsHeight.constant != height { chipsHeight.constant = height }
        chips.show(isHidingTheLine ? [] : shown, look: settings.look, isSolid: wanted == 0)
        move(terminal, by: wanted, height: wanted == 0 ? 0 : CGFloat(wanted) * cell + restAbove)
    }

    private func move(_ terminal: DuskTerminalView, by rows: Int, height: CGFloat) {
        let frame = place.bounds.offsetBy(dx: 0, dy: -height)
        guard terminal.superview === place, rows != lift || abs(terminal.frame.minY - frame.minY) > 0.1 else { return }
        lift = rows
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            terminal.frame = frame
        }
    }

    // MARK: Searching in the panel

    private func search(_ begins: Bool) {
        guard !begins else { return rise() }
        focus()
        guard isRaised else { return }
        isRaised = false
        arrange()
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25) {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
    }

    /// Room for the field and three or four lines, but never up to the clock.
    private var raisedHeight: CGFloat {
        let room = view.bounds.height + aboveSearch.constant - view.safeAreaInsets.top - PillBar.height - PanelTabs.height - 12
        return max(min(room, 236), 96)
    }

    @objc private func keyboardMoves(_ note: Notification) {
        guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        keyboardHeight = view.bounds.maxY - view.convert(end, from: nil).minY
        rise()
    }

    /// The keyboard of the search field and the news that it has the focus can come in any order.
    private func rise() {
        guard model.isSearching, mode == .panel, keyboardHeight > 40 else { return }
        if !isRaised { textStays.constant = place.frame.maxY - view.bounds.maxY }
        isRaised = true
        aboveSearch.constant = -keyboardHeight
        arrange()
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25) {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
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
        case .paste:
            terminal.paste(nil)
        }
    }

    private func showKeys() {
        let row = settings.keyRow
        guard row != shownRow else { return }
        shownRow = row
        keyRow.strip.show(row.keys, look: settings.look, hands: model.hands)
        showSticky()
    }

    private func showSticky() {
        guard let terminal = session?.terminal else { return }
        keyRow.show(control: terminal.control, alt: terminal.alt)
        model.grid?.caps.show(control: terminal.control, alt: terminal.alt)
    }

    // MARK: The clipboard

    /// Something was copied since the app was looked at last: the key that pastes it appears in the row. Only whether
    /// there is text is asked, not which.
    @objc private func clipboardChanged() {
        let board = UIPasteboard.general
        guard let known = settings.knownClipboard else {
            settings.knownClipboard = board.changeCount
            return
        }
        keyRow.offersPaste = board.changeCount != known && board.hasStrings
    }

    private func pasted() {
        settings.knownClipboard = UIPasteboard.general.changeCount
        keyRow.offersPaste = false
    }

    /// What lies there now is old when somebody comes back.
    @objc private func leavesTheApp() { settings.knownClipboard = UIPasteboard.general.changeCount }

    // MARK: The password

    /// Types the saved password of this server where it asks for one. Only for the owner of the phone.
    private func password() {
        guard let session else { return }
        guard session.hasPassword else {
            say(T("There is no password"), session.isPractice
                ? T("The practice server has none. With your own server this key types its saved password, for sudo.")
                : T("You log in here with a key. The app has no password that it could type."))
            return
        }
        guard Lock.isPossible else {
            say(T("The phone has no code"), T("Set one in the settings of the phone first. Without it the app cannot know that it is you."))
            return
        }
        guard !PasswordQuestion.isAsked(in: session.terminal.cursorLine) else { return typePassword(session) }
        let question = UIAlertController(
            title: T("Nobody asks for a password here"),
            message: T("If the server does not ask for it, the password can be seen and stays in the history."), preferredStyle: .alert)
        question.addAction(UIAlertAction(title: T("Cancel"), style: .cancel))
        question.addAction(UIAlertAction(title: T("Type it anyway"), style: .destructive) { [weak self] _ in self?.typePassword(session) })
        present(question, animated: true)
    }

    private func typePassword(_ session: Session) {
        Task {
            guard await Lock.ask(T("To type the password of this server")) else { return }
            session.typePassword()
            focus()
        }
    }

    private func say(_ title: String, _ text: String) {
        let note = UIAlertController(title: title, message: text, preferredStyle: .alert)
        note.addAction(UIAlertAction(title: T("OK"), style: .default))
        present(note, animated: true)
    }

    // MARK: State

    /// Called again whenever something changes that is read in it.
    private func watch() {
        watching += 1
        let number = watching
        withObservationTracking {
            paint()
            showState()
            showKeys()
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.watching == number else { return }
                self.watch()
            }
        }
    }

    private func paint() {
        let look = settings.look
        guard look != shownLook else { return }
        shownLook = look
        view.backgroundColor = look.ground.ui
        ground.backgroundColor = look.ground.ui
        horizon.look = look
        keyRow.paint(look, target: session?.terminal)
        model.grid?.paint(look)
        readingBar.paint(look)
        sizeLabel.textColor = look.text.ui
        sizeLabel.backgroundColor = look.key.ui
        endButton.configuration?.baseBackgroundColor = look.key.ui
        endButton.configuration?.baseForegroundColor = look.accent.ui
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
        placeChips()
        stripBox.isHidden = session.phase == .open
        if session.phase == .open { moveLight(session.terminal.caretFrame.midX) }
        if isDead == session.isLive {
            isDead = !session.isLive
            isArriving = false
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
        tell(T("%@ pt, %d × %d", Double(size).formatted(.number), grid?.cols ?? 0, grid?.rows ?? 0))
    }

    private func tellFit() {
        let grid = session?.terminal.terminalDimensions
        let text = T("Fits, %d × %d", grid?.cols ?? 0, grid?.rows ?? 0)
        tell(text)
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    /// A few words in the middle that leave by themselves.
    private func tell(_ text: String) {
        sizeLabel.text = text
        sizeLabel.alpha = 1
        hideSizeLabel?.cancel()
        hideSizeLabel = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            UIView.animate(withDuration: 0.2) { self?.sizeLabel.alpha = 0 }
        }
    }

    // MARK: Back to the list

    @objc private func pulledFromTheEdge(_ gesture: UIScreenEdgePanGestureRecognizer) {
        // Measured in the window: this view moves with the finger.
        let way = max(0, gesture.translation(in: view.window).x)
        switch gesture.state {
        case .began, .changed: onPull?(.by(way))
        case .ended:
            let speed = gesture.velocity(in: view.window).x
            onPull?(way > view.bounds.width * 0.35 || (speed > 500 && way > 30) ? .away : .back)
        default: onPull?(.back)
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
        settings.changeLetters(by: step)
        tellSize(settings.letterSize)
    }
}

extension TerminalController: UIGestureRecognizerDelegate {
    /// Not while something lies above the terminal.
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        view.window?.rootViewController?.presentedViewController == nil
    }

    /// The text scrolls and marks only when the finger did not come from the edge.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { true }
}

/// Keeps what lies in it clear of the notch of a lying phone, but lets it reach down to the edge.
private final class SidesOnly: UIView {
    init(_ content: UIView) {
        super.init(frame: .zero)
        clipsToBounds = true
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

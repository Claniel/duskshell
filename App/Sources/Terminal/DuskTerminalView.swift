import DuskLogic
import SwiftTerm
import TerminalCore
import UIKit

/// SwiftTerm draws the letters and understands the server. What fingers do is decided here.
///
/// SwiftTerm brings its own taps (double tap marks a word, a tap opens a link). They are not let in, see
/// `addGestureRecognizer`. Its own scrolling through the history stays, because it is the one of the phone.
final class DuskTerminalView: TerminalView {
    weak var session: Session?
    /// The look of `ctrl` and `alt` on the screen follows these.
    var onSticky: (() -> Void)?
    /// The light on the horizon follows the cursor.
    var onCursor: ((CGFloat) -> Void)?
    var onLetterSize: ((CGFloat) -> Void)?
    /// What lay on the clipboard is typed now.
    var onPaste: (() -> Void)?

    var control = StickyKey.off { didSet { if control != oldValue { onSticky?() } } }
    var alt = StickyKey.off { didSet { if alt != oldValue { onSticky?() } } }

    private(set) var marking: Marking?
    var isMarking: Bool { marking != nil }

    private var isInstallingOwnGestures = false
    private let firstHandle = MarkHandle(.first)
    private let lastHandle = MarkHandle(.last)
    private var loupe: UITextLoupeSession?
    private var edgeScroll: Task<Void, Never>?
    private var lastDrag: (handle: MarkHandle, point: CGPoint)?
    private var unmarkedAt = Date.distantPast
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    private var menuPoint = CGPoint.zero
    private var menuLink: String?

    private lazy var judge = GestureJudge(self)
    fileprivate let wheelPan = UIPanGestureRecognizer()
    fileprivate let oneTap = UITapGestureRecognizer()
    fileprivate let twoTaps = UITapGestureRecognizer()
    private let hold = UILongPressGestureRecognizer()
    fileprivate let pinch = UIPinchGestureRecognizer()
    fileprivate let sidePan = UIPanGestureRecognizer()
    /// Whether two fingers change the letters or push the terminal to the side.
    private var twoFingers = TwoFingers()
    private var shownTheme: Theme?
    private var wheel = WheelMotion(step: 40)
    private var wheelPoint = CGPoint.zero
    private var coasting: CADisplayLink?
    private var pinchStart: CGFloat = 0
    private var cursorLater = false
    private var scrollingLater = false

    init(settings: AppSettings) {
        var options = TerminalOptions.default
        options.scrollback = 10_000
        options.enableSixelReported = false
        // A server may send pictures, but never name a file of this phone that should be shown.
        options.kittyGraphics.localMediaPolicy = []
        super.init(
            frame: CGRect(x: 0, y: 0, width: 320, height: 400), font: Mono.font(Mono.regular, settings.letterSize), options: options)

        inputAccessoryView = nil
        touchLinkActivation = .none
        linkHighlightMode = .hover
        bellStyle = .sound
        // Programs choose colours for a black or a white window. Too dark ones are lifted until they can be read.
        minimumContrastRatio = 4.5
        // SwiftTerm would draw its own small handles under ours.
        selectionHandleColor = .clear
        showsHorizontalScrollIndicator = false
        alwaysBounceHorizontal = false
        contentInsetAdjustmentBehavior = .never
        // Not "terminal": a symbol of the system has that name, and every picture is called like its symbol.
        accessibilityIdentifier = "screen"
        accessibilityLabel = T("Terminal")

        installGestures()
        for handle in [firstHandle, lastHandle] {
            handle.isHidden = true
            addSubview(handle)
        }
        addInteraction(menu)
        setLetters(settings.letterSize)
        apply(settings)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func apply(_ settings: AppSettings) {
        wear(settings.theme)
        if abs(font.pointSize - settings.letterSize) > 0.01 { setLetters(settings.letterSize) }
        let style: CursorStyle = switch (settings.cursor, settings.cursorBlinks) {
        case (.block, true): .blinkBlock
        case (.block, false): .steadyBlock
        case (.bar, true): .blinkBar
        case (.bar, false): .steadyBar
        case (.underline, true): .blinkUnderline
        case (.underline, false): .steadyUnderline
        }
        setCursorStyle(style)
        wheel.step = max(Double(cell.height), 1) * settings.pace.rows
    }

    /// Also what has been written before changes its colours, programs only name them by number.
    private func wear(_ theme: Theme) {
        guard theme != shownTheme else { return }
        shownTheme = theme
        nativeBackgroundColor = theme.ground.ui
        nativeForegroundColor = theme.text.ui
        installColors(theme.ansi.map { SwiftTerm.Color(red8: UInt16($0.red), green8: UInt16($0.green), blue8: UInt16($0.blue)) })
        caretColor = theme.cursor.ui
        caretTextColor = theme.letterOnCursor.ui
        selectedTextBackgroundColor = theme.marked.ui
        selectedTextForegroundColor = theme.textOnMarked.ui
        for handle in [firstHandle, lastHandle] { handle.tone = theme.look.accent.ui }
        keyboardAppearance = theme.isDark ? .dark : .light
        if isFirstResponder { reloadInputViews() }
    }

    private func setLetters(_ size: CGFloat) {
        unmark()
        setFonts(
            normal: Mono.font(Mono.regular, size), bold: Mono.font(Mono.bold, size), italic: Mono.font(Mono.italic, size),
            boldItalic: Mono.font(Mono.boldItalic, size))
        wheel.step = max(Double(cell.height), 1) * AppSettings.shared.pace.rows
    }

    /// One cell, in points.
    var cell: CGSize {
        let grid = terminalDimensions
        guard grid.cols > 0, grid.rows > 0 else { return CGSize(width: 7, height: 15) }
        let all = getOptimalFrameSize()
        return CGSize(width: all.width / CGFloat(grid.cols), height: all.height / CGFloat(grid.rows))
    }

    var wantsBracketedPaste: Bool { terminalInputStateSnapshot()?.bracketedPasteMode ?? false }

    // MARK: After a break

    /// The old picture stays, a new session begins below it.
    func beginAgain(note: String?) {
        unmark()
        // Leaves the full screen, the mouse and the other special modes that the lost program had switched on.
        feed(text: "\u{1B}[?1049l\u{1B}[?1000l\u{1B}[?1002l\u{1B}[?1003l\u{1B}[?1006l\u{1B}[?1004l\u{1B}[?2004l\u{1B}[?1l\u{1B}[<u\u{1B}[r\u{1B}[?25h\u{1B}[0m")
        feed(text: "\u{1B}[999;1H\r\n")
        if let note { feed(text: "\u{1B}[90m\(note)\u{1B}[0m\r\n") }
    }

    // MARK: Output

    func outputArrived() {
        noticeScrolling()
        guard !cursorLater else { return }
        cursorLater = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            cursorLater = false
            session?.suggester.screenChanged()
            onCursor?(caretFrame.midX)
        }
    }

    func noticeScrolling() {
        guard !scrollingLater else { return }
        scrollingLater = true
        // The callback may come while SwiftTerm still holds its lock.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            scrollingLater = false
            guard let session else { return }
            let up = canScroll && scrollPosition < 0.9999
            if session.isScrolledUp != up { session.isScrolledUp = up }
        }
    }

    func backToTheEnd() {
        scroll(toPosition: 1)
        noticeScrolling()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        placeHandles()
    }

    override var contentOffset: CGPoint {
        didSet { if contentOffset != oldValue { noticeScrolling() } }
    }

    /// The line in which the cursor stands, up to the cursor, wherever the person has scrolled to.
    var cursorLine: String {
        guard let content = terminalContentSnapshot(region: .history(maximumScrollbackRows: 0)),
            let row = content.rows.first(where: { $0.absoluteRow == content.cursorRow })
        else { return "" }
        return row.cells.prefix(content.cursorColumn).map { $0.isBlank ? " " : $0.text }.joined()
    }

    /// The rows around the cursor as plain text, wherever the person has scrolled to.
    func rowsAtCursor() -> RowsAtCursor? {
        guard let content = terminalContentSnapshot(region: .history(maximumScrollbackRows: 0)),
            let index = content.rows.firstIndex(where: { $0.absoluteRow == content.cursorRow })
        else { return nil }
        func text(_ cells: some Collection<TerminalCellSnapshot>) -> String {
            var result = "", isSecondHalf = false
            for cell in cells {
                if !cell.isBlank { result += cell.text } else if !isSecondHalf { result += " " }
                isSecondHalf = !cell.isBlank && cell.width == 2
            }
            return result
        }
        // tmux, screen and mc have a line of their own at the bottom, or two.
        let below = content.rows[(index + 1)...].dropLast(content.bufferKind == .alt ? 2 : 0)
        return RowsAtCursor(
            above: content.rows[..<index].suffix(8).map { text($0.cells) },
            line: text(content.rows[index].cells.prefix(content.cursorColumn)),
            isFreeBelow: below.allSatisfy { $0.cells.allSatisfy { $0.isBlank || $0.text == " " } })
    }

    /// The row with the cursor, counted from the first one of the screen.
    var cursorRow: Int {
        guard let content = terminalContentSnapshot(region: .history(maximumScrollbackRows: 0)) else { return 0 }
        return content.rows.firstIndex { $0.absoluteRow == content.cursorRow } ?? 0
    }

    /// The last line with something in it, for the list of open terminals.
    var lastLine: String {
        let rows = terminalContentSnapshot(region: .history(maximumScrollbackRows: 0))?.rows ?? []
        return rows.last { !$0.text.allSatisfy(\.isWhitespace) }?.text.trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// What stands on the screen, for the tests. VoiceOver reads the terminal line by line, that is SwiftTerm's work.
    override var accessibilityValue: String? {
        get {
            guard AppInfo.isTested else { return super.accessibilityValue }
            return visibleRowsText(0..<terminalDimensions.rows).joined(separator: "\n") + "\u{1F}\(cell.width) \(cell.height)"
        }
        set { super.accessibilityValue = newValue }
    }

    // MARK: Typing

    /// A key without a letter, together with what is on of `ctrl` and `alt`.
    func press(key: KeyID) {
        guard let special = key.special else { return }
        let application = terminalInputStateSnapshot()?.applicationCursor ?? false
        press(KeyBytes.special(special.key, switchedOn.union(special.modifiers), applicationCursor: application))
    }

    func press(text: String, control: Bool = false) {
        press(KeyBytes.text(text, control ? switchedOn.union(.control) : switchedOn))
    }

    private var switchedOn: KeyModifiers { KeyModifiers(control: control.isOn, alt: alt.isOn) }

    private func press(_ bytes: [UInt8]) {
        unmark()
        backToTheEnd()
        session?.send(bytes)
        control.used()
        alt.used()
    }

    override func insertText(_ text: String) {
        unmark()
        guard control.isOn || alt.isOn else {
            super.insertText(text)
            return
        }
        // The keyboard sometimes says that nothing was typed. That must not use up ctrl.
        guard !text.isEmpty else { return }
        press(text: text)
    }

    override func deleteBackward() {
        unmark()
        guard alt.isOn || control.isOn else {
            super.deleteBackward()
            return
        }
        press(key: .backspace)
    }

    /// Two gaps of SwiftTerm: F12 sends nothing, and Ctrl or Option with a Cyrillic keyboard has no Latin letter.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if isMarking, presses.contains(where: { $0.key != nil }) { unmark() }
        if keyboardEnhancementFlags.isEmpty, presses.count == 1, let key = presses.first?.key,
            let bytes = HardwareKeys.bytes(key)
        {
            session?.send(bytes)
            return
        }
        super.pressesBegan(presses, with: event)
    }

    /// The delete key goes on repeating at an empty line too: the server knows what there is to delete.
    override var hasText: Bool { true }

    // MARK: Clipboard

    override func copy(_ sender: Any?) {
        guard let text = getSelection(), !text.isEmpty else { return }
        UIPasteboard.general.string = text
        Feedback.keyPressed()
        unmark()
    }

    override func paste(_ sender: Any?) {
        unmark()
        if let text = UIPasteboard.general.string { session?.paste(text) }
        onPaste?()
    }

    /// The paste keys. They are made by iOS, so there is no question whether pasting is allowed.
    override func paste(itemProviders: [NSItemProvider]) {
        guard let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
        _ = provider.loadObject(ofClass: NSString.self) { [weak self] text, _ in
            guard let text = text as? String else { return }
            Task { @MainActor in
                self?.unmark()
                self?.session?.paste(text)
                self?.onPaste?()
            }
        }
    }

    override func selectAll(_ sender: Any?) {
        let rows = max(0, topRow + terminalDimensions.rows - 1)
        selectAll()
        mark(Marking(Spot(column: 0, row: 0), Spot(column: max(0, terminalDimensions.cols - 1), row: rows)), select: false)
        showMenu()
    }

    // MARK: Gestures

    override func addGestureRecognizer(_ gesture: UIGestureRecognizer) {
        if !isInstallingOwnGestures {
            if gesture is UITapGestureRecognizer || gesture is UILongPressGestureRecognizer { return }
            // Exactly this class: the one of UIScrollView is its own, and the ones for a trackpad say so.
            if type(of: gesture) == UIPanGestureRecognizer.self, let pan = gesture as? UIPanGestureRecognizer,
                pan.allowedScrollTypesMask.isEmpty
            {
                return
            }
        }
        super.addGestureRecognizer(gesture)
    }

    private func installGestures() {
        isInstallingOwnGestures = true
        defer { isInstallingOwnGestures = false }

        twoTaps.numberOfTapsRequired = 2
        hold.minimumPressDuration = 0.35
        wheelPan.maximumNumberOfTouches = 1
        sidePan.minimumNumberOfTouches = 2
        sidePan.maximumNumberOfTouches = 2

        oneTap.addTarget(self, action: #selector(tappedOnce))
        twoTaps.addTarget(self, action: #selector(tappedTwice))
        hold.addTarget(self, action: #selector(held))
        wheelPan.addTarget(self, action: #selector(turnedWheel))
        pinch.addTarget(self, action: #selector(pinched))
        sidePan.addTarget(self, action: #selector(pushedAside))
        for gesture in [oneTap, twoTaps, hold, wheelPan, pinch, sidePan] {
            gesture.delegate = judge
            addGestureRecognizer(gesture)
        }
        for handle in [firstHandle, lastHandle] {
            handle.grab.addTarget(self, action: #selector(draggedHandle))
        }
    }

    @objc private func tappedOnce(_ gesture: UITapGestureRecognizer) {
        coast(false)
        if isMarking {
            unmark()
            unmarkedAt = .now
            return
        }
        // After a sheet the keyboard may have lost the terminal. Does nothing while one reads.
        if !isFirstResponder { _ = becomeFirstResponder() }
        forwardTap(at: gesture.location(in: self))
    }

    @objc private func tappedTwice(_ gesture: UITapGestureRecognizer) {
        guard Date.now.timeIntervalSince(unmarkedAt) > 0.5 else { return }
        let key: KeyID
        switch AppSettings.shared.doubleTap {
        case .tab: key = .tab
        case .backTab: key = .backTab
        case .escape: key = .esc
        case .enter: key = .enter
        case .nothing: return
        }
        Feedback.doubleTapped()
        press(key: key)
    }

    /// Who scrolls when a finger moves.
    fileprivate enum Scroller { case history, wheel, arrows }

    fileprivate var scroller: Scroller {
        guard let state = terminalInputStateSnapshot() else { return .history }
        if state.mouseMode != .off { return .wheel }
        return state.isAlternateBuffer ? .arrows : .history
    }

    @objc private func turnedWheel(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            coast(false)
            wheel.begin()
            wheelPoint = gesture.location(in: self)
        case .changed:
            let distance = gesture.translation(in: self).y
            gesture.setTranslation(.zero, in: self)
            wheelPoint = gesture.location(in: self)
            turn(wheel.move(by: Double(distance)))
        case .ended:
            wheel.release(velocity: Double(gesture.velocity(in: self).y))
            coast(wheel.isRunning)
        default:
            coast(false)
        }
    }

    private func turn(_ turns: Int) {
        guard turns != 0 else { return }
        switch scroller {
        case .history:
            coast(false)
        case .wheel:
            let spot = self.spot(at: wheelPoint)
            for _ in 0..<abs(turns) {
                sendMouseEvent(button: turns > 0 ? 4 : 5, release: false, col: spot.column, row: max(0, spot.row - topRow))
            }
        case .arrows:
            for _ in 0..<abs(turns) {
                if turns > 0 { sendKeyUp() } else { sendKeyDown() }
            }
        }
    }

    private func coast(_ go: Bool) {
        coasting?.invalidate()
        coasting = nil
        guard go else {
            wheel.begin()
            return
        }
        let link = CADisplayLink(target: WeakTick(self), selector: #selector(WeakTick.tick))
        link.add(to: .main, forMode: .common)
        coasting = link
    }

    fileprivate func coastTick(_ link: CADisplayLink) {
        turn(wheel.coast(for: link.targetTimestamp - link.timestamp))
        if !wheel.isRunning { coast(false) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A finger on the glass stops what still runs on.
        if coasting != nil { coast(false) }
        super.touchesBegan(touches, with: event)
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pinchStart = font.pointSize
            if sidePan.state == .possible { twoFingers = TwoFingers() }
            unmark()
        case .changed:
            let way = sidePan.translation(in: window)
            guard twoFingers.move(x: way.x, y: way.y, scale: gesture.scale) == .size else { return }
            let sizes = AppSettings.letterSizes
            let wanted = ((pinchStart * gesture.scale) * 2).rounded() / 2
            let size = min(max(wanted, sizes.lowerBound), sizes.upperBound)
            guard abs(size - font.pointSize) >= 0.5 else { return }
            setLetters(size)
            onLetterSize?(size)
        case .ended, .cancelled:
            AppSettings.shared.letterSize = Double(font.pointSize)
        default:
            break
        }
    }

    /// Two fingers to the side: the neighbour comes.
    @objc private func pushedAside(_ gesture: UIPanGestureRecognizer) {
        let way = gesture.translation(in: window)
        switch gesture.state {
        case .began:
            if pinch.state == .possible { twoFingers = TwoFingers() }
        case .changed:
            twoFingers.move(x: way.x, y: way.y, scale: pinch.state == .possible ? 1 : pinch.scale)
        case .ended:
            let step = twoFingers.step(x: way.x, velocity: gesture.velocity(in: window).x, width: bounds.width)
            if step != 0 { SessionManager.shared.step(step) }
        default:
            break
        }
    }

    // MARK: Marking

    /// The number of the first row that can be seen, counted from the oldest one.
    private var topRow: Int { terminalStateSnapshot().viewportRow }

    private func spot(at point: CGPoint) -> Spot {
        let cell = self.cell, grid = terminalDimensions
        let top = topRow
        let row = top + Int(((point.y - contentOffset.y) / cell.height).rounded(.down))
        return Spot(
            column: min(max(Int((point.x / cell.width).rounded(.down)), 0), max(grid.cols - 1, 0)),
            row: min(max(row, top), top + max(grid.rows - 1, 0)))
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            coast(false)
            menu.dismissMenu()
            menuPoint = point
            menuLink = linkRequest(at: point)?.link
            let top = topRow
            let rows = (terminalContentSnapshot(region: .viewport)?.rows ?? []).map {
                ScreenRow(cells: $0.cells.map { $0.isBlank ? "" : $0.text }, continues: $0.isWrapped)
            }
            if let word = Marking.word(at: spot(at: point), in: rows, top: top) {
                mark(word)
                Feedback.marked()
                loupe = UITextLoupeSession.begin(at: point, fromSelectionWidgetView: nil, in: self)
            } else {
                unmark()
            }
        case .changed:
            guard isMarking, hypot(point.x - menuPoint.x, point.y - menuPoint.y) > cell.width || lastDrag != nil else { return }
            // Without letting go: the word grows with the finger.
            let handle = lastDrag?.handle ?? (point.y < menuPoint.y - cell.height / 2 || point.x < menuPoint.x ? firstHandle : lastHandle)
            drag(handle, to: point)
        case .ended:
            endDrag()
            showMenu()
        default:
            endDrag()
        }
    }

    @objc private func draggedHandle(_ gesture: UILongPressGestureRecognizer) {
        guard let handle = gesture.view as? MarkHandle else { return }
        switch gesture.state {
        case .began:
            menu.dismissMenu()
            let start = gesture.location(in: self)
            handle.grip = CGSize(width: start.x - handle.anchor.x, height: start.y - handle.anchor.y)
            loupe = UITextLoupeSession.begin(at: handle.anchor, fromSelectionWidgetView: handle, in: self)
        case .changed:
            let point = gesture.location(in: self)
            drag(lastDrag?.handle ?? handle, to: CGPoint(x: point.x - handle.grip.width, y: point.y - handle.grip.height))
        case .ended:
            endDrag()
            showMenu()
        default:
            endDrag()
        }
    }

    private func drag(_ handle: MarkHandle, to point: CGPoint) {
        guard let marking else { return }
        let moved = marking.moving(handle.side, to: spot(at: point))
        let now = moved.handle == .first ? firstHandle : lastHandle
        if moved.marking != marking {
            mark(moved.marking)
            Feedback.marked()
        }
        lastDrag = (now, point)
        loupe?.move(to: point, withCaretRect: .null, trackingCaret: false)
        scrollAtTheEdge(point)
    }

    private func endDrag() {
        edgeScroll?.cancel()
        edgeScroll = nil
        lastDrag = nil
        loupe?.invalidate()
        loupe = nil
    }

    /// Beyond the edge the text moves, the faster the further the finger is out.
    private func scrollAtTheEdge(_ point: CGPoint) {
        let y = point.y - contentOffset.y
        let out: CGFloat = y < 4 ? y - 4 : (y > bounds.height - 4 ? y - bounds.height + 4 : 0)
        guard out != 0, scroller == .history else {
            edgeScroll?.cancel()
            edgeScroll = nil
            return
        }
        guard edgeScroll == nil else { return }
        edgeScroll = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let drag = self.lastDrag else { return }
                let y = drag.point.y - self.contentOffset.y
                let up = y < self.bounds.height / 2
                let lines = 1 + Int(abs(up ? y : y - self.bounds.height) / 30)
                let before = self.contentOffset.y
                if up { self.scrollUp(lines: lines) } else { self.scrollDown(lines: lines) }
                // The finger stays where it is on the glass, so it now stands on another row.
                self.drag(drag.handle, to: CGPoint(x: drag.point.x, y: drag.point.y + self.contentOffset.y - before))
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func mark(_ new: Marking, select: Bool = true) {
        marking = new
        if select {
            var end = new.last.column + 1
            // The second half of a wide letter belongs to it.
            let row = new.last.row - topRow
            if let cells = terminalContentSnapshot(region: .viewport)?.rows, cells.indices.contains(row),
                cells[row].cells.indices.contains(new.last.column), cells[row].cells[new.last.column].width == 2
            {
                end += 1
            }
            setSelectionRange(
                start: Position(col: new.first.column, row: new.first.row), end: Position(col: end, row: new.last.row))
        }
        requestRedraw()
        placeHandles()
    }

    func unmark() {
        guard marking != nil else { return }
        marking = nil
        endDrag()
        menu.dismissMenu()
        selectNone()
        requestRedraw()
        placeHandles()
        session?.markingEnded()
    }

    private func placeHandles() {
        guard let marking else {
            firstHandle.isHidden = true
            lastHandle.isHidden = true
            return
        }
        let cell = self.cell
        let visible = CGRect(origin: contentOffset, size: bounds.size)
        let shift = contentOffset.y - CGFloat(topRow) * cell.height
        firstHandle.place(
            at: CGPoint(x: CGFloat(marking.first.column) * cell.width, y: CGFloat(marking.first.row) * cell.height + shift),
            cell: cell, inside: visible)
        lastHandle.place(
            at: CGPoint(x: CGFloat(marking.last.column + 1) * cell.width, y: CGFloat(marking.last.row) * cell.height + shift),
            cell: cell, inside: visible)
        bringSubviewToFront(firstHandle)
        bringSubviewToFront(lastHandle)
    }

    // MARK: Menu

    private func showMenu() {
        let point: CGPoint
        if let marking {
            let cell = self.cell, shift = contentOffset.y - CGFloat(topRow) * cell.height
            let y = CGFloat(marking.first.row) * cell.height + shift
            point = CGPoint(x: (CGFloat(marking.first.column) + 0.5) * cell.width, y: max(y, contentOffset.y))
        } else {
            point = menuPoint
        }
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
    }

    private func markedArea() -> CGRect {
        guard let marking else { return CGRect(origin: menuPoint, size: cell) }
        let cell = self.cell, shift = contentOffset.y - CGFloat(topRow) * cell.height
        let oneRow = marking.first.row == marking.last.row
        let left = oneRow ? CGFloat(marking.first.column) * cell.width : 0
        let right = oneRow ? CGFloat(marking.last.column + 1) * cell.width : bounds.width
        let area = CGRect(
            x: left, y: CGFloat(marking.first.row) * cell.height + shift, width: right - left,
            height: CGFloat(marking.last.row - marking.first.row + 1) * cell.height)
        // Room for the handles.
        return area.insetBy(dx: 0, dy: -14).intersection(CGRect(origin: contentOffset, size: bounds.size))
    }
}

extension DuskTerminalView: UIEditMenuInteractionDelegate {
    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        // Paste has to be the one of iOS, then nobody is asked for permission each time.
        func system(_ action: Selector, in elements: [UIMenuElement]) -> UIMenuElement? {
            for element in elements {
                if let command = element as? UICommand, command.action == action { return command }
                if let menu = element as? UIMenu, let found = system(action, in: menu.children) { return found }
            }
            return nil
        }
        var items: [UIMenuElement] = []
        if isMarking {
            items.append(
                system(#selector(UIResponderStandardEditActions.copy(_:)), in: suggestedActions)
                    ?? UIAction(title: T("Copy")) { [weak self] _ in self?.copy(nil) })
        }
        if UIPasteboard.general.hasStrings {
            items.append(
                system(#selector(UIResponderStandardEditActions.paste(_:)), in: suggestedActions)
                    ?? UIAction(title: T("Paste")) { [weak self] _ in self?.paste(nil) })
        }
        items.append(UIAction(title: T("Select all")) { [weak self] _ in self?.selectAll(nil) })
        if let menuLink, let url = URL(string: menuLink), ["http", "https", "mailto"].contains(url.scheme?.lowercased()) {
            items.append(UIAction(title: T("Open link")) { [weak self] _ in
                self?.unmark()
                UIApplication.shared.open(url)
            })
        }
        return UIMenu(children: items)
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        markedArea()
    }
}

/// Decides which gesture may begin. An object of its own: UIScrollView answers these questions for its gestures itself,
/// and a subclass that answers them too would take that away from it.
private final class GestureJudge: NSObject, UIGestureRecognizerDelegate {
    private weak var view: DuskTerminalView?

    init(_ view: DuskTerminalView) { self.view = view }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let view else { return false }
        return gesture !== view.wheelPan || view.scroller != .history
    }

    /// What two fingers mean is only clear after a moment, so both gestures watch until then.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        guard let view else { return false }
        return gesture === view.sidePan || other === view.sidePan
    }

    /// The handles have their own gesture.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !(touch.view is MarkHandle) }

    /// A tap that ends the marking does not have to wait whether a second one follows.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        guard let view else { return false }
        return gesture === view.oneTap && other === view.twoTaps && !view.isMarking
    }
}

/// CADisplayLink holds on to its target. This one lets go.
private final class WeakTick: NSObject {
    private weak var view: DuskTerminalView?

    init(_ view: DuskTerminalView) { self.view = view }

    @MainActor @objc func tick(_ link: CADisplayLink) {
        guard let view else {
            link.invalidate()
            return
        }
        view.coastTick(link)
    }
}

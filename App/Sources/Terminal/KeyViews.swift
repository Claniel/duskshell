import DuskLogic
import UIKit

/// What a key view needs to know, wherever it is.
@MainActor
struct KeyHands {
    var press: (KeyID) -> Void
    /// Who gets what is pasted.
    var pasteTarget: () -> UIResponder?
}

/// Keys side by side that can be swiped when there are too many.
final class KeyStrip: UIScrollView {
    private(set) var caps: [KeyCap] = []
    private var all: [UIView] = []

    init() {
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        alwaysBounceHorizontal = false
        // The key has to light up at once, and a swipe that begins on a key has to be a swipe.
        delaysContentTouches = false
        scrollsToTop = false
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func show(_ keys: [KeyID], look: Look, hands: KeyHands) {
        all.forEach { $0.removeFromSuperview() }
        all = keys.map { key in
            guard key != .paste else {
                let cap = PasteCap(.letter, "key.paste")
                cap.show(look, target: hands.pasteTarget())
                return cap
            }
            let cap = KeyCap(key, .letter, look: look)
            cap.onPress = hands.press
            return cap
        }
        all.forEach(addSubview)
        caps = all.compactMap { $0 as? KeyCap }
        setNeedsLayout()
    }

    func paint(_ look: Look, target: UIResponder?) {
        for view in all {
            (view as? KeyCap)?.look = look
            (view as? PasteCap)?.show(look, target: target)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let widths = all.map { ($0 as? KeyCap)?.wantedWidth ?? PasteCap.width }
        let sum = widths.reduce(0, +)
        // On a wide screen the keys share the room instead of leaving a hole.
        let more = sum < bounds.width && !all.isEmpty ? min((bounds.width - sum) / CGFloat(all.count), 26) : Self.stretch(widths, bounds.width)
        var x: CGFloat = 0
        for (view, width) in zip(all, widths) {
            view.frame = CGRect(x: x, y: 0, width: width + more, height: bounds.height)
            x += width + more
        }
        let size = CGSize(width: x, height: bounds.height)
        if contentSize != size { contentSize = size }
        fade()
    }

    /// The last key that can be seen is a whole one: the keys before it take what is left.
    /// Whether the key that pastes can be seen without swiping, when the row is so wide.
    func showsPaste(in width: CGFloat) -> Bool {
        guard let index = all.firstIndex(where: { $0 is PasteCap }) else { return false }
        return all[...index].map { ($0 as? KeyCap)?.wantedWidth ?? PasteCap.width }.reduce(0, +) <= width
    }

    private static func stretch(_ widths: [CGFloat], _ room: CGFloat) -> CGFloat {
        var sum: CGFloat = 0, count = 0
        for width in widths {
            guard sum + width <= room + 0.5 else { break }
            sum += width
            count += 1
        }
        return count > 0 ? (room - sum) / CGFloat(count) : 0
    }

    // MARK: There is more to the right

    private let shade = CAGradientLayer()

    private func fade() {
        let left = contentOffset.x > 1, right = contentOffset.x + bounds.width < contentSize.width - 1
        guard bounds.width > 40, left || right else {
            layer.mask = nil
            return
        }
        shade.startPoint = CGPoint(x: 0, y: 0.5)
        shade.endPoint = CGPoint(x: 1, y: 0.5)
        let clear = UIColor.black.withAlphaComponent(0).cgColor, full = UIColor.black.cgColor
        shade.colors = [left ? clear : full, full, full, right ? UIColor.black.withAlphaComponent(0.45).cgColor : full]
        shade.locations = [0, NSNumber(value: 18 / Double(bounds.width)), NSNumber(value: 1 - 14 / Double(bounds.width)), 1]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = bounds
        CATransaction.commit()
        if layer.mask == nil { layer.mask = shade }
    }
}

/// A button that is not a key: shows the panel, hides everything.
final class GroundButton: UIButton {
    private let isRound: Bool
    private let disc = UIView()

    init(_ symbol: String, _ name: String, _ identifier: String, isRound: Bool = false, action: @escaping () -> Void) {
        self.isRound = isRound
        super.init(frame: .zero)
        disc.isUserInteractionEnabled = false
        disc.isHidden = !isRound
        insertSubview(disc, at: 0)
        setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: isRound ? 16 : 18, weight: .medium)), for: .normal)
        accessibilityLabel = name
        accessibilityIdentifier = identifier
        addAction(UIAction { _ in
            Feedback.keyPressed()
            action()
        }, for: .touchUpInside)
        showsLargeContentViewer = true
        largeContentTitle = name
        addInteraction(UILargeContentViewerInteraction())
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func paint(_ look: Look) {
        tintColor = look.accent.ui
        disc.backgroundColor = look.key.ui
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size: CGFloat = 36
        disc.frame = CGRect(x: (bounds.width - size) / 2, y: (bounds.height - size) / 2, width: size, height: size)
        disc.layer.cornerRadius = size / 2
        sendSubviewToBack(disc)
    }
}

/// The row above the keyboard. Always the same height, always at the same place.
final class KeyRowView: UIView {
    static let height: CGFloat = 46

    let strip = KeyStrip()
    let panelButton: GroundButton
    let hideButton: GroundButton
    /// Only there while something new lies on the clipboard.
    private let paste = PasteCap(.box, "row.paste")
    var offersPaste = false {
        didSet {
            guard offersPaste != oldValue else { return }
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2) {
                self.setNeedsLayout()
                self.layoutIfNeeded()
            }
        }
    }

    init(onPanel: @escaping () -> Void, onHide: @escaping () -> Void) {
        panelButton = GroundButton("square.grid.2x2", T("More keys, commands, history, themes"), "keys.panel", isRound: true, action: onPanel)
        hideButton = GroundButton("keyboard.chevron.compact.down", T("Hide the keyboard"), "keys.hide", action: onHide)
        super.init(frame: .zero)
        paste.alpha = 0
        paste.gap = UIEdgeInsets(top: 5, left: 2, bottom: 5, right: 2)
        for part in [strip, paste, panelButton, hideButton] { addSubview(part) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: Self.height) }

    func paint(_ look: Look, target: UIResponder?) {
        strip.paint(look, target: target)
        paste.show(look, target: target)
        panelButton.paint(look)
        hideButton.paint(look)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = bounds.inset(by: UIEdgeInsets(top: 0, left: max(safeAreaInsets.left, 4), bottom: 0, right: max(safeAreaInsets.right, 4)))
        let button: CGFloat = 40
        hideButton.frame = CGRect(x: area.maxX - button, y: 0, width: button, height: bounds.height)
        panelButton.frame = CGRect(x: hideButton.frame.minX - button, y: 0, width: button, height: bounds.height)
        let room = panelButton.frame.minX - area.minX - 1
        // On a wide screen the row has that key already.
        let hasPaste = offersPaste && !strip.showsPaste(in: room)
        paste.alpha = hasPaste ? 1 : 0
        paste.frame = CGRect(x: panelButton.frame.minX - button, y: 0, width: button, height: bounds.height)
        strip.frame = CGRect(x: area.minX, y: 0, width: room - (hasPaste ? button : 0), height: bounds.height)
    }

    func show(control: StickyKey, alt: StickyKey) { strip.caps.show(control: control, alt: alt) }
}

extension [KeyCap] {
    @MainActor func show(control: StickyKey, alt: StickyKey) {
        for cap in self {
            if cap.key == .ctrl { cap.face = control.face }
            if cap.key == .alt { cap.face = alt.face }
        }
    }
}

extension StickyKey {
    var face: KeyCap.Face {
        switch self {
        case .off: .plain
        case .once: .once
        case .locked: .locked
        }
    }
}

/// All keys: groups of four, and above them two buttons that scroll away with them.
final class KeyGridView: UIScrollView {
    private let hands: KeyHands
    private var look: Look
    private let arrange: UIButton
    private let password: UIButton
    private var groups: [[UIView]] = []
    private(set) var caps: [KeyCap] = []

    init(look: Look, hands: KeyHands, onArrange: @escaping () -> Void, onPassword: @escaping () -> Void) {
        self.hands = hands
        self.look = look
        func button(_ title: String, _ symbol: String, _ identifier: String, _ action: @escaping () -> Void) -> UIButton {
            var style = UIButton.Configuration.filled()
            style.title = title
            style.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium))
            style.imagePadding = 7
            style.cornerStyle = .fixed
            style.background.cornerRadius = 10
            style.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
            style.titleLineBreakMode = .byTruncatingTail
            style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { old in
                var new = old
                new.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 14, weight: .medium), maximumPointSize: 18)
                return new
            }
            let button = UIButton(configuration: style)
            button.accessibilityIdentifier = identifier
            button.addAction(UIAction { _ in
                Feedback.keyPressed()
                action()
            }, for: .touchUpInside)
            return button
        }
        arrange = button(T("Arrange"), "slider.horizontal.3", "panel.arrange", onArrange)
        password = button(T("Password"), "key.horizontal", "panel.password", onPassword)
        super.init(frame: .zero)
        accessibilityIdentifier = "panel.keys"
        delaysContentTouches = false
        scrollsToTop = false
        showsVerticalScrollIndicator = false
        alwaysBounceVertical = true
        contentInsetAdjustmentBehavior = .never
        groups = KeyPanel.groups.map { group in
            group.map { key in
                guard key != .paste else { return PasteCap(.box, "panel.paste") }
                let cap = KeyCap(key, .box, look: look)
                cap.accessibilityIdentifier = "panel.\(key.rawValue)"
                cap.onPress = hands.press
                caps.append(cap)
                return cap
            }
        }
        addSubview(arrange)
        addSubview(password)
        groups.joined().forEach(addSubview)
        paint(look)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func paint(_ look: Look) {
        self.look = look
        for button in [arrange, password] {
            button.configuration?.baseBackgroundColor = look.key.ui
            button.configuration?.baseForegroundColor = look.text.ui
        }
        for view in groups.joined() {
            (view as? KeyCap)?.look = look
            (view as? PasteCap)?.show(look, target: hands.pasteTarget())
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 100 else { return }
        let isWide = KeyPanel.groupsInARow(width: bounds.width) > 2
        let inARow = CGFloat(KeyPanel.groupsInARow(width: bounds.width))
        let edge: CGFloat = 11, between: CGFloat = 16, space: CGFloat = 6
        // On an iPad the keys would become very wide, there they stay together in the middle.
        let width = min(bounds.width - 2 * edge, 1000)
        let left = (bounds.width - width) / 2
        let group = (width - (inARow - 1) * between) / inARow
        let key = (group - 3 * space) / 4
        let height: CGFloat = bounds.height > 380 ? 42 : 36
        var y: CGFloat = 8

        let half = (width - between) / 2
        arrange.frame = CGRect(x: left, y: y, width: half, height: height)
        password.frame = CGRect(x: left + half + between, y: y, width: half, height: height)
        // After turning the phone the words would stay where the middle was before.
        for button in [arrange, password] { button.setNeedsLayout() }
        y += height + space + (isWide ? 0 : 1)

        // The gaps belong to the keys, so that no tap falls between them.
        let gap = UIEdgeInsets(top: space / 2, left: space / 2, bottom: space / 2, right: space / 2)
        for row in KeyPanel.rows(width: bounds.width).indices {
            for place in 0..<Int(inARow) {
                let number = row * Int(inARow) + place
                guard groups.indices.contains(number) else { continue }
                let x = left + CGFloat(place) * (group + between)
                for (index, view) in groups[number].enumerated() {
                    (view as? KeyCap)?.gap = gap
                    (view as? PasteCap)?.gap = gap
                    view.frame = CGRect(x: x + CGFloat(index) * (key + space), y: y, width: key, height: height).insetBy(dx: -space / 2, dy: -space / 2)
                }
            }
            y += height + space
        }
        let size = CGSize(width: bounds.width, height: y + max(window?.safeAreaInsets.bottom ?? 0, 10) + 6)
        if contentSize != size { contentSize = size }
    }
}

/// All that is left while one reads: the name and the button that brings the keyboard back.
final class ReadingBar: UIView {
    private let title = UILabel()
    let showButton: GroundButton

    init(onShow: @escaping () -> Void) {
        showButton = GroundButton("keyboard", T("Show the keyboard"), "keys.show", action: onShow)
        super.init(frame: .zero)
        title.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .medium), maximumPointSize: 17)
        for part in [title, showButton] { addSubview(part) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var name: String? { didSet { title.text = name } }
    /// Only so high, the home bar of the iPhone lies below.
    static let height: CGFloat = 30

    func paint(_ look: Look) {
        title.textColor = look.quiet.ui
        showButton.paint(look)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let left = max(safeAreaInsets.left, 16), right = max(safeAreaInsets.right, 6)
        showButton.frame = CGRect(x: bounds.width - right - 52, y: 0, width: 52, height: Self.height)
        title.frame = CGRect(x: left, y: 0, width: showButton.frame.minX - left - 8, height: Self.height)
    }

    /// The bar is thin, the finger is not: a little above the line belongs to the button too.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) || showButton.frame.insetBy(dx: -8, dy: -14).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if showButton.frame.insetBy(dx: -8, dy: -14).contains(point) { return showButton }
        return super.hitTest(point, with: event)
    }
}

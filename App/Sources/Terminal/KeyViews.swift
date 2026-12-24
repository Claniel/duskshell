import DuskLogic
import UIKit

/// Keys side by side that can be swiped when there are too many.
final class KeyStrip: UIScrollView {
    private(set) var caps: [KeyCap] = []
    private let small: Bool

    init(small: Bool = false) {
        self.small = small
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        alwaysBounceHorizontal = false
        // The key has to light up at once, and a swipe that begins on a key has to be a swipe.
        delaysContentTouches = false
        scrollsToTop = false
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func show(_ keys: [KeyID], onPress: @escaping (KeyID) -> Void) {
        caps.forEach { $0.removeFromSuperview() }
        caps = keys.map { key in
            let cap = KeyCap(key, small: small)
            cap.onPress = onPress
            addSubview(cap)
            return cap
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let widths = caps.map(\.wantedWidth)
        let all = widths.reduce(0, +)
        // On a wide screen the keys share the room instead of leaving a hole.
        let more = all < bounds.width && !caps.isEmpty ? min((bounds.width - all) / CGFloat(caps.count), 26) : 0
        var x: CGFloat = 0
        for (cap, width) in zip(caps, widths) {
            cap.frame = CGRect(x: x, y: 0, width: width + more, height: bounds.height)
            x += width + more
        }
        let size = CGSize(width: x, height: bounds.height)
        if contentSize != size { contentSize = size }
    }
}

/// A button on the ground that is not a key: shows the mini keyboard, hides everything.
final class GroundButton: UIButton {
    init(_ symbol: String, _ name: String, _ identifier: String, action: @escaping () -> Void) {
        super.init(frame: .zero)
        setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)), for: .normal)
        tintColor = Palette.glow.ui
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

    func change(symbol: String, name: String) {
        setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)), for: .normal)
        accessibilityLabel = name
        largeContentTitle = name
    }
}

/// The row above the keyboard. Always the same height, always at the same place.
final class KeyRowView: UIView {
    static let height: CGFloat = 46

    let strip = KeyStrip()
    let panelButton: GroundButton
    let hideButton: GroundButton

    init(onPanel: @escaping () -> Void, onHide: @escaping () -> Void) {
        panelButton = GroundButton("square.grid.3x2", T("Mini keyboard"), "keys.panel", action: onPanel)
        hideButton = GroundButton("keyboard.chevron.compact.down", T("Hide the keyboard"), "keys.hide", action: onHide)
        super.init(frame: .zero)
        for part in [strip, panelButton, hideButton] { addSubview(part) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: Self.height) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = bounds.inset(by: UIEdgeInsets(top: 0, left: max(safeAreaInsets.left, 4), bottom: 0, right: max(safeAreaInsets.right, 4)))
        let button: CGFloat = 44
        hideButton.frame = CGRect(x: area.maxX - button, y: 0, width: button, height: bounds.height)
        panelButton.frame = CGRect(x: hideButton.frame.minX - button, y: 0, width: button, height: bounds.height)
        strip.frame = CGRect(x: area.minX, y: 0, width: panelButton.frame.minX - area.minX - 2, height: bounds.height)
    }

    func show(control: StickyKey, alt: StickyKey) {
        for cap in strip.caps {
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

/// The mini keyboard. Lower than the one of the iPhone, on the smallest one too.
final class KeyPanelView: UIView {
    private let combinations = KeyPanel.combinations.map { KeyCap($0, explained: true) }
    private let navigation = KeyPanel.navigation.map { KeyCap($0, small: true) }
    private let symbols = KeyStrip(small: true)
    private let functions = KeyStrip(small: true)
    private let backspace = KeyCap(.backspace, small: true)
    private let enter = KeyCap(.enter, small: true)
    private let paste: UIPasteControl

    init(onPress: @escaping (KeyID) -> Void) {
        let look = UIPasteControl.Configuration()
        look.displayMode = .iconOnly
        look.baseBackgroundColor = Palette.key.ui
        look.baseForegroundColor = Palette.glow.ui
        look.cornerStyle = .fixed
        look.cornerRadius = 8
        paste = UIPasteControl(configuration: look)
        super.init(frame: .zero)
        accessibilityIdentifier = "panel"
        for cap in combinations + navigation + [backspace, enter] {
            cap.onPress = onPress
            cap.gap = UIEdgeInsets(top: 3, left: 2.5, bottom: 3, right: 2.5)
            addSubview(cap)
        }
        symbols.show(KeyPanel.symbols, onPress: onPress)
        functions.show(KeyPanel.functions, onPress: onPress)
        for cap in symbols.caps + functions.caps { cap.gap = UIEdgeInsets(top: 3, left: 2.5, bottom: 3, right: 2.5) }
        paste.accessibilityIdentifier = "key.paste"
        for part in [symbols, functions, paste] { addSubview(part) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Who gets what is pasted.
    var pasteTarget: (any UIPasteConfigurationSupporting)? {
        didSet { paste.target = pasteTarget }
    }

    private func rows(_ width: CGFloat) -> Int { width > 560 ? 3 : 5 }

    static func height(width: CGFloat, window: CGFloat) -> CGFloat {
        let row: CGFloat = window < 700 ? 40 : 44
        return CGFloat(width > 560 ? 3 : 5) * row + 4
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let below = 4 + max(safeAreaInsets.bottom - 10, 0)
        let area = bounds.inset(by: UIEdgeInsets(top: 0, left: max(safeAreaInsets.left, 4), bottom: below, right: max(safeAreaInsets.right, 4)))
        let height = area.height / CGFloat(rows(bounds.width))
        func line(_ number: Int) -> CGRect { CGRect(x: area.minX, y: CGFloat(number) * height, width: area.width, height: height) }
        func share(_ views: [UIView], in line: CGRect) {
            let width = line.width / CGFloat(views.count)
            for (number, view) in views.enumerated() {
                view.frame = CGRect(x: line.minX + CGFloat(number) * width, y: line.minY, width: width, height: line.height)
            }
        }
        func split(_ line: CGRect, right: CGFloat) -> (CGRect, CGRect) {
            let parts = line.divided(atDistance: right, from: .maxXEdge)
            return (parts.remainder, parts.slice)
        }

        if rows(bounds.width) == 3 {
            share(combinations, in: line(0))
            let (left, right) = split(line(1), right: line(1).width * 0.52)
            symbols.frame = left
            share(navigation as [UIView] + [paste], in: right)
            let (keys, edge) = split(line(2), right: 150)
            functions.frame = keys
            share([backspace, enter], in: edge)
        } else {
            share(Array(combinations.prefix(5)), in: line(0))
            share(Array(combinations.suffix(5)), in: line(1))
            share(navigation as [UIView] + [paste], in: line(2))
            symbols.frame = line(3)
            let (keys, edge) = split(line(4), right: 116)
            functions.frame = keys
            share([backspace, enter], in: edge)
        }
        paste.frame = paste.frame.insetBy(dx: 2.5, dy: 3)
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
        title.textColor = Palette.heather.ui
        for part in [title, showButton] { addSubview(part) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var name: String? { didSet { title.text = name } }
    /// Only so high, the home bar of the iPhone lies below.
    static let height: CGFloat = 30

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

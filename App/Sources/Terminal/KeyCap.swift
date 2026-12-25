import DuskLogic
import UIKit

/// One key. It answers when the finger goes down and is sent when the finger leaves, so that one can still slide off
/// or swipe the row. Arrows and delete go on while they are held.
final class KeyCap: UIControl {
    enum Face: Equatable { case plain, once, locked }
    /// In the row above the keyboard there are only letters in the accent colour. In the panel each key has a surface.
    enum Style { case letter, box }

    let key: KeyID
    var face: Face = .plain { didSet { if face != oldValue { paint() } } }
    var look: Look { didSet { if look != oldValue { paint() } } }
    var onPress: ((KeyID) -> Void)?

    private let style: Style
    private let cap = UIView()
    private let name = UILabel()
    private let bar = UIView()
    private var repeating: Task<Void, Never>?
    private var hasRepeated = false

    init(_ key: KeyID, _ style: Style, look: Look) {
        self.key = key
        self.style = style
        self.look = look
        super.init(frame: .zero)

        cap.isUserInteractionEnabled = false
        cap.layer.cornerRadius = style == .box ? 9 : 10
        cap.layer.cornerCurve = .continuous
        addSubview(cap)

        name.text = key.label
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.6
        name.font = Mono.font(Mono.regular, Self.letterSize(key, style))
        if let symbol = key.symbol {
            let look = UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            if let image = UIImage(systemName: symbol, withConfiguration: look)?.withRenderingMode(.alwaysTemplate) {
                name.attributedText = NSAttributedString(attachment: NSTextAttachment(image: image))
            }
        }
        cap.addSubview(name)
        bar.layer.cornerRadius = 1
        bar.isHidden = true
        cap.addSubview(bar)

        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityIdentifier = "key.\(key.rawValue)"
        accessibilityLabel = key.spoken
        paint()

        addTarget(self, action: #selector(down), for: .touchDown)
        addTarget(self, action: #selector(up), for: .touchUpInside)
        addTarget(self, action: #selector(away), for: [.touchUpOutside, .touchCancel, .touchDragExit])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// How much smaller it is drawn than it can be hit.
    var gap = UIEdgeInsets(top: 6, left: 1, bottom: 6, right: 1) { didSet { setNeedsLayout() } }

    /// In the row. So narrow that everything up to ^C can be seen on a phone in one hand; what is left over is shared.
    var wantedWidth: CGFloat { max(name.intrinsicContentSize.width + 8, 24.5) + gap.left + gap.right }

    private static func letterSize(_ key: KeyID, _ style: Style) -> CGFloat {
        let count = key.label.count
        switch style {
        case .letter: return count == 1 ? 16.5 : 14
        case .box: return count == 1 ? 15.5 : count == 2 ? 14 : 12.5
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cap.frame = bounds.inset(by: gap)
        let size = cap.bounds.size
        name.frame = CGRect(x: 1, y: 0, width: size.width - 2, height: size.height)
        bar.frame = CGRect(x: size.width / 2 - 7, y: size.height - 5.5, width: 14, height: 2)
    }

    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { paint() } } }

    private func paint() {
        let plain: UIColor = style == .box ? look.key.ui : .clear
        cap.layer.borderWidth = 0
        switch face {
        case .plain:
            cap.backgroundColor = isHighlighted ? look.pressed.ui : plain
            name.textColor = (style == .box ? look.text : look.accent).ui
        case .once:
            cap.backgroundColor = isHighlighted ? look.pressed.ui : look.key.ui
            name.textColor = look.accent.ui
            cap.layer.borderWidth = 2
            cap.layer.borderColor = look.accent.ui.cgColor
        case .locked:
            cap.backgroundColor = look.accent.ui
            name.textColor = look.onAccent.ui
        }
        bar.backgroundColor = look.onAccent.ui
        bar.isHidden = face != .locked
        if key == .ctrl || key == .alt {
            accessibilityValue = face == .plain ? T("off") : face == .once ? T("on for the next key") : T("stays on")
        }
    }

    @objc private func down() {
        Feedback.keyPressed()
        guard key.repeats else { return }
        hasRepeated = false
        repeating = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(380))
            while !Task.isCancelled {
                guard let self else { return }
                self.hasRepeated = true
                self.onPress?(self.key)
                try? await Task.sleep(for: .milliseconds(55))
            }
        }
    }

    @objc private func up() {
        let alreadySent = hasRepeated
        away()
        if !alreadySent { onPress?(key) }
    }

    @objc private func away() {
        repeating?.cancel()
        repeating = nil
        hasRepeated = false
    }

    override func accessibilityActivate() -> Bool {
        onPress?(key)
        return true
    }
}

/// The key that pastes. iOS makes it itself, then nobody is asked each time whether pasting is allowed.
final class PasteCap: UIView {
    private var control: UIPasteControl?
    private let style: KeyCap.Style
    private let identifier: String
    private weak var target: UIResponder?
    private var look: Look?

    init(_ style: KeyCap.Style, _ identifier: String) {
        self.style = style
        self.identifier = identifier
        super.init(frame: .zero)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Its colours cannot be changed afterwards, so another theme needs another one.
    func show(_ look: Look, target: UIResponder?) {
        guard look != self.look || target !== self.target else { return }
        self.look = look
        self.target = target
        control?.removeFromSuperview()
        let options = UIPasteControl.Configuration()
        options.displayMode = .iconOnly
        options.baseBackgroundColor = (style == .box ? look.key : look.ground).ui
        options.baseForegroundColor = (style == .box ? look.text : look.accent).ui
        options.cornerStyle = .fixed
        options.cornerRadius = 9
        let new = UIPasteControl(configuration: options)
        new.target = target
        new.accessibilityIdentifier = identifier
        // With very big letters its sign would not fit, and iOS then draws an empty square.
        new.maximumContentSizeCategory = .large
        addSubview(new)
        control = new
        setNeedsLayout()
    }

    var gap = UIEdgeInsets(top: 6, left: 1.5, bottom: 6, right: 1.5) { didSet { setNeedsLayout() } }
    static let width: CGFloat = 46
    private static let least = CGSize(width: 38, height: 34)
    /// Before iOS 26 its sign is half as big again as those of the other keys.
    private static let ownScale: CGFloat = if #available(iOS 26, *) { 1 } else { 0.68 }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let control else { return }
        // The same empty square comes when the key is too small. So it stays big enough and is only drawn smaller.
        let room = bounds.inset(by: gap)
        let scale = min(Self.ownScale, room.width / Self.least.width, room.height / Self.least.height)
        guard scale > 0 else { return }
        control.transform = .identity
        control.bounds.size = CGSize(width: room.width / scale, height: room.height / scale)
        control.center = CGPoint(x: room.midX, y: room.midY)
        control.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
}

extension KeyID {
    /// Drawn instead of the label, where the font has no good sign.
    var symbol: String? {
        switch self {
        case .backspace: "delete.left"
        case .enter: "return"
        default: nil
        }
    }

    /// What a combination does. VoiceOver says it, and it stands in the help.
    var word: String {
        switch self {
        case .controlC: T("stop")
        case .controlD: T("log out")
        case .controlZ: T("pause")
        case .controlR: T("search")
        case .controlL: T("clear")
        case .controlA: T("start")
        case .controlE: T("end")
        case .controlW: T("cut word")
        case .controlU: T("cut line")
        case .controlK: T("cut rest")
        case .controlS: T("save, or stand still")
        case .controlX: T("leave nano")
        case .controlG: T("give up")
        case .controlN: T("next one")
        case .controlP: T("the one before")
        case .controlO: T("save in nano")
        case .controlB: T("one letter back, or the key of tmux")
        case .controlF: T("one letter on")
        case .controlY: T("put back what was cut")
        case .controlV: T("a page down")
        default: ""
        }
    }

    /// What VoiceOver says.
    var spoken: String {
        switch self {
        case .esc: return "Escape"
        case .tab: return "Tab"
        case .ctrl: return "Control"
        case .alt: return "Alt"
        case .up: return T("Arrow up")
        case .down: return T("Arrow down")
        case .left: return T("Arrow left")
        case .right: return T("Arrow right")
        case .backTab: return "Shift Tab"
        case .home: return "Home"
        case .end: return "End"
        case .pageUp: return "Page Up"
        case .pageDown: return "Page Down"
        case .insert: return "Insert"
        case .delete: return "Delete"
        case .backspace: return T("Delete backwards")
        case .enter: return T("Return")
        case .paste: return T("Paste")
        default:
            if case .control(let letter) = kind { return "Control \(letter.uppercased()), \(word)" }
            return label
        }
    }
}

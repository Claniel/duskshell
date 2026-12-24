import DuskLogic
import UIKit

/// One key. It answers when the finger goes down and is sent when the finger leaves, so that one can still slide off
/// or swipe the row. Arrows and delete go on while they are held.
final class KeyCap: UIControl {
    enum Face: Equatable { case plain, once, locked }

    let key: KeyID
    var face: Face = .plain { didSet { if face != oldValue { paint() } } }
    var onPress: ((KeyID) -> Void)?

    private let cap = UIView()
    private let name = UILabel()
    private let word = UILabel()
    private let bar = UIView()
    private var repeating: Task<Void, Never>?
    private var hasRepeated = false

    /// `explained`: with a word below that says what the key does.
    init(_ key: KeyID, explained: Bool = false, small: Bool = false) {
        self.key = key
        super.init(frame: .zero)

        cap.isUserInteractionEnabled = false
        cap.layer.cornerRadius = 8
        cap.layer.cornerCurve = .continuous
        addSubview(cap)

        name.text = key.label
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.7
        name.font = Mono.font(Mono.regular, Self.letterSize(key, small: small || explained))
        if let symbol = key.symbol {
            let look = UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            if let image = UIImage(systemName: symbol, withConfiguration: look) {
                name.attributedText = NSAttributedString(attachment: NSTextAttachment(image: image))
            }
        }
        cap.addSubview(name)

        if explained {
            word.text = key.word
            word.textAlignment = .center
            word.font = .systemFont(ofSize: 11, weight: .medium)
            word.adjustsFontSizeToFitWidth = true
            word.minimumScaleFactor = 0.8
            cap.addSubview(word)
        }
        bar.backgroundColor = Palette.ground.ui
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

    /// Drawn smaller than it can be hit.
    var gap = UIEdgeInsets(top: 5, left: 2.5, bottom: 5, right: 2.5) { didSet { setNeedsLayout() } }

    var wantedWidth: CGFloat {
        let text = name.intrinsicContentSize.width
        return max(key.label.count > 1 ? text + 14 : 34, 34) + gap.left + gap.right
    }

    private static func letterSize(_ key: KeyID, small: Bool) -> CGFloat {
        switch key.label.count {
        case 1: small ? 16 : 17
        case 2: 14
        default: small ? 12.5 : 13.5
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cap.frame = bounds.inset(by: gap)
        let size = cap.bounds.size
        if word.superview != nil {
            let all = name.font.lineHeight + word.font.lineHeight - 1
            let top = max(0, (size.height - all) / 2)
            name.frame = CGRect(x: 2, y: top, width: size.width - 4, height: name.font.lineHeight)
            word.frame = CGRect(x: 2, y: name.frame.maxY - 1, width: size.width - 4, height: word.font.lineHeight)
        } else {
            name.frame = CGRect(x: 2, y: 0, width: size.width - 4, height: size.height)
        }
        bar.frame = CGRect(x: size.width / 2 - 7, y: size.height - 6, width: 14, height: 2)
    }

    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { paint() } } }

    private func paint() {
        switch face {
        case .plain:
            cap.backgroundColor = (isHighlighted ? Palette.pressed : Palette.key).ui
            name.textColor = Palette.moon.ui
            cap.layer.borderWidth = 0
        case .once:
            cap.backgroundColor = Palette.key.ui
            name.textColor = Palette.glow.ui
            cap.layer.borderWidth = 2
            cap.layer.borderColor = Palette.glow.ui.cgColor
        case .locked:
            cap.backgroundColor = Palette.glow.ui
            name.textColor = Palette.ground.ui
            cap.layer.borderWidth = 0
        }
        word.textColor = isHighlighted ? Palette.moon.ui : Palette.heather.ui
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

extension KeyID {
    /// Drawn instead of the label, where the font has no good sign.
    var symbol: String? {
        switch self {
        case .backspace: "delete.left"
        case .enter: "return"
        default: nil
        }
    }

    /// The word on the mini keyboard. Short, it has to fit on a fifth of the smallest iPhone.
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
        default:
            if case .control(let letter) = kind { return "Control \(letter.uppercased()), \(word)" }
            return label
        }
    }
}

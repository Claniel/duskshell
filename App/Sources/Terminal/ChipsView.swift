import DuskLogic
import UIKit

/// The suggestions, at most three, in one row directly above the keys. It lies over the lower edge of the text and never
/// changes its size: the server is told nothing.
final class ChipsView: UIView {
    var onTake: ((Suggestion) -> Void)?
    private var chips: [Chip] = []
    private var shown: [Suggestion] = []
    private var look: Look?

    init() {
        super.init(frame: .zero)
        isHidden = true
        accessibilityIdentifier = "chips"
        chips = (0..<Suggestions.most).map { _ in
            let chip = Chip()
            chip.addAction(UIAction { [weak self, weak chip] _ in
                guard let suggestion = chip?.suggestion else { return }
                Feedback.keyPressed()
                self?.onTake?(suggestion)
            }, for: .touchUpInside)
            addSubview(chip)
            return chip
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// `isSolid`: there may be text behind it, for example the last line of tmux.
    func show(_ suggestions: [Suggestion], look: Look, isSolid: Bool) {
        backgroundColor = isSolid ? look.ground.ui : .clear
        guard suggestions != shown || look != self.look else { return }
        (shown, self.look) = (suggestions, look)
        for (index, chip) in chips.enumerated() {
            chip.isHidden = index >= suggestions.count
            if index < suggestions.count { chip.show(suggestions[index], look: look) }
        }
        isHidden = suggestions.isEmpty
        setNeedsLayout()
        layoutIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap = 7.0, edge = 6.0
        let widths = ChipRoom.widths(chips.prefix(shown.count).map { Double($0.wantedWidth) }, room: Double(bounds.width) - 2 * edge, gap: gap)
        var x = edge
        for (chip, width) in zip(chips, widths) {
            chip.frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
            x += width + gap
        }
    }

    /// Between them the finger reaches the text. A little above them it still means them.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        !isHidden && chips.contains { !$0.isHidden && $0.frame.insetBy(dx: -3, dy: -5).contains(point) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, isUserInteractionEnabled else { return nil }
        return chips.first { !$0.isHidden && $0.frame.insetBy(dx: -3, dy: -5).contains(point) }
    }
}

/// What stands on the prompt already is quiet, what the tap adds has the colour of everything that can be pressed.
private final class Chip: UIControl {
    private(set) var suggestion: Suggestion?
    private let body = UIView()
    private let name = UILabel()
    private var look: Look?
    private static let font = Mono.font(Mono.regular, 13)

    init() {
        super.init(frame: .zero)
        body.isUserInteractionEnabled = false
        body.layer.cornerCurve = .continuous
        name.lineBreakMode = .byTruncatingTail
        name.textAlignment = .center
        body.addSubview(name)
        addSubview(body)
        isAccessibilityElement = true
        accessibilityTraits = [.button, .keyboardKey]
        accessibilityHint = T("Types the rest of the command. It does not run it.")
        showsLargeContentViewer = true
        addInteraction(UILargeContentViewerInteraction())
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ suggestion: Suggestion, look: Look) {
        (self.suggestion, self.look) = (suggestion, look)
        let text = NSMutableAttributedString(string: suggestion.label, attributes: [.font: Self.font, .foregroundColor: look.accent.ui])
        let typed = String(suggestion.label.prefix(suggestion.typed))
        text.addAttribute(.foregroundColor, value: look.quiet.ui, range: NSRange(typed.startIndex..., in: typed))
        name.attributedText = text
        name.lineBreakMode = .byTruncatingTail
        accessibilityLabel = T("Suggestion: %@", suggestion.line)
        accessibilityIdentifier = "chip.\(suggestion.line)"
        largeContentTitle = suggestion.line
        paint()
        setNeedsLayout()
    }

    var wantedWidth: CGFloat { max((name.attributedText?.size().width ?? 0).rounded(.up) + 26, 46) }

    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { paint() } } }

    private func paint() {
        guard let look else { return }
        body.backgroundColor = isHighlighted ? look.pressed.ui : look.key.ui
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = min(bounds.height - 3, 30)
        body.frame = CGRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
        body.layer.cornerRadius = height / 2
        name.frame = body.bounds.insetBy(dx: min(12, bounds.width / 5), dy: 0)
    }
}

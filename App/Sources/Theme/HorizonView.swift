import DuskLogic
import SwiftUI
import UIKit

/// The line of last light above what one presses.
///
/// The light stands under the cursor of the terminal. While a connection is being made it wanders, without one it is
/// out. The view reaches up over the text by `reach` points, but takes no touches.
final class HorizonView: UIView {
    enum Light: Equatable { case out, wandering, on }

    static let line: CGFloat = 1.5
    static let reach: CGFloat = 26

    var light: Light = .out { didSet { if light != oldValue { show() } } }
    /// Outside of the terminal there is no cursor, there the light rests in the middle.
    var rests = false
    /// The column of the cursor, in points.
    var position: CGFloat = 0 { didSet { if abs(position - oldValue) > 0.5 { place(animated: true) } } }
    var look = Look(.dusk) { didSet { if look != oldValue { paint() } } }

    private let ground = CALayer()
    private let beam = CAGradientLayer()
    private let halo = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = true
        beam.startPoint = CGPoint(x: 0, y: 0.5)
        beam.endPoint = CGPoint(x: 1, y: 0.5)
        beam.locations = [0, 0.24, 0.42, 0.5, 0.58, 0.76, 1]

        halo.type = .radial
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint = CGPoint(x: 1, y: 1)
        halo.locations = [0, 0.5, 1]

        for part in [halo, ground, beam] { layer.addSublayer(part) }
        beam.opacity = 0
        halo.opacity = 0
        paint()
        NotificationCenter.default.addObserver(
            self, selector: #selector(motionChanged), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func paint() {
        let rim = look.light[0].ui, glow = look.light[1].ui, heart = look.light[2].ui
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.backgroundColor = look.line.ui.cgColor
        beam.colors = [rim.withAlphaComponent(0), rim, glow, heart, glow, rim, rim.withAlphaComponent(0)].map(\.cgColor)
        halo.colors = [0.16, 0.05, 0].map { glow.withAlphaComponent($0).cgColor }
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        place(animated: false)
        show()
    }

    /// The app stops animations when it goes to the background.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { show() }
    }

    @objc private func motionChanged() {
        place(animated: false)
        show()
    }

    private var middle: CGFloat {
        if rests || UIAccessibility.isReduceMotionEnabled || light == .wandering { return bounds.midX }
        return min(max(position, 0), bounds.width)
    }

    private func place(animated: Bool) {
        let width = max(220, bounds.width * 0.7)
        let y = bounds.height - Self.line
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.22)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        CATransaction.setDisableActions(!animated || UIAccessibility.isReduceMotionEnabled)
        ground.frame = CGRect(x: 0, y: y, width: bounds.width, height: Self.line)
        beam.bounds = CGRect(x: 0, y: 0, width: width, height: Self.line)
        beam.position = CGPoint(x: middle, y: y + Self.line / 2)
        halo.bounds = CGRect(x: 0, y: 0, width: width * 0.8, height: Self.reach * 2)
        halo.position = CGPoint(x: middle, y: y)
        CATransaction.commit()
    }

    private func show() {
        beam.removeAnimation(forKey: "wander")
        halo.removeAnimation(forKey: "wander")
        // At once: on the cover the app is not in front, and an animation would stand still in its beginning.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        beam.opacity = light == .out ? 0 : 1
        halo.opacity = light == .out ? 0 : 1
        CATransaction.commit()
        place(animated: true)
        guard light == .wandering, !UIAccessibility.isReduceMotionEnabled, bounds.width > 0 else { return }
        for part in [beam, halo] {
            let wander = CABasicAnimation(keyPath: "position.x")
            wander.fromValue = bounds.width * 0.15
            wander.toValue = bounds.width * 0.85
            wander.duration = 1.4
            wander.autoreverses = true
            wander.repeatCount = .infinity
            wander.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            part.add(wander, forKey: "wander")
        }
    }
}

/// The same line for the screens outside of the terminal. There the light rests in the middle.
struct Horizon: UIViewRepresentable {
    func makeUIView(context: Context) -> HorizonView {
        let view = HorizonView()
        view.rests = true
        view.light = .on
        return view
    }

    func updateUIView(_ view: HorizonView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HorizonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: HorizonView.reach)
    }
}

import UIKit

/// The light tap in the hand.
@MainActor
enum Feedback {
    private static let key = UIImpactFeedbackGenerator(style: .light)
    private static let mark = UISelectionFeedbackGenerator()

    static func keyPressed() {
        guard AppSettings.shared.vibration else { return }
        key.impactOccurred(intensity: 0.7)
    }

    static func doubleTapped() {
        guard AppSettings.shared.vibration else { return }
        key.impactOccurred(intensity: 1)
    }

    static func marked() {
        guard AppSettings.shared.vibration else { return }
        mark.selectionChanged()
    }
}

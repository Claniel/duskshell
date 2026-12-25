import DuskLogic
import UIKit

/// One end of the marked text: a thin stem as high as the row with a round head. The finger may miss it by a good deal.
final class MarkHandle: UIView {
    let side: Marking.Handle
    /// Takes hold at once, not only after ten points like a swipe. Otherwise the end would lag behind the finger.
    let grab = UILongPressGestureRecognizer()
    /// The middle of the outermost marked letter.
    private(set) var anchor = CGPoint.zero
    /// Between the finger and the anchor, so that the end does not jump under the finger.
    var grip = CGSize.zero

    var tone: UIColor? {
        didSet {
            stem.backgroundColor = tone
            head.backgroundColor = tone
        }
    }

    private let stem = UIView()
    private let head = UIView()

    init(_ side: Marking.Handle) {
        self.side = side
        super.init(frame: CGRect(x: 0, y: 0, width: 48, height: 60))
        for part in [stem, head] {
            part.isUserInteractionEnabled = false
            addSubview(part)
        }
        head.layer.cornerRadius = 7
        grab.minimumPressDuration = 0
        grab.allowableMovement = .greatestFiniteMagnitude
        addGestureRecognizer(grab)
        isAccessibilityElement = true
        accessibilityIdentifier = side == .first ? "mark.first" : "mark.last"
        accessibilityLabel = side == .first ? T("Start of the marked text") : T("End of the marked text")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// `corner`: the upper end of the edge of the marked text. `visible`: what can be seen of the terminal.
    func place(at corner: CGPoint, cell: CGSize, inside visible: CGRect) {
        let row = CGRect(x: corner.x, y: corner.y, width: 0, height: cell.height)
        isHidden = row.maxY < visible.minY || row.minY > visible.maxY
        anchor = CGPoint(x: corner.x + (side == .first ? cell.width : -cell.width) / 2, y: row.midY)
        // Above the first row and below the last one, but never outside of the picture.
        let wanted = side == .first ? row.minY - 5 : row.maxY + 5
        let headY = min(max(wanted, visible.minY + 7), visible.maxY - 7)

        let top = min(row.minY, headY - 7) - 14, bottom = max(row.maxY, headY + 7) + 14
        let x = min(max(corner.x, visible.minX + 1), visible.maxX - 1)
        frame = CGRect(x: x - 24, y: top, width: 48, height: bottom - top)
        stem.frame = CGRect(x: 23, y: min(row.minY, headY) - top, width: 2, height: max(row.maxY, headY) - min(row.minY, headY))
        head.frame = CGRect(x: 17, y: headY - 7 - top, width: 14, height: 14)
    }
}

import DuskLogic
import SwiftUI

/// Our own sign for a server: a cursor that goes down behind the horizon, on a tile in one colour of the evening.
/// While the server is being connected a light runs around the tile.
struct ServerTile: View {
    let tone: Color
    var isConnecting = false
    /// The practice server is only drawn as an outline: it is not a real one.
    var isOutline = false

    static let size: CGFloat = 42

    var body: some View {
        SettingSun()
            .fill(isOutline ? tone : .night)
            .frame(width: Self.size, height: Self.size)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                if isOutline { shape.strokeBorder(tone.opacity(0.55), lineWidth: 1.5) } else { shape.fill(tone) }
            }
            .padding(5)
            .overlay { if isConnecting { RunningLight() } }
            .accessibilityHidden(true)
    }

    static func tone(_ server: SavedServer) -> Color {
        let tiles = Palette.tiles
        return tiles[(server.tile ?? 0) % tiles.count].color
    }
}

/// The picture of the app, made of a few strokes: the cursor stands on the horizon, its light lies on the water.
/// Drawn on a field of 42 points.
private struct SettingSun: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 42
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * unit, y: rect.minY + y * unit, width: width * unit, height: height * unit)
        }
        var path = Path()
        func bar(_ y: CGFloat, _ width: CGFloat) {
            path.addRoundedRect(in: box(21 - width / 2, y, width, 2.2), cornerSize: CGSize(width: 1.1 * unit, height: 1.1 * unit))
        }
        path.addPath(UnevenRoundedRectangle(topLeadingRadius: 2.6 * unit, topTrailingRadius: 2.6 * unit).path(in: box(15.5, 8.5, 11, 16.6)))
        // From edge to edge, as a horizon is.
        path.addRect(box(0, 25, 42, 1.8))
        bar(29.6, 11)
        bar(33.8, 6)
        return path
    }
}

/// A short light that runs around the tile. With "Reduce motion" the ring stands still.
private struct RunningLight: View {
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var runs = false

    private static let side = ServerTile.size + 10
    private static let corner: CGFloat = 16
    /// Once around.
    private static let way = 4 * (side - 2.5 - 2 * corner) + 2 * .pi * corner

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner, style: .circular).inset(by: 1.25)
        ZStack {
            shape.stroke(Color.line, lineWidth: 2.5)
            shape.stroke(
                Color.glow,
                style: StrokeStyle(
                    lineWidth: 2.5, lineCap: .round, dash: [Self.way * 0.3, Self.way * 0.7], dashPhase: runs ? -Self.way : 0))
        }
        .onAppear {
            guard !isStill else { return }
            withAnimation(.linear(duration: 1.15).repeatForever(autoreverses: false)) { runs = true }
        }
    }
}

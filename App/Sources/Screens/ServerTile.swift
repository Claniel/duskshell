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

/// The cursor above the line, both as one shape. Drawn on a field of 42 points.
private struct SettingSun: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 42
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * unit, y: rect.minY + y * unit, width: width * unit, height: height * unit)
        }
        var path = Path()
        path.addPath(UnevenRoundedRectangle(topLeadingRadius: 3 * unit, topTrailingRadius: 3 * unit).path(in: box(15, 12, 12, 13.5)))
        path.addRoundedRect(in: box(9, 28, 24, 2.8), cornerSize: CGSize(width: 1.4 * unit, height: 1.4 * unit))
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

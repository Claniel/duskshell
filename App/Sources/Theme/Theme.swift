import DuskLogic
import SwiftUI
import UIKit

extension Tone {
    var ui: UIColor {
        UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    var color: Color { Color(uiColor: ui) }
}

extension Color {
    static let sky = Palette.sky.color
    static let lift = Palette.lift.color
    static let ground = Palette.ground.color
    static let keyCap = Palette.key.color
    static let unlit = Palette.pressed.color
    static let moon = Palette.moon.color
    static let mist = Palette.mist.color
    static let hint = Palette.hint.color
    static let heather = Palette.heather.color
    static let glow = Palette.glow.color
    static let rose = Palette.rose.color
    static let venus = Palette.venus.color
    static let warning = Palette.warning.color
}

enum Mono {
    static let regular = "JetBrainsMonoNL-Regular"
    static let bold = "JetBrainsMonoNL-Bold"
    static let italic = "JetBrainsMonoNL-Italic"
    static let boldItalic = "JetBrainsMonoNL-BoldItalic"

    static func font(_ name: String, _ size: CGFloat) -> UIFont {
        UIFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

extension Font {
    /// The title of a screen: wide and low, like a landscape.
    static let landscape = Font.system(.largeTitle, design: .default, weight: .semibold).width(.expanded)

    /// What a machine reads. Grows with the size that is set on the phone.
    static func machine(_ style: Font.TextStyle = .footnote) -> Font {
        let size: CGFloat = switch style {
        case .body, .headline: 16
        case .callout, .subheadline: 15
        case .caption, .caption2: 12
        default: 13
        }
        return .custom(Mono.regular, size: size, relativeTo: style)
    }
}

/// The big button at the end of a form.
struct GlowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Color.ground : Color.mist)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isEnabled ? Color.glow : Color.lift, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// A quieter button next to the big one.
struct PlainButtonStyle: ButtonStyle {
    var tint = Color.glow

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(tint)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(tint.opacity(configuration.isPressed ? 0.2 : 0.001), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
    }
}

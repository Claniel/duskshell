import DuskLogic
import SwiftUI
import UIKit

extension Tone {
    var ui: UIColor {
        UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    var color: Color { Color(uiColor: ui) }
}

/// The colours of the app itself. Around the terminal they come from its theme, see `Look`.
extension Color {
    static let night = Palette.night.color
    static let card = Palette.card.color
    static let keyCap = Palette.key.color
    static let pressed = Palette.pressed.color
    static let line = Palette.line.color
    static let moon = Palette.moon.color
    static let mist = Palette.mist.color
    static let hint = Palette.hint.color
    static let glow = Palette.glow.color
    static let rose = Palette.rose.color
    static let venus = Palette.venus.color
    static let warning = Palette.warning.color
    /// The ground of the button that deletes, white letters stand on it.
    static let deleting = Color(red: 0.62, green: 0.2, blue: 0.24)
}

extension EnvironmentValues {
    /// What the terminal wears. In the lists and forms it is always the evening of the app.
    @Entry var look = Look(.dusk)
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

extension Animation {
    /// Everything that moves in this app moves like this, or not at all.
    @MainActor static var quiet: Animation? {
        UIAccessibility.isReduceMotionEnabled ? nil : .spring(duration: 0.32, bounce: 0.12)
    }
}

/// The big button at the end of a form.
struct GlowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Color.night : Color.mist)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isEnabled ? Color.glow : Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            .background(tint.opacity(configuration.isPressed ? 0.2 : 0.001), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// A surface that gives way a little under the finger.
struct PressedStyle: ButtonStyle {
    var ground: Color
    var pressed: Color
    var corner: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var isStill

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? pressed : ground, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .scaleEffect(configuration.isPressed && !isStill ? 0.975 : 1)
            .animation(isStill ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// The round buttons at the top of a list.
struct RoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.glow)
            .frame(width: 44, height: 44)
            .background(configuration.isPressed ? Color.pressed : Color.card, in: Circle())
            .contentShape(Circle())
    }
}

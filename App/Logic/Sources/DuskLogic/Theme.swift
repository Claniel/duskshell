/// What the terminal wears. The colours stand here exactly as their authors have published them; what is too faint to be
/// read is lifted when it is drawn, see `look` and `TerminalView.minimumContrastRatio`.
public struct Theme: Sendable, Equatable, Identifiable {
    /// Whose work it is.
    public enum Source: String, Sendable, CaseIterable {
        case own
        case tokyonight, catppuccin, rosepine, everforest, kanagawa, flexoki, ayu, nightowl, solarized, gruvbox, nord, dracula
    }

    public let id: String
    public let name: String
    public let isDark: Bool
    public let source: Source
    public let ground: Tone
    public let text: Tone
    public let cursor: Tone
    /// The ground of marked text.
    public let marked: Tone
    public let accent: Tone
    public let ansi: [Tone]

    init(
        _ id: String, _ name: String, isDark: Bool, from source: Source, ground: UInt32, text: UInt32, cursor: UInt32,
        marked: UInt32, accent: UInt32, ansi: [UInt32]
    ) {
        self.id = id
        self.name = name
        self.isDark = isDark
        self.source = source
        self.ground = Tone(ground)
        self.text = Tone(text)
        self.cursor = Tone(cursor)
        self.marked = Tone(marked)
        self.accent = Tone(accent)
        self.ansi = ansi.map(Tone.init)
    }

    private init(dusk: Void) {
        id = "dusk"
        name = "Dusk"
        isDark = true
        source = .own
        ground = Palette.night
        text = Palette.moon
        cursor = Palette.glow
        marked = Palette.marked
        accent = Palette.glow
        ansi = Palette.ansi
    }

    /// The one with which the app begins.
    public static let dusk = Theme(dusk: ())

    /// Unknown names, for example from a newer version, give the first one.
    public static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? dusk }

    /// The letter under a full cursor.
    public var letterOnCursor: Tone { ground.readable(on: [cursor]) }
    public var textOnMarked: Tone { text.readable(on: [marked]) }
}

/// The colours for everything around the text: key row, panel, pills. They come from the theme, so that nothing looks
/// glued on.
public struct Look: Sendable, Equatable {
    public let isDark: Bool
    public let ground: Tone
    /// The bar with the tabs, a field, a row.
    public let raised: Tone
    public let key: Tone
    /// Under the finger, and what is chosen.
    public let pressed: Tone
    public let line: Tone
    public let text: Tone
    public let quiet: Tone
    public let accent: Tone
    /// Letters on a surface that is filled with the accent.
    public let onAccent: Tone
    public let warning: Tone
    /// The last light, from its rim to its heart.
    public let light: [Tone]

    public var grounds: [Tone] { [ground, raised, key, pressed] }

    public init(_ theme: Theme) {
        isDark = theme.isDark
        ground = theme.ground
        guard theme.id != Theme.dusk.id else {
            raised = Palette.card
            key = Palette.key
            pressed = Palette.pressed
            line = Palette.line
            text = Palette.moon
            quiet = Palette.mist
            accent = Palette.glow
            onAccent = Palette.night
            warning = Palette.warning
            light = [Palette.rose, Palette.glow, Tone(0xFFF2DE)]
            return
        }
        let ground = theme.ground
        // The published colour of the text can be faint. What the surfaces are mixed with is strong in every theme.
        let ink = theme.text.readable(on: [ground], atLeast: 7)
        raised = ground.mixed(with: ink, theme.isDark ? 0.06 : 0.05)
        key = ground.mixed(with: ink, theme.isDark ? 0.09 : 0.075)
        pressed = ground.mixed(with: ink, theme.isDark ? 0.19 : 0.15)
        line = ground.mixed(with: ink, 0.16)
        let grounds = [ground, raised, key, pressed]
        text = theme.text.readable(on: grounds)
        quiet = theme.text.mixed(with: ground, 0.3).readable(on: grounds)
        accent = theme.accent.readable(on: grounds)
        onAccent = ground.readable(on: [accent])
        warning = theme.ansi[1].readable(on: grounds)
        light = [
            theme.accent.mixed(with: ground, 0.35), theme.accent,
            theme.isDark ? theme.accent.mixed(with: Tone(0xFFFFFF), 0.65) : theme.accent.mixed(with: ink, 0.15),
        ]
    }

    /// Every pair that is drawn. The test insists on 4.5 for each, in each theme.
    public var textOnGround: [(name: String, text: Tone, ground: Tone)] {
        var pairs: [(name: String, text: Tone, ground: Tone)] = [("letters on accent", onAccent, accent)]
        for (place, ground) in zip(["ground", "raised", "key", "pressed"], grounds) {
            for (name, tone) in [("text", text), ("quiet", quiet), ("accent", accent), ("warning", warning)] {
                pairs.append(("\(name) on \(place)", tone, ground))
            }
        }
        return pairs
    }
}

extension Theme {
    public var look: Look { Look(self) }
}

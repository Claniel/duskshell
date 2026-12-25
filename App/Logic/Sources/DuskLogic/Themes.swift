/// All themes, in the order in which they are shown. THEMES.md says where each one comes from and under which licence.
extension Theme {
    public static let all: [Theme] = [
        dusk,
        Theme(
            "daylight", "Daylight", isDark: false, from: .own,
            ground: 0xF7F3EA, text: 0x232C47, cursor: 0xB4491F, marked: 0xCBD6EC, accent: 0xB4491F,
            ansi: [
                0x232C47, 0xB0303A, 0x35713A, 0x86600F, 0x2B5CA8, 0x8A3F95, 0x1B6F78, 0x646B81,
                0x5D6680, 0xC23B45, 0x387A3D, 0x8A620E, 0x3568BA, 0x9A4AA5, 0x1E757F, 0x3A4460,
            ]),
        Theme(
            "tokyoNight", "Tokyo Night", isDark: true, from: .tokyonight,
            ground: 0x1A1B26, text: 0xC0CAF5, cursor: 0xC0CAF5, marked: 0x283457, accent: 0x7AA2F7,
            ansi: [
                0x15161E, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6,
                0x414868, 0xFF899D, 0x9FE044, 0xFABA4A, 0x8DB0FF, 0xC7A9FF, 0xA4DAFF, 0xC0CAF5,
            ]),
        Theme(
            "tokyoDay", "Tokyo Day", isDark: false, from: .tokyonight,
            ground: 0xE1E2E7, text: 0x3760BF, cursor: 0x3760BF, marked: 0xB7C1E3, accent: 0x2E7DE9,
            ansi: [
                0xB4B5B9, 0xF52A65, 0x587539, 0x8C6C3E, 0x2E7DE9, 0x9854F1, 0x007197, 0x6172B0,
                0xA1A6C5, 0xFF4774, 0x5C8524, 0xA27629, 0x358AFF, 0xA463FF, 0x007EA8, 0x3760BF,
            ]),
        Theme(
            "catppuccinMocha", "Catppuccin Mocha", isDark: true, from: .catppuccin,
            ground: 0x1E1E2E, text: 0xCDD6F4, cursor: 0xF5E0DC, marked: 0x585B70, accent: 0xCBA6F7,
            ansi: [
                0x45475A, 0xF38BA8, 0xA6E3A1, 0xF9E2AF, 0x89B4FA, 0xF5C2E7, 0x94E2D5, 0xA6ADC8,
                0x585B70, 0xF37799, 0x89D88B, 0xEBD391, 0x74A8FC, 0xF2AEDE, 0x6BD7CA, 0xBAC2DE,
            ]),
        Theme(
            "catppuccinLatte", "Catppuccin Latte", isDark: false, from: .catppuccin,
            ground: 0xEFF1F5, text: 0x4C4F69, cursor: 0xDC8A78, marked: 0xACB0BE, accent: 0x8839EF,
            ansi: [
                0x5C5F77, 0xD20F39, 0x40A02B, 0xDF8E1D, 0x1E66F5, 0xEA76CB, 0x179299, 0xACB0BE,
                0x6C6F85, 0xDE293E, 0x49AF3D, 0xEEA02D, 0x456EFF, 0xFE85D8, 0x2D9FA8, 0xBCC0CC,
            ]),
        Theme(
            "rosePine", "Rosé Pine", isDark: true, from: .rosepine,
            ground: 0x191724, text: 0xE0DEF4, cursor: 0xE0DEF4, marked: 0x403D52, accent: 0xEBBCBA,
            ansi: [
                0x26233A, 0xEB6F92, 0x31748F, 0xF6C177, 0x9CCFD8, 0xC4A7E7, 0xEBBCBA, 0xE0DEF4,
                0x6E6A86, 0xEB6F92, 0x31748F, 0xF6C177, 0x9CCFD8, 0xC4A7E7, 0xEBBCBA, 0xE0DEF4,
            ]),
        Theme(
            "rosePineDawn", "Rosé Pine Dawn", isDark: false, from: .rosepine,
            ground: 0xFAF4ED, text: 0x464261, cursor: 0x464261, marked: 0xDFDAD9, accent: 0xD7827E,
            ansi: [
                0xF2E9E1, 0xB4637A, 0x286983, 0xEA9D34, 0x56949F, 0x907AA9, 0xD7827E, 0x464261,
                0x9893A5, 0xB4637A, 0x286983, 0xEA9D34, 0x56949F, 0x907AA9, 0xD7827E, 0x464261,
            ]),
        Theme(
            "everforestDark", "Everforest Dark", isDark: true, from: .everforest,
            ground: 0x2D353B, text: 0xD3C6AA, cursor: 0xD3C6AA, marked: 0x543A48, accent: 0xA7C080,
            ansi: [
                0x475258, 0xE67E80, 0xA7C080, 0xDBBC7F, 0x7FBBB3, 0xD699B6, 0x83C092, 0xD3C6AA,
                0x475258, 0xE67E80, 0xA7C080, 0xDBBC7F, 0x7FBBB3, 0xD699B6, 0x83C092, 0xD3C6AA,
            ]),
        Theme(
            "everforestLight", "Everforest Light", isDark: false, from: .everforest,
            ground: 0xFDF6E3, text: 0x5C6A72, cursor: 0x5C6A72, marked: 0xEAEDC8, accent: 0x8DA101,
            ansi: [
                0x5C6A72, 0xF85552, 0x8DA101, 0xDFA000, 0x3A94C5, 0xDF69BA, 0x35A77C, 0xE6E2CC,
                0x5C6A72, 0xF85552, 0x8DA101, 0xDFA000, 0x3A94C5, 0xDF69BA, 0x35A77C, 0xE6E2CC,
            ]),
        Theme(
            "kanagawaWave", "Kanagawa Wave", isDark: true, from: .kanagawa,
            ground: 0x1F1F28, text: 0xDCD7BA, cursor: 0xC8C093, marked: 0x2D4F67, accent: 0xE6C384,
            ansi: [
                0x16161D, 0xC34043, 0x76946A, 0xC0A36E, 0x7E9CD8, 0x957FB8, 0x6A9589, 0xC8C093,
                0x727169, 0xE82424, 0x98BB6C, 0xE6C384, 0x7FB4CA, 0x938AA9, 0x7AA89F, 0xDCD7BA,
            ]),
        Theme(
            "kanagawaLotus", "Kanagawa Lotus", isDark: false, from: .kanagawa,
            ground: 0xF2ECBC, text: 0x545464, cursor: 0x43436C, marked: 0xC9CBD1, accent: 0x4D699B,
            ansi: [
                0x1F1F28, 0xC84053, 0x6F894E, 0x77713F, 0x4D699B, 0xB35B79, 0x597B75, 0x545464,
                0x8A8980, 0xD7474B, 0x6E915F, 0x836F4A, 0x6693BF, 0x624C83, 0x5E857A, 0x43436C,
            ]),
        Theme(
            "flexokiDark", "Flexoki Dark", isDark: true, from: .flexoki,
            ground: 0x100F0F, text: 0xCECDC3, cursor: 0xCECDC3, marked: 0x403E3C, accent: 0x3AA99F,
            ansi: [
                0x100F0F, 0xAF3029, 0x66800B, 0xAD8301, 0x205EA6, 0xA02F6F, 0x24837B, 0x878580,
                0x6F6E69, 0xD14D41, 0x879A39, 0xD0A215, 0x4385BE, 0xCE5D97, 0x3AA99F, 0xCECDC3,
            ]),
        Theme(
            "flexokiLight", "Flexoki Light", isDark: false, from: .flexoki,
            ground: 0xFFFCF0, text: 0x100F0F, cursor: 0x100F0F, marked: 0xCECDC3, accent: 0x24837B,
            ansi: [
                0x100F0F, 0xD14D41, 0x879A39, 0xD0A215, 0x4385BE, 0xCE5D97, 0x3AA99F, 0xFFFCF0,
                0x6F6E69, 0xAF3029, 0x66800B, 0xAD8301, 0x205EA6, 0xA02F6F, 0x24837B, 0xF2F0E5,
            ]),
        Theme(
            "ayuDark", "Ayu Dark", isDark: true, from: .ayu,
            ground: 0x0D1017, text: 0xBEBCB5, cursor: 0xE6B450, marked: 0x172E51, accent: 0xE6B450,
            ansi: [
                0x1B1F29, 0xF06B73, 0x70BF56, 0xFDB04C, 0x4FBFFF, 0xD0A1FF, 0x93E2C8, 0xC7C7C7,
                0x686868, 0xF07178, 0xAAD94C, 0xFFB454, 0x59C2FF, 0xD2A6FF, 0x95E6CB, 0xFFFFFF,
            ]),
        Theme(
            "ayuMirage", "Ayu Mirage", isDark: true, from: .ayu,
            ground: 0x1F2430, text: 0xCAC8C1, cursor: 0xFFCC66, marked: 0x274364, accent: 0xFFCC66,
            ansi: [
                0x171B24, 0xF28273, 0x87D96C, 0xFCCA60, 0x6ACDFF, 0xDDBBFF, 0x93E2C8, 0xC7C7C7,
                0x686868, 0xF28779, 0xD5FF80, 0xFFCD66, 0x73D0FF, 0xDFBFFF, 0x95E6CB, 0xFFFFFF,
            ]),
        Theme(
            "ayuLight", "Ayu Light", isDark: false, from: .ayu,
            ground: 0xF8F9FA, text: 0x5B6066, cursor: 0xF29718, marked: 0xD3E1F5, accent: 0xF29718,
            ansi: [
                0x000000, 0xF06B6C, 0x6CBF43, 0xE7A100, 0x21A1E2, 0xA176CB, 0x4ABC96, 0xC7C7C7,
                0x686868, 0xF07171, 0x86B300, 0xEBA400, 0x22A4E6, 0xA37ACC, 0x4CBF99, 0xD1D1D1,
            ]),
        Theme(
            "nightOwl", "Night Owl", isDark: true, from: .nightowl,
            ground: 0x011627, text: 0xD6DEEB, cursor: 0x80A4C2, marked: 0x1D3B53, accent: 0x7FDBCA,
            ansi: [
                0x011627, 0xEF5350, 0x22DA6E, 0xC5E478, 0x82AAFF, 0xC792EA, 0x21C7A8, 0xFFFFFF,
                0x575656, 0xEF5350, 0x22DA6E, 0xFFEB95, 0x82AAFF, 0xC792EA, 0x7FDBCA, 0xFFFFFF,
            ]),
        Theme(
            "lightOwl", "Light Owl", isDark: false, from: .nightowl,
            ground: 0xF6F6F6, text: 0x403F53, cursor: 0x90A7B2, marked: 0xE0E0E0, accent: 0x2AA298,
            ansi: [
                0x403F53, 0xDE3D3B, 0x08916A, 0xE0AF02, 0x288ED7, 0xD6438A, 0x2AA298, 0x93A1A1,
                0x403F53, 0xDE3D3B, 0x08916A, 0xDAAA01, 0x288ED7, 0xD6438A, 0x2AA298, 0x93A1A1,
            ]),
        Theme(
            "solarizedDark", "Solarized Dark", isDark: true, from: .solarized,
            ground: 0x002B36, text: 0x839496, cursor: 0x93A1A1, marked: 0x073642, accent: 0x268BD2,
            ansi: [
                0x073642, 0xDC322F, 0x859900, 0xB58900, 0x268BD2, 0xD33682, 0x2AA198, 0xEEE8D5,
                0x002B36, 0xCB4B16, 0x586E75, 0x657B83, 0x839496, 0x6C71C4, 0x93A1A1, 0xFDF6E3,
            ]),
        Theme(
            "solarizedLight", "Solarized Light", isDark: false, from: .solarized,
            ground: 0xFDF6E3, text: 0x657B83, cursor: 0x586E75, marked: 0xEEE8D5, accent: 0x268BD2,
            ansi: [
                0xEEE8D5, 0xDC322F, 0x859900, 0xB58900, 0x268BD2, 0xD33682, 0x2AA198, 0x073642,
                0xFDF6E3, 0xCB4B16, 0x93A1A1, 0x839496, 0x657B83, 0x6C71C4, 0x586E75, 0x002B36,
            ]),
        Theme(
            "gruvboxDark", "Gruvbox Dark", isDark: true, from: .gruvbox,
            ground: 0x282828, text: 0xEBDBB2, cursor: 0xEBDBB2, marked: 0x504945, accent: 0xFABD2F,
            ansi: [
                0x282828, 0xCC241D, 0x98971A, 0xD79921, 0x458588, 0xB16286, 0x689D6A, 0xA89984,
                0x928374, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0xEBDBB2,
            ]),
        Theme(
            "gruvboxLight", "Gruvbox Light", isDark: false, from: .gruvbox,
            ground: 0xFBF1C7, text: 0x3C3836, cursor: 0x3C3836, marked: 0xD5C4A1, accent: 0xAF3A03,
            ansi: [
                0xFBF1C7, 0xCC241D, 0x98971A, 0xD79921, 0x458588, 0xB16286, 0x689D6A, 0x7C6F64,
                0x928374, 0x9D0006, 0x79740E, 0xB57614, 0x076678, 0x8F3F71, 0x427B58, 0x3C3836,
            ]),
        Theme(
            "nord", "Nord", isDark: true, from: .nord,
            ground: 0x2E3440, text: 0xD8DEE9, cursor: 0xD8DEE9, marked: 0x4C566A, accent: 0x88C0D0,
            ansi: [
                0x3B4252, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x88C0D0, 0xE5E9F0,
                0x4C566A, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x8FBCBB, 0xECEFF4,
            ]),
        Theme(
            "dracula", "Dracula", isDark: true, from: .dracula,
            ground: 0x282A36, text: 0xF8F8F2, cursor: 0xF8F8F2, marked: 0x44475A, accent: 0xBD93F9,
            ansi: [
                0x21222C, 0xFF5555, 0x50FA7B, 0xF1FA8C, 0xBD93F9, 0xFF79C6, 0x8BE9FD, 0xF8F8F2,
                0x6272A4, 0xFF6E6E, 0x69FF94, 0xFFFFA5, 0xD6ACFF, 0xFF92DF, 0xA4FFFF, 0xFFFFFF,
            ]),
        Theme(
            "green", "Green", isDark: true, from: .own,
            ground: 0x07110A, text: 0x4FE07A, cursor: 0x8CFFAE, marked: 0x14522A, accent: 0x5CEB87,
            ansi: [
                0x12301C, 0xE8A06A, 0x4FE07A, 0xC9E66B, 0x57C9A8, 0x9FD98A, 0x6FEBC1, 0xA6F2BC,
                0x4E9C66, 0xFFBE8A, 0x8CFFAE, 0xE2FA94, 0x86E8CC, 0xC2F2B0, 0xA0FBDD, 0xE0FFE9,
            ]),
        Theme(
            "amber", "Amber", isDark: true, from: .own,
            ground: 0x140C02, text: 0xFFB347, cursor: 0xFFD08A, marked: 0x5A3A0C, accent: 0xFFBE5C,
            ansi: [
                0x3A2608, 0xFF7F50, 0xD8B445, 0xFFC44D, 0xE0A070, 0xF09468, 0xE8C070, 0xFFD9A0,
                0xA8773A, 0xFF9C78, 0xEDCB66, 0xFFD983, 0xF3BB90, 0xFFB08C, 0xF7D694, 0xFFEFD6,
            ]),
    ]
}

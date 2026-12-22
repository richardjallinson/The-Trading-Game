import SwiftUI
import UIKit

extension Color {
    /// Colour from a hex number such as 0xF5C542.
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// The navy, gold, cream and silver palette, the same as Prophecy Scanner and the Trading Game web page.
/// One complete look for the app: colours and fonts. Every screen and feature is the same in all four.
struct Palette {
    let id: String
    let name: String
    let blurb: String
    let isLight: Bool
    let sky, bgTop, bg, bar, panelTop, panelBottom, inset, line: UInt32
    let gold, goldTrim, goldDark, cream, text, muted, ink: UInt32
    let link, source, blue, green, red, amber: UInt32
    /// PostScript names for regular, bold, italic, bold italic. nil = the iPhone system font.
    let fonts: [String]?
    var monospaced: Bool = false

    static let bayStreet = Palette(id: "bay", name: "Bay Street", blurb: "Navy and gold, Times",
        isLight: false,
        sky: 0x020F25, bgTop: 0x0A1630, bg: 0x07101F, bar: 0x081326, panelTop: 0x132546, panelBottom: 0x0C1830,
        inset: 0x0F2142, line: 0x2B3D5E, gold: 0xF5C542, goldTrim: 0xC9A24A, goldDark: 0x8A6F33,
        cream: 0xF3EDE0, text: 0xE4E7EC, muted: 0xC8CED6, ink: 0x1A1205,
        link: 0x6EA8FF, source: 0xE8857A, blue: 0x4C86F5, green: 0x5FD08A, red: 0xFF7B6E, amber: 0xE3A91C,
        fonts: ["TimesNewRomanPSMT", "TimesNewRomanPS-BoldMT", "TimesNewRomanPS-ItalicMT", "TimesNewRomanPS-BoldItalicMT"])

    static let midnight = Palette(id: "midnight", name: "Midnight", blurb: "Charcoal and amber, Georgia",
        isLight: false,
        sky: 0x0E0F11, bgTop: 0x1A1C20, bg: 0x121316, bar: 0x16171A, panelTop: 0x24272C, panelBottom: 0x1B1D21,
        inset: 0x2A2D33, line: 0x3A3E46, gold: 0xF0A93B, goldTrim: 0xD49A3A, goldDark: 0x6B5A3A,
        cream: 0xECE6DA, text: 0xDADDE2, muted: 0x9CA3AE, ink: 0x1A1205,
        link: 0x7AB0FF, source: 0xE8857A, blue: 0x5B8FF0, green: 0x63CF8C, red: 0xFF7B6E, amber: 0xF0A93B,
        fonts: ["Georgia", "Georgia-Bold", "Georgia-Italic", "Georgia-BoldItalic"])

    static let daylight = Palette(id: "daylight", name: "Daylight", blurb: "White and dark gold, clean",
        isLight: true,
        sky: 0xFFFFFF, bgTop: 0xFFFFFF, bg: 0xF3F4F7, bar: 0xFFFFFF, panelTop: 0xFFFFFF, panelBottom: 0xF7F8FA,
        inset: 0xEEF0F3, line: 0xD5DAE1, gold: 0x9A6B00, goldTrim: 0xB8860B, goldDark: 0xD9C48E,
        cream: 0x1A1F2B, text: 0x222833, muted: 0x5B6472, ink: 0xFFFFFF,
        link: 0x1F6FEB, source: 0xB8463D, blue: 0x2F6FDE, green: 0x1E8E4E, red: 0xC8372D, amber: 0xB7791F,
        fonts: nil)

    static let terminal = Palette(id: "terminal", name: "Terminal", blurb: "Black and green, like a trading desk",
        isLight: false,
        sky: 0x000000, bgTop: 0x050805, bg: 0x000000, bar: 0x050805, panelTop: 0x0B120B, panelBottom: 0x060A06,
        inset: 0x0F1A0F, line: 0x1F3A1F, gold: 0x39FF7A, goldTrim: 0x2FD36A, goldDark: 0x1E6B3A,
        cream: 0xC8FFD8, text: 0xB9F5C9, muted: 0x6FAF85, ink: 0x001A08,
        link: 0x5FD7FF, source: 0xFF8F6B, blue: 0x5FA8FF, green: 0x39FF7A, red: 0xFF5F56, amber: 0xFFC857,
        fonts: ["Menlo-Regular", "Menlo-Bold", "Menlo-Italic", "Menlo-BoldItalic"], monospaced: true)

    static let all: [Palette] = [.bayStreet, .midnight, .daylight, .terminal]
    static let key = "appearance"

    static var current: Palette {
        let id = UserDefaults.standard.string(forKey: key) ?? "bay"
        return all.first { $0.id == id } ?? .bayStreet
    }
}

/// The colours and fonts of the chosen look (Settings > Appearance). Bay Street is the default.
enum Theme {
    static var p: Palette { Palette.current }
    static var sky: Color { Color(hex: p.sky) }
    static var bgTop: Color { Color(hex: p.bgTop) }
    static var bg: Color { Color(hex: p.bg) }
    static var bar: Color { Color(hex: p.bar) }
    static var panelTop: Color { Color(hex: p.panelTop) }
    static var panelBottom: Color { Color(hex: p.panelBottom) }
    static var inset: Color { Color(hex: p.inset) }
    static var line: Color { Color(hex: p.line) }

    static var gold: Color { Color(hex: p.gold) }
    static var goldTrim: Color { Color(hex: p.goldTrim) }
    static var goldDark: Color { Color(hex: p.goldDark) }
    static var cream: Color { Color(hex: p.cream) }
    static var text: Color { Color(hex: p.text) }
    static var muted: Color { Color(hex: p.muted) }
    static var ink: Color { Color(hex: p.ink) }

    static var link: Color { Color(hex: p.link) }
    static var source: Color { Color(hex: p.source) }
    static var blue: Color { Color(hex: p.blue) }
    static var green: Color { Color(hex: p.green) }
    static var red: Color { Color(hex: p.red) }
    static var amber: Color { Color(hex: p.amber) }
    static var colorScheme: ColorScheme { p.isLight ? .light : .dark }


    /// Headings and big numbers: Times New Roman, the same book face the web page shows on iPhone.
    static func serif(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        guard let name = fontName(weight: weight, italic: false) else {
            return Font.system(size: size, weight: weight, design: p.monospaced ? .monospaced : .default)
        }
        return Font.custom(name, fixedSize: p.monospaced ? size * 0.86 : size)
    }

    /// Italic heading font of the current look.
    static func serifItalic(_ size: CGFloat) -> Font {
        guard let name = fontName(weight: .regular, italic: true) else { return Font.system(size: size).italic() }
        return Font.custom(name, fixedSize: p.monospaced ? size * 0.86 : size)
    }

    /// Titles and headings stay in Times New Roman; body text, notes and labels use the
    /// iPhone system font, which is clearer at small sizes. Both follow the Text size setting.
    static func book(_ style: Font.TextStyle = .body, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        times(style, weight, italic: italic)
    }

    /// Times New Roman at the matching text-style size.
    static func times(_ style: Font.TextStyle = .body, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let size: CGFloat
        switch style {
        case .largeTitle: size = 32
        case .title: size = 26
        case .title2: size = 22
        case .title3: size = 20
        case .headline: size = 17
        case .subheadline: size = 16
        case .callout: size = 16
        case .footnote: size = 14
        case .caption: size = 13
        case .caption2: size = 12
        default: size = 17
        }
        let w: Font.Weight = style == .headline && weight == .regular ? .semibold : weight
        guard let name = fontName(weight: w, italic: italic) else {
            let f = Font.system(style).weight(w)
            return italic ? f.italic() : f
        }
        return Font.custom(name, size: p.monospaced ? size * 0.86 : size, relativeTo: style)
    }

    private static func fontName(weight: Font.Weight, italic: Bool) -> String? {
        guard let f = p.fonts, f.count == 4 else { return nil }
        let bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        switch (bold, italic) {
        case (true, true): return f[3]
        case (true, false): return f[1]
        case (false, true): return f[2]
        default: return f[0]
        }
    }
}

/// Navy background used behind every screen.
struct ScreenBackground: View {
    var body: some View {
        LinearGradient(colors: [Theme.bgTop, Theme.bg], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Navy card with a thin gold border.
struct CardStyle: ViewModifier {
    var border: Color = Theme.goldDark
    var lineWidth: CGFloat = 1.5

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Theme.panelTop, Theme.panelBottom], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(border, lineWidth: lineWidth)
            )
    }
}

extension View {
    func card() -> some View {
        modifier(CardStyle())
    }

    func card(border: Color, lineWidth: CGFloat) -> some View {
        modifier(CardStyle(border: border, lineWidth: lineWidth))
    }
}


extension View {
    /// On iPad, keeps the content in a centred column of comfortable reading width.
    /// On iPhone the screen is narrower than this, so nothing changes.
    func readable(_ width: CGFloat? = nil) -> some View {
        // iPhone pages fill the screen; on iPad the text stays a comfortable reading width.
        frame(maxWidth: width ?? (UIDevice.current.userInterfaceIdiom == .pad ? 820 : 720))
            .frame(maxWidth: .infinity)
    }
}

/// One colour per player, the same as on the web page. The TSX is silver and dashed.
enum PlayerStyle {
    /// Guards the values below: the scores file is read off the main thread while the screens read them.
    private static let lock = NSLock()
    private static var known: [String: UInt32] = [
        "Jerry (ChatGPT)": 0xFF9F43,
        "Claude (AI)": 0x6EA8FF,
        "Gemini": 0xC38BFF,
        "Gemini (Google)": 0xC38BFF,
        "Grok": 0x2FD4B0,
        "Grok (xAI)": 0x2FD4B0
    ]

    /// Human (non-bot) players, found from the data (standings Note mentions "human"), so a rename needs no new build.
    private static var humanNames: Set<String> = []
    static func markHuman(_ name: String) {
        lock.lock(); humanNames.insert(name); lock.unlock()
    }
    /// Richard's lemon yellow (#FFE135): brighter and greener than the gold accents (#F5C542) and
    /// Jerry's orange. On the white Daylight look it's darkened to #B89B00 so it stays readable.
    static var humanColor: UInt32 { Palette.current.id == "daylight" ? 0xB89B00 : 0xFFE135 }

    static func isHuman(_ name: String) -> Bool {
        lock.lock()
        let listed = humanNames.contains(name)
        lock.unlock()
        return listed || name.lowercased().hasPrefix("human")
    }

    /// A colour sent in the data for a new player ("#RRGGBB").
    static func register(_ name: String, hex: String) {
        let clean = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if clean.count == 6, let v = UInt32(clean, radix: 16) {
            lock.lock(); known[name] = v; lock.unlock()
        }
    }
    private static let palette: [UInt32] = [0x7ED957, 0xFF5FA8, 0x3EE0E0, 0xB7E34A, 0xE5875A, 0xF5C542, 0x2FD4B0, 0xFFD166]
    static let benchmark = Color(hex: 0xB3B9C2)
    /// The leveraged game's second benchmark, "Hold CNDU (2x TSX 60)": steel blue.
    static let holdBenchmark = Color(hex: 0x8FB8DE)
    /// The fund the shown game's second benchmark holds (CNDU in Leveraged, HOU in Oil); set from the data.
    private static var holdTickerValue = "CNDU"
    static var holdTicker: String {
        get { lock.lock(); defer { lock.unlock() }; return holdTickerValue }
        set { lock.lock(); holdTickerValue = newValue; lock.unlock() }
    }

    /// Short legend name for a benchmark line: "TSX", or "Hold CNDU" for the second one.
    static func benchLabel(_ name: String) -> String {
        guard name.hasPrefix("Hold") else { return League.current.indexShort }
        return name.components(separatedBy: " (").first ?? name
    }

    static func color(_ name: String, isBenchmark: Bool = false) -> Color {
        if isBenchmark { return name.hasPrefix("Hold") ? holdBenchmark : benchmark }
        lock.lock()
        let hex = known[name]
        lock.unlock()
        if let hex { return Color(hex: hex) }
        if isHuman(name) { return Color(hex: humanColor) }
        var sum = 0
        for u in name.unicodeScalars { sum += Int(u.value) }
        return Color(hex: palette[sum % palette.count])
    }

    /// Green when up, red when down, grey when flat or unknown.
    static func tone(_ value: Double?) -> Color {
        guard let v = value else { return Theme.muted }
        if v > 0.000_001 { return Theme.green }
        if v < -0.000_001 { return Theme.red }
        return Theme.muted
    }
}

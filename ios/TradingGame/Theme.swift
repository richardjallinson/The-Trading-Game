import SwiftUI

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
enum Theme {
    static let sky = Color(hex: 0x020F25)        // top of the Jerusalem photograph
    static let bgTop = Color(hex: 0x0A1630)
    static let bg = Color(hex: 0x07101F)
    static let bar = Color(hex: 0x081326)
    static let panelTop = Color(hex: 0x132546)
    static let panelBottom = Color(hex: 0x0C1830)
    static let inset = Color(hex: 0x0F2142)
    static let line = Color(hex: 0x2B3D5E)

    static let gold = Color(hex: 0xF5C542)
    static let goldTrim = Color(hex: 0xC9A24A)
    static let goldDark = Color(hex: 0x8A6F33)
    static let cream = Color(hex: 0xF3EDE0)
    static let text = Color(hex: 0xE4E7EC)
    static let muted = Color(hex: 0xC8CED6)
    static let ink = Color(hex: 0x1A1205)

    static let link = Color(hex: 0x6EA8FF)
    static let source = Color(hex: 0xE8857A)     // news source names, as on the website
    static let blue = Color(hex: 0x4C86F5)
    static let green = Color(hex: 0x5FD08A)
    static let red = Color(hex: 0xFF7B6E)
    static let amber = Color(hex: 0xE3A91C)

    /// Headings and big numbers: Times New Roman, the same book face the web page shows on iPhone.
    static func serif(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.custom(timesName(weight: weight, italic: false), fixedSize: size)
    }

    /// Titles and headings stay in Times New Roman; body text, notes and labels use the
    /// iPhone system font, which is clearer at small sizes. Both follow the Text size setting.
    static func book(_ style: Font.TextStyle = .body, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        switch style {
        case .largeTitle, .title, .title2, .title3, .headline:
            return times(style, weight, italic: italic)
        default:
            let f = Font.system(style).weight(weight)
            return italic ? f.italic() : f
        }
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
        return Font.custom(timesName(weight: w, italic: italic), size: size, relativeTo: style)
    }

    private static func timesName(weight: Font.Weight, italic: Bool) -> String {
        let bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        switch (bold, italic) {
        case (true, true): return "TimesNewRomanPS-BoldItalicMT"
        case (true, false): return "TimesNewRomanPS-BoldMT"
        case (false, true): return "TimesNewRomanPS-ItalicMT"
        default: return "TimesNewRomanPSMT"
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
    func readable(_ width: CGFloat = 720) -> some View {
        frame(maxWidth: width)
            .frame(maxWidth: .infinity)
    }
}

/// One colour per player, the same as on the web page. The TSX is silver and dashed.
enum PlayerStyle {
    private static var known: [String: UInt32] = [
        "Jerry (ChatGPT)": 0xFF9F43,
        "Claude (AI)": 0x6EA8FF,
        "Gemini": 0xC38BFF,
        "Gemini (Google)": 0xC38BFF,
        "Grok": 0x2FD4B0,
        "Grok (xAI)": 0x2FD4B0
    ]

    /// A colour sent in the data for a new player ("#RRGGBB").
    static func register(_ name: String, hex: String) {
        let clean = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if clean.count == 6, let v = UInt32(clean, radix: 16) { known[name] = v }
    }
    private static let palette: [UInt32] = [0x7ED957, 0xFF5FA8, 0x3EE0E0, 0xB7E34A, 0xE5875A, 0xF5C542, 0x2FD4B0, 0xFFD166]
    static let benchmark = Color(hex: 0xB3B9C2)

    static func color(_ name: String, isBenchmark: Bool = false) -> Color {
        if isBenchmark { return benchmark }
        if let hex = known[name] { return Color(hex: hex) }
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

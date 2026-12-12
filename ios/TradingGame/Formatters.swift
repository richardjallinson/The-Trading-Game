import Foundation

/// Money, percentages and Eastern-time dates, written the same way as on the web page.
enum Fmt {
    private static let moneyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    private static func fixed(_ v: Double) -> String {
        moneyFormatter.string(from: NSNumber(value: abs(v))) ?? String(format: "%.2f", abs(v))
    }

    private static func sign(_ v: Double) -> String {
        v > 0.000_001 ? "+" : (v < -0.000_001 ? "\u{2212}" : "")
    }

    static func money(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return (v < 0 ? "\u{2212}$" : "$") + fixed(v)
    }

    /// "+$12.40" or "−$3.10".
    static func signedMoney(_ v: Double) -> String {
        (v > 0.004 ? "+" : "") + money(v)
    }

    static func level(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return fixed(v)
    }

    static func pct(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return sign(v) + String(format: "%.2f", abs(v * 100)) + "%"
    }

    static func points(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return sign(v) + String(format: "%.2f", abs(v * 100)) + " pts"
    }

    static func shares(_ v: Double?) -> String {
        guard let v = v else { return "" }
        return v.rounded() == v ? String(Int(v)) : String(format: "%.2f", v)
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "2026-12-11T13:48:00" -> "Dec 11, 1:48 PM". Times in the data are already Eastern.
    static func when(_ s: String, dateOnly: Bool = false) -> String {
        let parts = s.split(whereSeparator: { $0 == "-" || $0 == "T" || $0 == ":" || $0 == " " }).map(String.init)
        guard parts.count >= 3, let m = Int(parts[1]), let d = Int(parts[2]), (1...12).contains(m) else {
            return s.isEmpty ? "—" : s
        }
        var out = months[m - 1] + " \(d)"
        if !dateOnly, parts.count >= 5, var h = Int(parts[3]) {
            let ap = h >= 12 ? "PM" : "AM"
            h = h % 12 == 0 ? 12 : h % 12
            out += ", \(h):\(parts[4]) \(ap)"
        }
        return out
    }

    private static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func day(_ s: String) -> Date? { dayParser.date(from: String(s.prefix(10))) }

    /// A date as yyyy-MM-dd in Toronto.
    static func dayString(_ d: Date) -> String { dayParser.string(from: d) }

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "EEE MMM d"
        return f
    }()

    /// "2026-12-29" -> "Tue Dec 29".
    static func weekdayDate(_ s: String) -> String {
        guard let d = day(s) else { return s }
        return weekdayFormatter.string(from: d)
    }

    /// Today's date in Toronto, as yyyy-MM-dd.
    static func todayET() -> String { dayParser.string(from: Date()) }
}


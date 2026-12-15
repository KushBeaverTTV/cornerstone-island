import Foundation

public enum Format {
    static func pad2(_ n: Int) -> String { n < 10 ? "0\(n)" : String(n) }

    public static func clamp01(_ v: Double) -> Double { v.isFinite ? min(1, max(0, v)) : 0 }

    /// "1:05", "1:01:05", and with tenths "0:05.3".
    public static func clock(_ seconds: Double, tenths: Bool = false) -> String {
        let total = max(0, seconds.isFinite ? seconds : 0)
        let whole = Int(total)
        let h = whole / 3600, m = (whole / 60) % 60, s = whole % 60
        var text = h > 0 ? "\(h):\(pad2(m)):\(pad2(s))" : "\(m):\(pad2(s))"
        if tenths { text += ".\(Int((total - Double(whole)) * 10))" }
        return text
    }

    public static func percent(_ fraction: Double) -> String { "\(Int((clamp01(fraction) * 100).rounded()))%" }

    /// "now", "in 12m", "in 2h 5m". Times are in seconds.
    public static func until(_ start: Double, now: Double) -> String {
        let seconds = (start - now).rounded()
        if seconds <= 30 { return "now" }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return "in \(minutes)m" }
        let rest = minutes % 60
        return "in \(minutes / 60)h" + (rest > 0 ? " \(rest)m" : "")
    }

    /// "25m", "90s", "1h30m", "10:00", or plain minutes. 0 when it cannot be read.
    public static func parseDuration(_ text: String) -> Int {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.isEmpty { return 0 }
        if t.allSatisfy(\.isNumber) { return (Int(t) ?? 0) * 60 }
        if t.range(of: #"^\d+(:\d{1,2}){1,2}$"#, options: .regularExpression) != nil {
            var parts = t.split(separator: ":").map { Int($0) ?? 0 }
            while parts.count < 3 { parts.insert(0, at: 0) }
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        }
        guard let re = try? NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)"#) else { return 0 }
        let ns = t as NSString
        let all = NSRange(location: 0, length: ns.length)
        let matches = re.matches(in: t, range: all)
        var total = 0.0
        for m in matches {
            let n = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let unit = ns.substring(with: m.range(at: 2)).first
            total += n * (unit == "h" ? 3600 : unit == "m" ? 60 : 1)
        }
        // Anything left over that is not a number-unit pair means a typo, and a typo must not quietly become a different timer.
        let rest = re.stringByReplacingMatches(in: t, range: all, withTemplate: "")
            .replacingOccurrences(of: #"\band\b|[\s,.]+"#, with: "", options: .regularExpression)
        if matches.isEmpty || !rest.isEmpty { return 0 }
        return Int(total.rounded())
    }

    /// At most `max` characters, with an ellipsis when cut.
    public static func clip(_ s: String?, _ max: Int) -> String {
        let t = s ?? ""
        if t.count <= max { return t }
        return String(t.prefix(Swift.max(0, max - 1))).replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression) + "…"
    }
}

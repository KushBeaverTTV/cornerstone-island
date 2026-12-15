import Foundation

/// A live activity a script keeps on the island: `cornerstone-island activity build '{"title":"Building","progress":0.4}'`.
public struct Activity: Equatable, Codable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var icon: String
    /// 0...1, or -1 when it has no progress.
    public var progress: Double
    public var value: String
    public var color: String
    /// Seconds since 1970 when it ends by itself; 0 for never.
    public var expires: Double
    public var updated: Double
}

public struct Activities {
    public private(set) var byId: [String: Activity] = [:]
    public init() {}

    public var all: [Activity] { byId.values.sorted { $0.updated > $1.updated } }
    /// The most recently updated one owns the pill.
    public var current: Activity? { all.first }

    private static func text(_ v: Any?, _ fallback: String, _ max: Int) -> String {
        guard let v, !(v is NSNull) else { return fallback }
        return String(String(describing: v).prefix(max))
    }

    /// Fields the payload leaves out keep their previous value. Returns "ok" or what was wrong.
    public mutating func upsert(id: String, payload: [String: Any], now: Double) -> String {
        let key = String(id.trimmingCharacters(in: .whitespaces).prefix(64))
        if key.isEmpty { return "missing id" }
        let was = byId[key]
        var progress = was?.progress ?? -1
        if let p = payload["progress"] {
            let n = (p as? NSNumber)?.doubleValue ?? Double(String(describing: p)) ?? -1
            progress = !n.isFinite || n < 0 ? -1 : min(1, n)
        }
        let ttl = (payload["ttl"] as? NSNumber)?.doubleValue ?? 0
        byId[key] = Activity(
            id: key,
            title: Activities.text(payload["title"], was?.title ?? key, 120),
            subtitle: Activities.text(payload["subtitle"], was?.subtitle ?? "", 200),
            icon: Activities.text(payload["icon"], was?.icon ?? "", 40),
            progress: progress,
            value: Activities.text(payload["value"], was?.value ?? "", 24),
            color: Activities.text(payload["color"], was?.color ?? "", 24),
            expires: ttl > 0 ? now + ttl : (was?.expires ?? 0),
            updated: now)
        return "ok"
    }

    /// Removes it and returns it, or nil when there was none.
    public mutating func end(id: String) -> Activity? { byId.removeValue(forKey: id) }

    /// Ends the ones whose time is up. True when any ended.
    public mutating func expire(now: Double) -> Bool {
        let gone = byId.values.filter { $0.expires > 0 && $0.expires <= now }
        gone.forEach { byId.removeValue(forKey: $0.id) }
        return !gone.isEmpty
    }
}

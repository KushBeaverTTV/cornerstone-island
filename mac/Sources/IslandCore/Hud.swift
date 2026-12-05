import Foundation

/// A short-lived message over the island: a level (volume, brightness), a status line, the now-playing card or a toast.
public struct HudSpec: Equatable {
    /// "progress", "label", "track" or "toast"
    public var layout: String
    public var key: String
    public var title: String
    public var body: String
    /// An SF Symbol name.
    public var icon: String
    public var tone: String
    /// 0...1 for a level.
    public var value: Double
    public var valueText: String
    public var durationMs: Int

    public init(layout: String, key: String = "", title: String = "", body: String = "", icon: String = "", tone: String = "",
                value: Double = 0, valueText: String = "", durationMs: Int = 1600) {
        self.layout = layout; self.key = key; self.title = title; self.body = body; self.icon = icon; self.tone = tone
        self.value = value; self.valueText = valueText; self.durationMs = durationMs
    }
}

/// How HUDs share the island (ported from core/Hud.qml):
///  - one with the same `key` as the one showing replaces it in place, so a held volume key updates a single HUD;
///  - a level never waits: it covers what is showing, and what it covered comes back for the time it had left;
///  - other messages queue (a few at most) instead of wiping each other out.
/// Time is passed in, so the owner drives it with a timer and tests drive it by hand.
public struct HudQueue {
    public private(set) var current: HudSpec?
    public private(set) var queue: [HudSpec] = []
    private var covered: HudSpec?
    private var coveredLeft = 0
    private var shownAt = 0
    /// When the current HUD is due to end, in the caller's milliseconds.
    public private(set) var endsAt = 0

    public static let queueLimit = 3
    public static let minimumMs = 600

    public init() {}

    public static func duration(_ s: HudSpec) -> Int { max(minimumMs, min(60000, s.durationMs > 0 ? s.durationMs : 1600)) }

    public mutating func show(_ next: HudSpec, now: Int) {
        guard let cur = current else { present(next, now: now); return }
        if !next.key.isEmpty && next.key == cur.key { present(next, now: now); return }
        if cur.layout == "progress" { present(next, now: now); return }
        if next.layout == "progress" {
            let left = HudQueue.duration(cur) - (now - shownAt)
            if left > 400 { covered = cur; coveredLeft = left }
            present(next, now: now)
            return
        }
        var rest = queue.filter { !(!next.key.isEmpty && $0.key == next.key) }
        rest.append(next)
        queue = Array(rest.suffix(HudQueue.queueLimit))
    }

    private mutating func present(_ s: HudSpec, now: Int, ms: Int? = nil) {
        current = s
        shownAt = now
        endsAt = now + (ms ?? HudQueue.duration(s))
    }

    /// Call regularly: ends the current HUD when its time is up. True when something changed.
    @discardableResult public mutating func tick(now: Int) -> Bool {
        guard current != nil, now >= endsAt else { return false }
        advance(now: now)
        return true
    }

    /// Done with the current one: what it covered, else the next in line.
    public mutating func advance(now: Int) {
        if let back = covered {
            covered = nil
            present(back, now: now, ms: max(1200, coveredLeft))
        } else if !queue.isEmpty {
            present(queue.removeFirst(), now: now)
        } else {
            current = nil
        }
    }

    public mutating func dismiss(keys: [String], now: Int) {
        queue.removeAll { keys.contains($0.key) }
        if let c = covered, keys.contains(c.key) { covered = nil }
        if let c = current, keys.contains(c.key) { advance(now: now) }
    }

    public mutating func clear() { current = nil; covered = nil; queue = [] }
}

import Foundation

/// What the island shows and how big it is. Ported from the Omarchy island's lib/Layout.js.
///
/// Live activities compete for the pill by rank; the winner owns the pill and the runner-up rides in the
/// bubble beside it. A HUD covers the pill for a moment; an opened island shows the opened form of what it was about.
public enum Layout {
    /// Highest rank first.
    public static let liveRank = ["jarvis", "timer", "activity", "media", "stopwatch", "calendar", "mic"]

    public static func rankLive(_ flags: [String: Bool]) -> [String] { liveRank.filter { flags[$0] == true } }

    static let opensInto = [
        "timer": "clock-expanded", "stopwatch": "clock-expanded", "activity": "activity-expanded",
        "calendar": "calendar-expanded", "jarvis": "jarvis-expanded", "media": "media-expanded",
    ]
    static let hudViews = ["progress": "hud-progress", "label": "hud-label", "track": "hud-track", "toast": "hud-toast"]

    public struct Scene {
        public var open = false
        /// "", "outputs", "calendar", "jarvis"
        public var panel = ""
        public var focus = ""
        public var live: [String] = []
        public var hasMedia = false
        /// The layout of the HUD showing, or nil.
        public var hud: String?
        public var idleHidden = false
        public var hovered = false
        public init() {}
    }

    public static func chooseView(_ s: Scene) -> String {
        if s.open {
            if !s.panel.isEmpty { return s.panel + "-expanded" }
            var focus = s.focus.isEmpty ? (s.live.first ?? "") : s.focus
            if focus == "media" && !s.hasMedia { focus = "" }
            return opensInto[focus] ?? (s.hasMedia ? "media-expanded" : "idle-expanded")
        }
        if let hud = s.hud { return hudViews[hud] ?? "hud-label" }
        if let first = s.live.first { return first }
        if s.idleHidden { return "hidden" }
        return s.hovered ? "idle-hover" : "idle"
    }

    public struct Shape: Equatable {
        public var w: Double, h: Double, r: Double
        public init(w: Double, h: Double, r: Double) { self.w = w; self.h = h; self.r = r }
    }

    /// Base size of each view in unscaled points: width, height, corner radius. Compact views are capsules.
    static let shapes: [String: [Double]] = [
        "idle": [126, 32, 16], "idle-hover": [138, 34, 17], "hidden": [0, 32, 16],
        "media": [300, 32, 16], "jarvis": [286, 32, 16], "mic": [214, 32, 16],
        "timer": [236, 32, 16], "stopwatch": [236, 32, 16], "activity": [256, 32, 16], "calendar": [300, 32, 16],
        "hud-progress": [310, 36, 18], "hud-label": [310, 36, 18], "hud-track": [368, 66, 28], "hud-toast": [368, 66, 28],
        "media-expanded": [404, 218, 42], "jarvis-expanded": [444, 248, 36], "idle-expanded": [424, 150, 40],
        "clock-expanded": [380, 132, 40], "activity-expanded": [392, 104, 38], "calendar-expanded": [500, 262, 40],
    ]

    public static let compactViews: Set<String> = ["idle", "idle-hover", "media", "jarvis", "mic", "timer", "stopwatch", "activity", "calendar"]
    public static var allViews: [String] { shapes.keys.sorted() + ["outputs-expanded"] }

    /// The output picker: a header and one row per output (up to six).
    static func outputsShape(_ count: Int) -> [Double] {
        let rows = Double(max(1, min(6, count)))
        return [392, 62 + rows * 40 + (rows - 1) * 4, 36]
    }

    /// `barHeight` is the menu bar's height when the island sits in it: compact views then fill it exactly.
    public static func shape(_ view: String, outputs: Int = 0, barHeight: Double = 0) -> Shape {
        let base = view == "outputs-expanded" ? outputsShape(outputs) : (shapes[view] ?? shapes["idle"]!)
        var s = Shape(w: base[0], h: base[1], r: base[2])
        if barHeight > 0 && compactViews.contains(view) {
            s.h = barHeight
            s.r = min(s.r, barHeight / 2)
        }
        return s
    }
}

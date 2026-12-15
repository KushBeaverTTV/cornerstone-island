import Foundation

/// The island's settings: one JSON file the app and the user can both edit.
/// Every value is checked and defaulted here so the rest of the app can use them as they are.
public struct Settings: Equatable {
    public var values: [String: Any] = [:]
    public static func == (a: Settings, b: Settings) -> Bool { NSDictionary(dictionary: a.values).isEqual(to: b.values) }

    /// Every setting and its default.
    public static let defaults: [String: Any] = [
        "style": "island",            // "island" (pill at the top of the screen) or "menubar" (pill in the menu bar that opens downward)
        "background": "black",        // "black" or "system" (follows light/dark)
        "idle": "pill",               // "pill" or "hidden"
        "idleFace": "ticker",         // "ticker", "clock", "none"
        "scale": 1.0,
        "screen": "main",             // "main" or "pointer" (the display the pointer is on)
        "expandOnHover": false,
        "twelveHour": true,
        "mediaLingerSeconds": 30,
        "mediaSource": "apps",        // "apps" (Music and Spotify) or "off"
        "calendar": true,
        "calendarLeadMinutes": 15,
        "timerSound": true,
        "volume": true,
        "charging": true,
        "trackChange": true,
        "bluetooth": false,            // asks for Bluetooth permission when switched on
        "mic": true,
        "camera": true,
        "jarvis": true,
        "jarvisOrb": true,
        "jarvisAgent": "antigravity",
        "jarvisSpeak": true,
        "jarvisVoice": "",            // a system voice identifier; empty picks a British English voice
        "jarvisWake": false,          // "Hey Jarvis" keeps the microphone open, so it is off until switched on
        "jarvisActs": false,          // let the agent run commands and edit files without asking
        "jarvisHotkey": "ctrl-opt-j",  // "ctrl-opt-j", "ctrl-opt-space" or "off"
        "jarvisFolder": "",           // the folder the agent works in; empty is the home folder
        "launchAtLogin": false,
    ]

    public init(_ values: [String: Any] = [:]) { self.values = values }

    public func raw(_ key: String) -> Any? { values[key] ?? Settings.defaults[key] }
    public func string(_ key: String) -> String { raw(key) as? String ?? (Settings.defaults[key] as? String ?? "") }
    public func bool(_ key: String) -> Bool { raw(key) as? Bool ?? (Settings.defaults[key] as? Bool ?? false) }
    public func number(_ key: String, min lo: Double, max hi: Double) -> Double {
        let fallback = (Settings.defaults[key] as? NSNumber)?.doubleValue ?? 0
        let n = (raw(key) as? NSNumber)?.doubleValue ?? fallback
        return Swift.min(hi, Swift.max(lo, n.isFinite ? n : fallback))
    }
    func choice(_ key: String, _ allowed: [String]) -> String {
        let v = string(key)
        return allowed.contains(v) ? v : (Settings.defaults[key] as? String ?? allowed[0])
    }

    public var menuBar: Bool { choice("style", ["island", "menubar"]) == "menubar" }
    public var black: Bool { choice("background", ["black", "system"]) == "black" }
    public var idleHidden: Bool { choice("idle", ["pill", "hidden"]) == "hidden" }
    public var idleFace: String { choice("idleFace", ["ticker", "clock", "none"]) }
    public var scale: Double { number("scale", min: 0.6, max: 2) }
    public var followPointer: Bool { choice("screen", ["main", "pointer"]) == "pointer" }
    public var mediaSource: String { choice("mediaSource", ["apps", "off"]) }
    public var mediaLinger: Double { number("mediaLingerSeconds", min: 0, max: 3600) }
    public var hotkey: String { choice("jarvisHotkey", ["ctrl-opt-j", "ctrl-opt-space", "off"]) }
    public var calendarLead: Double { number("calendarLeadMinutes", min: 1, max: 1440) }

    /// The parsed file, or nil when the text is not a JSON object (for instance caught half-written),
    /// so a bad read is never mistaken for an empty file.
    public static func parse(_ data: Data) -> Settings? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return Settings(obj)
    }

    /// The file's text with every setting written out, so each can be changed in place instead of looked up.
    public func encoded() -> Data {
        var all = Settings.defaults
        values.forEach { all[$0.key] = $0.value }
        return (try? JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8)
    }
}

/// Where the island keeps its files.
public enum Paths {
    public static var support: URL {
        // Screenshots and tests run against a folder of their own.
        if let home = ProcessInfo.processInfo.environment["CORNERSTONE_ISLAND_HOME"], !home.isEmpty { return URL(fileURLWithPath: home, isDirectory: true) }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Cornerstone Island", isDirectory: true)
    }
    public static var settings: URL { support.appendingPathComponent("settings.json") }
    public static var agents: URL { support.appendingPathComponent("agents.json") }
    /// The socket scripts and the command line tool talk to.
    public static var socket: String { support.appendingPathComponent("island.sock").path }
}

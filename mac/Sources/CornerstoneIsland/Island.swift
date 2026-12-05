import AppKit
import Combine
import IslandCore
import ServiceManagement
import SwiftUI

/// The island's state: what is live, what is showing, and the commands that change it.
@MainActor
final class Island: ObservableObject {
    @Published var settings = Settings()
    @Published var hud = HudQueue()
    @Published var activities = Activities()
    @Published var clocks = Clocks()
    @Published var open = false
    /// "", "outputs", "calendar" or "jarvis"
    @Published var panel = ""
    @Published var focus = ""
    @Published var hovered = false
    @Published var now = Date()
    @Published var tickerIndex = 0
    /// The quick-ask box has the keyboard.
    @Published var typing = false

    let media = Media()
    let power = Power()
    let sound = Sound()
    let privacy = Privacy()
    let calendar = CalendarService()
    let bluetooth = Bluetooth()
    let jarvis = Jarvis()
    let hotkey = Hotkey()

    /// Asks the app to show the Settings window.
    var showSettings: ((String) -> Void)?
    private var openedByHover = false
    private var subs: [AnyCancellable] = []
    private var slow: Timer?
    private var fast: Timer?
    private var seconds = 0

    static var ms: Int { Int(Date().timeIntervalSince1970 * 1000) }
    var seconds1970: Double { now.timeIntervalSince1970 }

    // MARK: Start

    func start() {
        loadSettings()
        subs = [media.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                power.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                sound.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                privacy.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                calendar.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                jarvis.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }]

        jarvis.settings = { [weak self] in self?.settings ?? Settings() }
        jarvis.onReply = { [weak self] in self?.openPanel("jarvis") }
        hotkey.onPress = { [weak self] in Task { @MainActor in self?.jarvisListen() } }

        power.onChange = { [weak self] wasCharging, wasLow in Task { @MainActor in self?.powerChanged(wasCharging: wasCharging, wasLow: wasLow) } }
        sound.onVolume = { [weak self] in Task { @MainActor in self?.volumeChanged() } }
        sound.onOutput = { [weak self] in Task { @MainActor in self?.outputChanged() } }
        media.onTrack = { [weak self] in Task { @MainActor in self?.trackChanged() } }
        bluetooth.onEvent = { [weak self] name, on in
            Task { @MainActor in
                self?.show(HudSpec(layout: "label", key: "bluetooth", title: name + (on ? " connected" : " disconnected"),
                                   icon: "dot.radiowaves.left.and.right", tone: on ? "accent" : "fg", durationMs: 2600))
            }
        }

        power.start()
        sound.start()
        calendar.start()
        applySettings()

        slow = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        slow?.tolerance = 0.1
    }

    private func tick() {
        now = Date()
        seconds += 1
        if hud.tick(now: Island.ms) { syncFast() }
        if clocks.timerFinished(now: seconds1970) { timerDone() }
        if seconds % 5 == 0 {
            tickerIndex += 1
            if activities.expire(now: seconds1970) { objectWillChange.send() }
        }
        if seconds % 2 == 0 && (settings.bool("mic") || settings.bool("camera")) { privacy.poll() }
        if seconds % 60 == 0 { calendar.reload() }
        if seconds % 10 == 0 && media.playing && view.hasPrefix("media") { media.refresh() }
        jarvis.tick(now: now)
    }

    /// A tenth-of-a-second clock, running only while something on screen needs it.
    private func syncFast() {
        let needed = hud.current != nil || (clocks.stopwatchRunning && (view == "stopwatch" || view == "clock-expanded" || secondary == "stopwatch"))
        if needed && fast == nil {
            fast = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.now = Date()
                    self.hud.tick(now: Island.ms)
                    self.syncFast()
                }
            }
        } else if !needed, let f = fast {
            f.invalidate(); fast = nil
        }
    }

    // MARK: Settings

    func loadSettings() {
        if let data = try? Data(contentsOf: Paths.settings), let s = Settings.parse(data) { settings = s }
    }

    func set(_ key: String, _ value: Any) {
        guard Settings.defaults[key] != nil else { return }
        settings.values[key] = value
        try? FileManager.default.createDirectory(at: Paths.support, withIntermediateDirectories: true)
        try? settings.encoded().write(to: Paths.settings, options: .atomic)
        applySettings()
    }

    private func applySettings() {
        hotkey.set(settings.bool("jarvis") ? settings.hotkey : "off")
        if settings.bool("bluetooth") { bluetooth.start() } else { bluetooth.stop() }
        if settings.mediaSource == "off" { media.clear() } else { media.startOnce() }
        if !settings.bool("jarvis") { jarvis.stop() }
        onLayout?()
    }
    /// The window listens for changes that move or resize it.
    var onLayout: (() -> Void)?

    func setLaunchAtLogin(_ on: Bool) -> String {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            set("launchAtLogin", on)
            return ""
        } catch { return error.localizedDescription }
    }

    // MARK: What shows

    var next: Meeting? { settings.bool("calendar") ? calendar.next(now: now) : nil }

    var liveFlags: [String: Bool] {
        let mediaOn = settings.mediaSource != "off" && media.hasTrack
            && (media.playing || now.timeIntervalSince(media.stoppedAt) < settings.mediaLinger)
        let soon = next.map { $0.start.timeIntervalSince(now) < settings.calendarLead * 60 && $0.end > now && now.timeIntervalSince($0.start) < 300 } ?? false
        return [
            "jarvis": settings.bool("jarvis") && jarvis.active,
            "timer": clocks.timerActive,
            "activity": activities.current != nil,
            "media": mediaOn,
            "stopwatch": clocks.stopwatchActive,
            "calendar": soon,
            "mic": !jarvis.micOpen && ((settings.bool("mic") && privacy.micInUse) || (settings.bool("camera") && privacy.cameraInUse)),
        ]
    }
    var live: [String] { IslandCore.Layout.rankLive(liveFlags) }
    /// What rides in the bubble beside the pill.
    var secondary: String { !open && hud.current == nil && live.count > 1 ? live[1] : "" }

    var view: String {
        var s = IslandCore.Layout.Scene()
        s.open = open; s.panel = panel; s.focus = focus; s.live = live
        s.hasMedia = liveFlags["media"] == true || (media.hasTrack && settings.mediaSource != "off")
        s.hud = hud.current?.layout
        s.idleHidden = settings.idleHidden && !settings.menuBar
        s.hovered = hovered
        return IslandCore.Layout.chooseView(s)
    }

    /// The menu bar's height on the island's screen, so the closed island fills it like a notch.
    var barHeight: Double = 0

    var shape: IslandCore.Layout.Shape {
        IslandCore.Layout.shape(view, outputs: sound.outputs.count, barHeight: settings.menuBar ? 0 : barHeight)
    }

    // MARK: Opening and closing

    func expand(_ what: String = "") {
        focus = what
        panel = ""
        open = true
        openedByHover = false
        afterChange()
    }

    func openPanel(_ name: String) {
        panel = name
        open = true
        openedByHover = false
        if name == "calendar" { calendar.reload() }
        afterChange()
    }

    func collapse() {
        guard open else { return }
        open = false; panel = ""; focus = ""; typing = false; openedByHover = false
        afterChange()
    }

    func toggle() { if open { collapse() } else { expand() } }

    func hover(_ inside: Bool) {
        guard inside != hovered else { return }
        hovered = inside
        if inside && !open && settings.bool("expandOnHover") && hud.current == nil { expand(); openedByHover = true }
        else if !inside && open && openedByHover && !typing { collapse() }
    }

    private func afterChange() { syncFast(); onLayout?() }

    // MARK: HUDs

    func show(_ spec: HudSpec) {
        hud.show(spec, now: Island.ms)
        afterChange()
    }

    func toast(_ title: String, _ body: String = "", icon: String = "", tone: String = "accent", ms: Int = 4000) {
        show(HudSpec(layout: body.isEmpty ? "label" : "toast", title: Format.clip(title, 80), body: Format.clip(body, 200), icon: icon, tone: tone, durationMs: ms))
    }

    private func volumeChanged() {
        guard settings.bool("volume") else { return }
        let v = sound.muted ? 0 : sound.volume
        let icon = sound.muted || v == 0 ? "speaker.slash.fill" : (v < 0.34 ? "speaker.wave.1.fill" : (v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"))
        show(HudSpec(layout: "progress", key: "volume", icon: icon, tone: "fg", value: v, valueText: sound.muted ? "Muted" : Format.percent(v)))
    }

    private func outputChanged() {
        guard settings.bool("volume"), !sound.currentName.isEmpty else { return }
        show(HudSpec(layout: "label", key: "output", title: sound.currentName, icon: "hifispeaker.fill", durationMs: 2200))
    }

    private func powerChanged(wasCharging: Bool, wasLow: Bool) {
        guard settings.bool("charging") else { return }
        if power.charging != wasCharging {
            show(HudSpec(layout: "label", key: "power", title: (power.charging ? "Charging · " : "On battery · ") + Format.percent(power.level),
                         icon: power.charging ? "battery.100.bolt" : "battery.75", tone: power.charging ? "green" : "fg", durationMs: 2600))
        } else if power.low && !wasLow {
            show(HudSpec(layout: "toast", key: "power", title: "Battery low", body: Format.percent(power.level) + " left", icon: "battery.25", tone: "urgent", durationMs: 5000))
        }
    }

    private func trackChanged() {
        guard settings.bool("trackChange"), settings.mediaSource != "off", !open else { return }
        show(HudSpec(layout: "track", key: "track", title: media.title, body: media.artist, icon: "music.note", durationMs: 3200))
    }

    private func timerDone() {
        if settings.bool("timerSound") { NSSound(named: "Glass")?.play() }
        show(HudSpec(layout: "toast", key: "timer", title: "Timer finished", body: "", icon: "timer", tone: "orange", durationMs: 8000))
    }

    // MARK: Jarvis

    func jarvisListen() {
        guard settings.bool("jarvis") else { return }
        jarvis.listen()
        afterChange()
    }

    func jarvisAsk(_ text: String) {
        guard settings.bool("jarvis") else { return }
        typing = false
        jarvis.ask(text)
        openPanel("jarvis")
    }

    // MARK: Commands

    /// One command from the command line tool. The reply is "ok", some text, or "error: ...".
    func handle(_ args: [String]) -> String {
        guard let verb = args.first else { return "error: missing command" }
        let a = Array(args.dropFirst())
        func arg(_ i: Int) -> String { i < a.count ? a[i] : "" }
        switch verb {
        case "toast":
            guard !arg(0).isEmpty else { return "error: toast needs a title" }
            toast(arg(0), arg(1), icon: arg(2), tone: arg(3).isEmpty ? "accent" : arg(3))
        case "activity":
            guard let payload = (try? JSONSerialization.jsonObject(with: Data((arg(1).isEmpty ? "{}" : arg(1)).utf8))) as? [String: Any] else { return "error: the activity is not JSON" }
            let r = activities.upsert(id: arg(0), payload: payload, now: Date().timeIntervalSince1970)
            afterChange()
            return r == "ok" ? r : "error: " + r
        case "endActivity":
            guard let ended = activities.end(id: arg(0)) else { return "none" }
            if !arg(1).isEmpty { toast(ended.title, arg(1), icon: ended.icon, tone: ended.color.isEmpty ? "green" : ended.color) }
            afterChange()
        case "timer":
            switch arg(0) {
            case "toggle", "pause", "resume": clocks.toggleTimer(now: Date().timeIntervalSince1970)
            case "cancel", "stop": clocks.cancelTimer()
            default:
                let s = Format.parseDuration(arg(0))
                guard s > 0 else { return "error: could not read the time \"\(arg(0))\"" }
                clocks.startTimer(seconds: Double(s), label: arg(1), now: Date().timeIntervalSince1970)
            }
            afterChange()
        case "stopwatch":
            let t = Date().timeIntervalSince1970
            switch arg(0) {
            case "start": if !clocks.stopwatchRunning { clocks.toggleStopwatch(now: t) }
            case "pause": if clocks.stopwatchRunning { clocks.toggleStopwatch(now: t) }
            case "toggle", "": clocks.toggleStopwatch(now: t)
            case "reset": clocks.resetStopwatch()
            default: return "error: stopwatch start|pause|toggle|reset"
            }
            afterChange()
        case "expand": expand()
        case "collapse": collapse()
        case "toggle": toggle()
        case "showPlayer": expand("media")
        case "calendar": openPanel("calendar")
        case "jarvis":
            guard settings.bool("jarvis") else { return "error: Jarvis is switched off in Settings" }
            switch arg(0) {
            case "listen": jarvisListen()
            case "ask":
                guard !arg(1).isEmpty else { return "error: jarvis ask needs text" }
                jarvisAsk(a.dropFirst().joined(separator: " "))
            case "stop": jarvis.stop()
            case "reset": jarvis.reset()
            case "wake", "tts":
                let key = arg(0) == "wake" ? "jarvisWake" : "jarvisSpeak"
                set(key, arg(1) == "on" ? true : (arg(1) == "off" ? false : !settings.bool(key)))
                return settings.bool(key) ? "on" : "off"
            case "open", "": openPanel("jarvis")
            default: return "error: jarvis listen|ask|stop|reset|wake|tts"
            }
        case "set":
            guard let def = Settings.defaults[arg(0)] else { return "error: no setting \"\(arg(0))\"" }
            if def is String { set(arg(0), arg(1)) }
            else if CFGetTypeID(def as CFTypeRef) == CFBooleanGetTypeID() {
                guard ["on", "off", "true", "false"].contains(arg(1)) else { return "error: use on or off" }
                set(arg(0), arg(1) == "on" || arg(1) == "true")
            } else {
                guard let n = Double(arg(1)) else { return "error: use a number" }
                set(arg(0), n)
            }
        case "get":
            guard let v = settings.raw(arg(0)) else { return "error: no setting \"\(arg(0))\"" }
            return String(describing: v)
        case "settings": showSettings?(arg(0))
        case "state": return state()
        case "demo": return demo(arg(0))
        case "quit": DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
        default: return "error: unknown command \"\(verb)\""
        }
        return "ok"
    }

    func state() -> String {
        let s: [String: Any] = [
            "view": view, "open": open, "panel": panel, "live": live, "style": settings.menuBar ? "menubar" : "island",
            "hud": hud.current?.title ?? "", "queued": hud.queue.count,
            "media": ["player": media.player, "title": media.title, "artist": media.artist, "playing": media.playing],
            "timer": ["active": clocks.timerActive, "left": Int(clocks.timerLeft(now: Date().timeIntervalSince1970))],
            "stopwatch": ["running": clocks.stopwatchRunning, "elapsed": Int(clocks.stopwatchElapsed(now: Date().timeIntervalSince1970))],
            "activities": activities.all.map(\.id),
            "battery": ["present": power.present, "level": Int((power.level * 100).rounded()), "charging": power.charging],
            "jarvis": ["phase": String(describing: jarvis.phase), "agent": jarvis.agent?.id ?? "", "turns": jarvis.turns, "error": jarvis.error],
        ]
        let data = (try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    static let demos = ["toast", "volume", "track", "activity", "timer", "stopwatch", "media", "jarvis", "home", "calendar", "outputs", "two", "clear"]

    /// Sample content, for trying the island out and for screenshots.
    func demo(_ kind: String) -> String {
        let t = Date().timeIntervalSince1970
        switch kind {
        case "toast": toast("Build finished", "0 errors, 2 warnings", icon: "checkmark.circle.fill", tone: "green", ms: 6000)
        case "volume": show(HudSpec(layout: "progress", key: "volume", icon: "speaker.wave.2.fill", tone: "fg", value: 0.62, valueText: "62%", durationMs: 6000))
        case "track": media.demo(); show(HudSpec(layout: "track", key: "track", title: media.title, body: media.artist, icon: "music.note", durationMs: 6000))
        case "activity": _ = activities.upsert(id: "demo", payload: ["title": "Building", "subtitle": "cornerstone-island", "progress": 0.4, "icon": "hammer.fill", "color": "green"], now: t)
        case "timer": clocks.startTimer(seconds: 1500, label: "Focus", now: t)
        case "stopwatch": if !clocks.stopwatchRunning { clocks.toggleStopwatch(now: t) }
        case "media": media.demo(); expand("media")
        case "jarvis": jarvis.demo(); openPanel("jarvis")
        case "home": expand()
        case "calendar": openPanel("calendar")
        case "outputs": openPanel("outputs")
        case "two": media.demo(); clocks.startTimer(seconds: 1500, label: "Focus", now: t)
        case "clear":
            hud.clear(); clocks.cancelTimer(); clocks.resetStopwatch(); media.clear(); jarvis.reset(); collapse()
            activities.all.forEach { _ = activities.end(id: $0.id) }
        default: return "error: demo " + Island.demos.joined(separator: "|")
        }
        afterChange()
        return "ok"
    }
}

extension Media {
    private static var started = false
    func startOnce() {
        guard !Media.started else { return }
        Media.started = true
        start()
    }

    func demo() {
        player = "Music"; title = "Midnight City"; artist = "M83"; album = "Hurry Up, We're Dreaming"
        duration = 244; playing = true
    }
}

extension Jarvis {
    func demo() {
        question = "What's on my calendar this afternoon?"
        reply = "You have a design review at two, then you're clear until the five o'clock call with the Cornerstone team."
        turns = 1
    }
}

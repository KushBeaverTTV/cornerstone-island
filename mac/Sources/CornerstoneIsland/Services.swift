import AppKit
import AudioToolbox
import CoreAudio
import CoreMediaIO
import EventKit
import IOBluetooth
import IOKit.ps
import IslandCore

// Everything here only reads from the system, through public APIs. Nothing changes a system setting
// except the two things the user presses: the output picker and the music controls.

/// Battery level and charging.
final class Power: ObservableObject {
    @Published var present = false
    @Published var level = 0.0
    @Published var charging = false
    var low: Bool { present && !charging && level <= 0.2 }
    /// Called when it changes, with what it was before.
    var onChange: ((_ wasCharging: Bool, _ wasLow: Bool) -> Void)?
    private var started = false

    func start() {
        read()
        started = true
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<Power>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { me.read() }
        }, ctx)
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source.takeRetainedValue(), .defaultMode) }
    }

    func read() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() else { return }
        for item in list as NSArray {
            let ps = item as CFTypeRef
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int, let top = d[kIOPSMaxCapacityKey] as? Int, top > 0 else { continue }
            let wasCharging = charging, wasLow = low
            present = true
            level = Format.clamp01(Double(cur) / Double(top))
            charging = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            if started && (wasCharging != charging || wasLow != low) { onChange?(wasCharging, wasLow) }
            return
        }
    }
}

struct AudioOutput: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
}

/// Output volume and the list of outputs.
final class Sound: ObservableObject {
    @Published var volume = 0.0
    @Published var muted = false
    @Published var outputs: [AudioOutput] = []
    @Published var current: AudioDeviceID = 0
    var onVolume: (() -> Void)?
    var onOutput: (() -> Void)?

    private var watched: AudioDeviceID = 0
    private lazy var volumeBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readVolume(notify: true) }
    private lazy var deviceBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readDevice(notify: true) }
    private lazy var listBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readOutputs() }
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static var volumeAddress: AudioObjectPropertyAddress { address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput) }
    private static var muteAddress: AudioObjectPropertyAddress { address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput) }

    static func number<T>(_ id: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ zero: T) -> T? {
        var a = addr, value = zero, size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(id, &a), AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func name(_ id: AudioObjectID) -> String {
        var a = address(kAudioObjectPropertyName), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr, let value else { return "" }
        return value.takeRetainedValue() as String
    }

    func start() {
        var dev = Sound.address(kAudioHardwarePropertyDefaultOutputDevice), list = Sound.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(Sound.system, &dev, DispatchQueue.main, deviceBlock)
        AudioObjectAddPropertyListenerBlock(Sound.system, &list, DispatchQueue.main, listBlock)
        readOutputs()
        readDevice(notify: false)
    }

    private func readDevice(notify: Bool) {
        let id = Sound.number(Sound.system, Sound.address(kAudioHardwarePropertyDefaultOutputDevice), AudioDeviceID(0)) ?? 0
        guard id != watched else { return }
        var vol = Sound.volumeAddress, mute = Sound.muteAddress
        if watched != 0 {
            AudioObjectRemovePropertyListenerBlock(watched, &vol, DispatchQueue.main, volumeBlock)
            AudioObjectRemovePropertyListenerBlock(watched, &mute, DispatchQueue.main, volumeBlock)
        }
        watched = id
        current = id
        if id != 0 {
            AudioObjectAddPropertyListenerBlock(id, &vol, DispatchQueue.main, volumeBlock)
            AudioObjectAddPropertyListenerBlock(id, &mute, DispatchQueue.main, volumeBlock)
        }
        readVolume(notify: false)
        if notify { onOutput?() }
    }

    private func readVolume(notify: Bool) {
        guard watched != 0 else { return }
        let v = Double(Sound.number(watched, Sound.volumeAddress, Float32(0)) ?? 0)
        let m = (Sound.number(watched, Sound.muteAddress, UInt32(0)) ?? 0) != 0
        guard abs(v - volume) > 0.001 || m != muted else { return }
        volume = v; muted = m
        if notify { onVolume?() }
    }

    func readOutputs() {
        var a = Sound.address(kAudioHardwarePropertyDevices), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(Sound.system, &a, 0, nil, &size) == noErr, size > 0 else { outputs = []; return }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(Sound.system, &a, 0, nil, &size, &ids) == noErr else { return }
        outputs = ids.compactMap { id in
            var streams = Sound.address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput), n = UInt32(0)
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &n) == noErr, n > 0 else { return nil }
            let name = Sound.name(id)
            return name.isEmpty ? nil : AudioOutput(id: id, name: name)
        }
    }

    var currentName: String { outputs.first { $0.id == current }?.name ?? "" }

    /// The output picker: makes `id` the Mac's sound output, the same as choosing it in Control Centre.
    func choose(_ id: AudioDeviceID) {
        var a = Sound.address(kAudioHardwarePropertyDefaultOutputDevice), value = id
        AudioObjectSetPropertyData(Sound.system, &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &value)
    }
}

/// Whether any app is using the microphone or the camera.
final class Privacy: ObservableObject {
    @Published var micInUse = false
    @Published var cameraInUse = false

    func poll() {
        let mic = Privacy.micRunning(), cam = Privacy.cameraRunning()
        if mic != micInUse { micInUse = mic }
        if cam != cameraInUse { cameraInUse = cam }
    }

    static func micRunning() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let id = Sound.number(system, Sound.address(kAudioHardwarePropertyDefaultInputDevice), AudioDeviceID(0)), id != 0 else { return false }
        return (Sound.number(id, Sound.address(kAudioDevicePropertyDeviceIsRunningSomewhere), UInt32(0)) ?? 0) != 0
    }

    static func cameraRunning() -> Bool {
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                          mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                          mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size = UInt32(0), used = UInt32(0)
        guard CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) == 0 else { return false }
        var running = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        for id in ids {
            var value = UInt32(0), got = UInt32(0)
            if CMIOObjectGetPropertyData(id, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &value) == 0, value != 0 { return true }
        }
        return false
    }
}

/// What Music or Spotify is playing. Track changes arrive as notifications those apps post themselves, which
/// needs no permission; the artwork, the position and the controls go through AppleScript, which macOS asks about once per app.
final class Media: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var playing = false
    @Published var duration = 0.0
    @Published var art: NSImage?
    /// "Music" or "Spotify"; empty when nothing has played.
    @Published var player = ""
    /// When it last stopped playing, for the linger.
    private(set) var stoppedAt = Date.distantPast
    private var position = 0.0
    private var positionAt = Date()
    private var artKey = ""
    private var asking = false
    var onTrack: (() -> Void)?

    static let bundles = ["Music": "com.apple.Music", "Spotify": "com.spotify.client"]

    var hasTrack: Bool { !title.isEmpty }
    func position(now: Date) -> Double {
        let p = position + (playing ? now.timeIntervalSince(positionAt) : 0)
        return duration > 0 ? min(duration, max(0, p)) : max(0, p)
    }

    static func running(_ player: String) -> Bool {
        guard let id = bundles[player] else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main) { [weak self] n in self?.heard("Music", n.userInfo) }
        center.addObserver(forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] n in self?.heard("Spotify", n.userInfo) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let self, let id = app?.bundleIdentifier, Media.bundles[self.player] == id else { return }
            self.clear()
        }
        for p in ["Spotify", "Music"] where Media.running(p) { refresh(p) }
    }

    func clear() {
        title = ""; artist = ""; album = ""; playing = false; duration = 0; art = nil; artKey = ""; player = ""
    }

    private func heard(_ from: String, _ info: [AnyHashable: Any]?) {
        let state = (info?["Player State"] as? String ?? "").lowercased()
        // A second player reporting "paused" must not take over from the one that is playing.
        if from != player && playing && state != "playing" { return }
        if state == "stopped" || (info?["Name"] as? String ?? "").isEmpty {
            if from == player { setPlaying(false); if state == "stopped" { clear() } }
            return
        }
        let newTitle = info?["Name"] as? String ?? ""
        let changed = newTitle != title || from != player
        player = from
        title = newTitle
        artist = info?["Artist"] as? String ?? ""
        album = info?["Album"] as? String ?? ""
        let ms = (info?["Total Time"] as? NSNumber)?.doubleValue ?? (info?["Duration"] as? NSNumber)?.doubleValue ?? 0
        if ms > 0 { duration = ms / 1000 }
        if let p = (info?["Playback Position"] as? NSNumber)?.doubleValue { position = p; positionAt = Date() }
        else if changed { position = 0; positionAt = Date() }
        setPlaying(state == "playing")
        if changed { art = nil; artKey = ""; if playing { onTrack?() } }
        refresh(from)
    }

    private func setPlaying(_ on: Bool) {
        guard on != playing else { return }
        position = position(now: Date()); positionAt = Date()
        playing = on
        if !on { stoppedAt = Date() }
    }

    static func osascript(_ source: String, done: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            let out = Pipe()
            p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
            var text: String?
            do {
                try p.run()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                if p.terminationStatus == 0 { text = String(decoding: data, as: UTF8.self) }
            } catch {}
            DispatchQueue.main.async { done(text) }
        }
    }

    /// Asks the player for the position and the artwork. Only ever talks to an app that is already open, so it never launches one.
    func refresh(_ from: String? = nil) {
        let who = from ?? player
        guard !asking, Media.running(who) else { return }
        let artFile = Paths.support.appendingPathComponent("artwork").path
        let track = who == "Spotify"
            ? "set art to artwork url of t\nset len to (duration of t) / 1000"
            : "set art to \"\"\ntry\nset d to raw data of artwork 1 of t\nset f to open for access (POSIX file \"\(artFile)\") with write permission\nset eof f to 0\nwrite d to f\nclose access f\nset art to \"\(artFile)\"\nend try\nset len to duration of t"
        let script = """
        tell application "\(who)"
        if player state is stopped then return "stopped"
        set t to current track
        \(track)
        return (player state as text) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (len as text) & linefeed & (player position as text) & linefeed & art
        end tell
        """
        asking = true
        Media.osascript(script) { [weak self] text in
            guard let self else { return }
            self.asking = false
            guard let lines = text?.trimmingCharacters(in: .newlines).components(separatedBy: "\n"), lines.count >= 7 else { return }
            if self.playing && self.player != who && lines[0] != "playing" { return }
            func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
            self.player = who
            self.title = lines[1]; self.artist = lines[2]; self.album = lines[3]
            self.duration = num(lines[4])
            self.position = num(lines[5]); self.positionAt = Date()
            self.setPlaying(lines[0] == "playing")
            self.loadArt(lines[6], key: who + lines[1] + lines[3])
        }
    }

    private func loadArt(_ source: String, key: String) {
        guard key != artKey, !source.isEmpty else { return }
        artKey = key
        if source.hasPrefix("http"), let url = URL(string: source) {
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let image = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self?.artKey == key { self?.art = image } }
            }.resume()
        } else if let data = try? Data(contentsOf: URL(fileURLWithPath: source)) {
            art = NSImage(data: data)
        }
    }

    /// "playpause", "next track" or "previous track".
    func control(_ verb: String) {
        guard Media.running(player), ["playpause", "next track", "previous track"].contains(verb) else { return }
        Media.osascript("tell application \"\(player)\" to \(verb)") { [weak self] _ in self?.refresh() }
    }
}

struct Meeting: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let place: String
}

/// Today's and tomorrow's events. Reads only, and only after the user allows it from the island or Settings.
final class CalendarService: ObservableObject {
    @Published var allowed = false
    @Published var upcoming: [Meeting] = []
    @Published var allDay: [String] = []
    private let store = EKEventStore()
    private var watching = false

    func start() {
        allowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        if allowed { watch(); reload() }
    }

    func ask() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.allowed = granted
                if granted { self.watch(); self.reload() }
            }
        }
    }

    private func watch() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.reload() }
    }

    func reload() {
        guard allowed else { return }
        let now = Date()
        let startOfDay = Calendar.current.startOfDay(for: now)
        let events = store.events(matching: store.predicateForEvents(withStart: startOfDay, end: startOfDay.addingTimeInterval(2 * 86400), calendars: nil))
        allDay = events.filter { $0.isAllDay && $0.startDate <= now && $0.endDate > now }.compactMap(\.title)
        upcoming = events.filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { Meeting(id: ($0.eventIdentifier ?? "") + String($0.startDate.timeIntervalSince1970), title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate, place: $0.location ?? "") }
    }

    /// The next event that has not started, or the one going on.
    func next(now: Date) -> Meeting? { upcoming.first { $0.end > now } }
}

/// Toasts when a Bluetooth device connects or disconnects. Off until switched on, because macOS asks for Bluetooth permission.
final class Bluetooth: NSObject {
    var onEvent: ((_ name: String, _ connected: Bool) -> Void)?
    private var connectNote: IOBluetoothUserNotification?
    private var watched: [String: IOBluetoothUserNotification] = [:]
    private var startedAt = Date()

    func start() {
        guard connectNote == nil else { return }
        startedAt = Date()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }

    func stop() {
        connectNote?.unregister(); connectNote = nil
        watched.values.forEach { $0.unregister() }
        watched = [:]
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let key = device.addressString ?? device.name ?? ""
        if watched[key] == nil {
            watched[key] = device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        }
        // Devices already connected are reported at start; those are not news.
        if Date().timeIntervalSince(startedAt) > 3 { onEvent?(device.name ?? "Bluetooth device", true) }
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let key = device.addressString ?? device.name ?? ""
        watched[key]?.unregister(); watched[key] = nil
        onEvent?(device.name ?? "Bluetooth device", false)
    }
}

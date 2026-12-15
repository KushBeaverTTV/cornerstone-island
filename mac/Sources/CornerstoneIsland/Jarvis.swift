import AppKit
import AVFoundation
import Carbon.HIToolbox
import IslandCore
import Speech

/// Turns the microphone into text with Apple's speech recognition, on the Mac itself when the Mac supports it.
final class SpeechListener {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var session = 0
    private(set) var running = false

    var onText: ((String) -> Void)?
    var onLevel: ((Double) -> Void)?
    /// The session ended by itself (an error, or the recognizer's time limit).
    var onEnd: (() -> Void)?

    static func recognizer() -> SFSpeechRecognizer? {
        let r = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) ?? SFSpeechRecognizer()
        return r?.isAvailable == true ? r : nil
    }
    static var onDevice: Bool { recognizer()?.supportsOnDeviceRecognition == true }

    /// Asks for the microphone and speech recognition once; true when both are allowed.
    static func permit(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { mic in
            guard mic else { DispatchQueue.main.async { done(false) }; return }
            SFSpeechRecognizer.requestAuthorization { status in DispatchQueue.main.async { done(status == .authorized) } }
        }
    }
    static var permitted: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized && SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    /// False when the microphone or the recognizer could not start.
    func start(onDeviceOnly: Bool) -> Bool {
        stop()
        guard let recognizer = SpeechListener.recognizer() else { return false }
        if onDeviceOnly && !recognizer.supportsOnDeviceRecognition { return false }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        session += 1
        let mine = session
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            req.append(buffer)
            guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
            let level = Double(min(1, (sum / Float(buffer.frameLength)).squareRoot() * 8))
            DispatchQueue.main.async { if self?.session == mine { self?.onLevel?(level) } }
        }
        engine.prepare()
        do { try engine.start() } catch { input.removeTap(onBus: 0); return false }
        request = req
        running = true
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let ended = error != nil || result?.isFinal == true
            DispatchQueue.main.async {
                guard let self, self.session == mine else { return }
                if let text { self.onText?(text) }
                if ended { self.stop(); self.onEnd?() }
            }
        }
        return true
    }

    func stop() {
        guard running else { return }
        running = false
        session += 1
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio(); request = nil
        task?.cancel(); task = nil
    }
}

/// Jarvis: listens, asks the chosen agent, shows the reply as it streams, and reads it out.
@MainActor
final class Jarvis: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    enum Phase { case idle, waking, listening, thinking, speaking }

    @Published var phase = Phase.idle
    @Published var heard = ""
    @Published var question = ""
    @Published var reply = ""
    @Published var statusLine = ""
    @Published var error = ""
    @Published var level = 0.0
    @Published var turns = 0
    @Published var conversation = ""
    @Published var agents: [Agent] = Agents.load()
    private(set) var startedAt = Date()

    var settings: () -> Settings = { Settings() }
    /// Something worth opening the island for happened (a reply arrived, or an error).
    var onReply: (() -> Void)?

    private let listener = SpeechListener()
    private let voice = AVSpeechSynthesizer()
    private var process: Process?
    private var run = 0
    private var stream = AgentStream(format: "text")
    private var errors = ""
    private var lastHeardAt = Date()
    private var wakeStartedAt = Date()
    private var viaWake = false

    var listening: Bool { phase == .listening }
    var thinking: Bool { phase == .thinking }
    var speaking: Bool { phase == .speaking }
    /// Shown on the island as a live activity.
    var active: Bool { phase == .listening || phase == .thinking || phase == .speaking }
    /// Jarvis itself has the microphone open, so "microphone in use" would only be reporting the island.
    var micOpen: Bool { phase == .listening || phase == .waking }

    var agent: Agent? {
        let id = settings().string("jarvisAgent")
        return agents.first { $0.id == id } ?? agents.first
    }
    func elapsed(now: Date) -> String { Format.clock(now.timeIntervalSince(startedAt)) }

    override init() {
        super.init()
        voice.delegate = self
        listener.onText = { [weak self] t in Task { @MainActor in self?.hear(t) } }
        listener.onLevel = { [weak self] l in Task { @MainActor in self?.level = l } }
        listener.onEnd = { [weak self] in Task { @MainActor in self?.listenerEnded() } }
    }

    func saveAgents() { Agents.save(agents) }

    // MARK: Listening

    func listen() {
        if phase == .listening { finishListening(); return }
        guard SpeechListener.permitted else {
            SpeechListener.permit { [weak self] ok in
                Task { @MainActor in
                    if ok { self?.listen() } else { self?.fail("Jarvis needs the microphone and speech recognition. Allow both in System Settings → Privacy & Security.") }
                }
            }
            return
        }
        stopWork()
        viaWake = false
        beginListening()
        if !listener.start(onDeviceOnly: false) { fail("Could not start the microphone.") }
    }

    private func beginListening() {
        heard = ""; error = ""; level = 0
        startedAt = Date(); lastHeardAt = Date()
        phase = .listening
    }

    private func hear(_ text: String) {
        if phase == .waking {
            guard let rest = JarvisText.afterWake(text) else { return }
            viaWake = true
            stopSpeaking()
            beginListening()
            heard = rest
            return
        }
        guard phase == .listening else { return }
        let t = viaWake ? (JarvisText.afterWake(text) ?? text) : text
        if t != heard { heard = t; lastHeardAt = Date() }
    }

    private func listenerEnded() {
        if phase == .listening { finishListening() }
        else if phase == .waking { phase = .idle }
    }

    private func finishListening() {
        guard phase == .listening else { return }
        listener.stop()
        level = 0
        let text = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .idle
        if text.isEmpty { statusLine = "Didn't catch that" } else { ask(text) }
    }

    /// Called every second: ends a take after a pause, and keeps the wake word listening.
    func tick(now: Date) {
        if phase == .listening {
            let quiet = now.timeIntervalSince(lastHeardAt)
            if (!heard.isEmpty && quiet > 1.6) || (heard.isEmpty && quiet > 8) || now.timeIntervalSince(startedAt) > 55 { finishListening() }
        }
        guard settings().bool("jarvis"), settings().bool("jarvisWake") else {
            if phase == .waking { listener.stop(); phase = .idle }
            return
        }
        // The recognizer's sessions are limited to about a minute, so the wake word listens in fresh ones.
        if phase == .waking && now.timeIntervalSince(wakeStartedAt) > 45 { listener.stop(); phase = .idle }
        if phase == .idle && SpeechListener.permitted && now.timeIntervalSince(wakeStartedAt) > 1 {
            wakeStartedAt = now
            // The wake word never leaves the Mac: without on-device recognition it stays off.
            if listener.start(onDeviceOnly: true) { phase = .waking }
        }
    }

    // MARK: Asking

    func ask(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        stopWork()
        guard let agent else { fail("No agent is set up. Open Settings → Jarvis."); return }
        guard let path = Agents.locate(agent.command) else {
            fail("\(agent.name) is not installed on this Mac. Open Settings → Jarvis to set it up."); return
        }
        question = q; reply = ""; error = ""; errors = ""
        statusLine = "Thinking…"
        startedAt = Date()
        phase = .thinking
        stream = AgentStream(format: agent.format)
        run += 1
        let mine = run
        let prompt = (conversation.isEmpty ? JarvisText.framing : "") + q
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = agent.invocation(prompt: prompt, conversation: conversation, acts: settings().bool("jarvisActs"))
        p.currentDirectoryURL = URL(fileURLWithPath: Jarvis.folder(settings()), isDirectory: true)
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = (Agents.searchFolders() + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        p.environment = env
        let out = Pipe(), err = Pipe()
        p.standardOutput = out; p.standardError = err; p.standardInput = FileHandle.nullDevice
        err.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            let s = String(decoding: d, as: UTF8.self)
            Task { @MainActor [weak self] in if self?.run == mine { self?.errors = String(((self?.errors ?? "") + s).suffix(2000)) } }
        }
        out.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty {
                h.readabilityHandler = nil
                p.waitUntilExit()
                let code = p.terminationStatus
                Task { @MainActor [weak self] in self?.finished(mine, code: code) }
                return
            }
            let s = String(decoding: d, as: UTF8.self)
            Task { @MainActor [weak self] in self?.received(mine, s) }
        }
        do { try p.run() } catch {
            out.fileHandleForReading.readabilityHandler = nil; err.fileHandleForReading.readabilityHandler = nil
            fail("Could not start \(agent.name): \(error.localizedDescription)"); return
        }
        process = p
    }

    static func folder(_ s: Settings) -> String {
        let chosen = (s.string("jarvisFolder") as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if !chosen.isEmpty, FileManager.default.fileExists(atPath: chosen, isDirectory: &isDir), isDir.boolValue { return chosen }
        return NSHomeDirectory()
    }

    private func received(_ id: Int, _ chunk: String) {
        guard id == run, phase == .thinking else { return }
        stream.feed(chunk)
        if !stream.conversation.isEmpty { conversation = stream.conversation }
        if !stream.status.isEmpty { statusLine = stream.status }
        let t = stream.text
        if !t.isEmpty && t != reply { reply = t }
    }

    private func finished(_ id: Int, code: Int32) {
        guard id == run, phase == .thinking else { return }
        process = nil
        stream.finish()
        if !stream.conversation.isEmpty { conversation = stream.conversation }
        let text = stream.text
        if !stream.error.isEmpty || (code != 0 && text.isEmpty) || text.isEmpty {
            let detail = !stream.error.isEmpty ? stream.error : errors.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = agent?.name ?? "The agent"
            fail(detail.isEmpty ? "\(name) gave no reply. It may need signing in: open Settings → Jarvis." : "\(name): \(Format.clip(detail, 300))")
            return
        }
        reply = text
        turns += 1
        statusLine = ""
        phase = .idle
        onReply?()
        if settings().bool("jarvisSpeak") { speak(text) }
    }

    private func fail(_ message: String) {
        listener.stop()
        process = nil
        phase = .idle
        level = 0
        statusLine = ""
        error = message
        onReply?()
    }

    // MARK: Speaking

    func speak(_ text: String) {
        let spoken = JarvisText.forSpeech(text)
        guard !spoken.isEmpty else { return }
        let u = AVSpeechUtterance(string: spoken)
        u.voice = Jarvis.voice(settings().string("jarvisVoice"))
        phase = .speaking
        voice.speak(u)
    }

    /// The chosen voice, else the best British English one installed.
    static func voice(_ id: String) -> AVSpeechSynthesisVoice? {
        if !id.isEmpty, let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        let british = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-GB" }
        return british.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-GB")
    }

    private func stopSpeaking() {
        if voice.isSpeaking { voice.stopSpeaking(at: .immediate) }
        if phase == .speaking { phase = .idle }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.phase == .speaking { self.phase = .idle } }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.phase == .speaking { self.phase = .idle } }
    }

    // MARK: Controls

    private func stopWork() {
        run += 1
        if let p = process, p.isRunning { p.terminate() }
        process = nil
        listener.stop()
        stopSpeaking()
        level = 0
        phase = .idle
    }

    func stop() { stopWork(); statusLine = "" }

    /// Starts a new conversation.
    func reset() {
        stop()
        conversation = ""; turns = 0; reply = ""; question = ""; error = ""; heard = ""
    }

    /// Opens the same conversation in Terminal, for when a reply needs more than the island.
    func openInTerminal() {
        guard let agent, let path = Agents.locate(agent.command) else { return }
        var args: [String] = []
        if !conversation.isEmpty { args = agent.terminalArguments.map { $0.replacingOccurrences(of: "{conversation}", with: conversation) } }
        Terminal.run(([path] + args).map(Terminal.quote).joined(separator: " "), folder: Jarvis.folder(settings()))
    }
}

/// Runs a command in a Terminal window the user can see, by opening a small script. Needs no permission.
enum Terminal {
    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    static func run(_ command: String, folder: String = NSHomeDirectory()) {
        let dir = Paths.support.appendingPathComponent("run", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("island.command")
        let path = Agents.searchFolders().joined(separator: ":")
        let script = "#!/bin/zsh\nexport PATH=\"\(path):$PATH\"\ncd \(quote(folder))\n\(command)\n"
        do {
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
        } catch {}
    }
}

/// A system-wide shortcut registered with macOS, which needs no Accessibility permission.
final class Hotkey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: (() -> Void)?

    func set(_ name: String) {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        let key: Int
        switch name {
        case "ctrl-opt-j": key = kVK_ANSI_J
        case "ctrl-opt-space": key = kVK_Space
        default: return
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
                guard let ctx else { return noErr }
                let me = Unmanaged<Hotkey>.fromOpaque(ctx).takeUnretainedValue()
                DispatchQueue.main.async { me.onPress?() }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        let id = EventHotKeyID(signature: OSType(0x43534A56), id: 1)
        RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}

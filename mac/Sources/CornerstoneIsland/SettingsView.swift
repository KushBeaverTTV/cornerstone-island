import AppKit
import AVFoundation
import IslandCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var island: Island
    @ObservedObject var jarvis: Jarvis
    @State var tab: String
    @State private var setup: Agent?
    @State private var editing: Agent?
    @State private var note = ""

    private func flag(_ key: String) -> Binding<Bool> { Binding(get: { island.settings.bool(key) }, set: { island.set(key, $0) }) }
    private func text(_ key: String) -> Binding<String> { Binding(get: { island.settings.string(key) }, set: { island.set(key, $0) }) }
    private func number(_ key: String, _ lo: Double, _ hi: Double) -> Binding<Double> {
        Binding(get: { island.settings.number(key, min: lo, max: hi) }, set: { island.set(key, $0) })
    }

    var body: some View {
        TabView(selection: $tab) {
            general.tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            activities.tabItem { Label("Island", systemImage: "capsule") }.tag("island")
            jarvisTab.tabItem { Label("Jarvis", systemImage: "sparkle") }.tag("jarvis")
            scripting.tabItem { Label("Scripting", systemImage: "terminal") }.tag("scripting")
        }
        .frame(width: 620, height: 560)
        .sheet(item: $setup) { agent in
            AgentSetup(agent: agent, jarvis: jarvis) { use in
                if use { island.set("jarvisAgent", agent.id) }
                setup = nil
            }
        }
        .sheet(item: $editing) { agent in
            AgentEditor(agent: agent, isNew: !jarvis.agents.contains { $0.id == agent.id }) { saved in
                editing = nil
                guard let saved else { return }
                if let i = jarvis.agents.firstIndex(where: { $0.id == saved.id }) { jarvis.agents[i] = saved } else { jarvis.agents.append(saved) }
                jarvis.saveAgents()
                setup = saved
            }
        }
    }

    private var general: some View {
        Form {
            Section("Where it lives") {
                Picker("Style", selection: text("style")) {
                    Text("Island at the top of the screen").tag("island")
                    Text("Menu bar pill that opens downward").tag("menubar")
                }
                Picker("Color", selection: text("background")) {
                    Text("Black, like a notch").tag("black")
                    Text("Follow light and dark").tag("system")
                }
                Picker("Screen", selection: text("screen")) {
                    Text("Main display").tag("main")
                    Text("The display the pointer is on").tag("pointer")
                }
                HStack {
                    Text("Size")
                    Slider(value: number("scale", 0.6, 2), in: 0.8...1.6, step: 0.05)
                    Text("\(Int((island.settings.scale * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
            }
            Section("When nothing is happening") {
                Picker("Island", selection: text("idle")) {
                    Text("Show a small pill").tag("pill")
                    Text("Hide until something happens").tag("hidden")
                }
                Picker("Pill shows", selection: text("idleFace")) {
                    Text("Time, date, battery and next meeting in turn").tag("ticker")
                    Text("The time").tag("clock")
                    Text("Nothing").tag("none")
                }
                Toggle("Open when the pointer is over it", isOn: flag("expandOnHover"))
                Toggle("12-hour clock", isOn: flag("twelveHour"))
            }
            Section {
                Toggle("Open at login", isOn: Binding(get: { island.settings.bool("launchAtLogin") }, set: { note = island.setLaunchAtLogin($0) }))
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.orange) }
                LabeledContent("Settings file") {
                    Button("Show in Finder") {
                        if !FileManager.default.fileExists(atPath: Paths.settings.path) { island.set("style", island.settings.string("style")) }
                        NSWorkspace.shared.activateFileViewerSelecting([Paths.settings])
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var activities: some View {
        Form {
            Section("Music") {
                Picker("Show what is playing", selection: text("mediaSource")) {
                    Text("From Music and Spotify").tag("apps")
                    Text("Off").tag("off")
                }
                Toggle("Show a card when the track changes", isOn: flag("trackChange"))
                Stepper("Keep a paused track for \(Int(island.settings.mediaLinger)) seconds", value: number("mediaLingerSeconds", 0, 3600), in: 0...600, step: 10)
                Text("macOS asks once before the island may control Music or Spotify. It never opens either app by itself.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Popups") {
                Toggle("Volume and sound output", isOn: flag("volume"))
                Toggle("Charging and low battery", isOn: flag("charging"))
                Toggle("Bluetooth devices connecting", isOn: flag("bluetooth"))
                Text("Bluetooth is off until you switch it on, because macOS then asks for Bluetooth permission.").font(.caption).foregroundStyle(.secondary)
            }
            Section("In use") {
                Toggle("Show when the microphone is in use", isOn: flag("mic"))
                Toggle("Show when the camera is in use", isOn: flag("camera"))
            }
            Section("Calendar and clocks") {
                Toggle("Show the next meeting", isOn: flag("calendar"))
                if island.settings.bool("calendar") {
                    LabeledContent("Calendar access") {
                        if island.calendar.allowed { Text("Allowed").foregroundStyle(.green) } else { Button("Allow…") { island.calendar.ask() } }
                    }
                    Stepper("Show it \(Int(island.settings.calendarLead)) minutes before", value: number("calendarLeadMinutes", 1, 1440), in: 1...120, step: 5)
                }
                Toggle("Play a sound when a timer ends", isOn: flag("timerSound"))
            }
        }
        .formStyle(.grouped)
    }

    private var jarvisTab: some View {
        Form {
            Section {
                Toggle("Jarvis", isOn: flag("jarvis"))
                Toggle("Show the Jarvis button beside the island", isOn: flag("jarvisOrb"))
                Picker("Shortcut to talk", selection: text("jarvisHotkey")) {
                    Text("Control + Option + J").tag("ctrl-opt-j")
                    Text("Control + Option + Space").tag("ctrl-opt-space")
                    Text("None").tag("off")
                }
            }
            Section("Agent") {
                Picker("Jarvis talks to", selection: text("jarvisAgent")) {
                    ForEach(jarvis.agents) { a in Text(a.name + (Agents.locate(a.command) == nil ? " (not installed)" : "")).tag(a.id) }
                }
                ForEach(jarvis.agents) { a in
                    HStack {
                        Image(systemName: Agents.locate(a.command) == nil ? "circle" : "checkmark.circle.fill")
                            .foregroundStyle(Agents.locate(a.command) == nil ? Color.secondary : Color.green)
                        VStack(alignment: .leading) {
                            Text(a.name)
                            Text(Agents.locate(a.command) ?? "Not found on this Mac").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Button("Set up…") { setup = a }
                        Button("Edit…") { editing = a }
                        if !Agents.builtIn.contains(where: { $0.id == a.id }) {
                            Button(role: .destructive) {
                                jarvis.agents.removeAll { $0.id == a.id }
                                jarvis.saveAgents()
                                if island.settings.string("jarvisAgent") == a.id { island.set("jarvisAgent", "antigravity") }
                            } label: { Image(systemName: "trash") }
                        }
                    }
                }
                Button("Add an agent…") {
                    editing = Agent(id: Agents.slug("agent", taken: jarvis.agents.map(\.id)), name: "", command: "", arguments: ["{prompt}"])
                }
                Toggle("Let the agent act without asking", isOn: flag("jarvisActs"))
                Text("Off: the agent runs with its own safety prompts, so it can answer but anything that needs approval is not done. On: it may run commands and change files on this Mac without asking.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Works in") {
                    HStack {
                        Text(Jarvis.folder(island.settings)).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                        Button("Choose…") {
                            let p = NSOpenPanel()
                            p.canChooseDirectories = true; p.canChooseFiles = false
                            if p.runModal() == .OK, let url = p.url { island.set("jarvisFolder", url.path) }
                        }
                    }
                }
            }
            Section("Voice") {
                Toggle("Read replies out loud", isOn: flag("jarvisSpeak"))
                Picker("Voice", selection: text("jarvisVoice")) {
                    Text("Best British voice installed").tag("")
                    ForEach(AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }, id: \.identifier) { v in
                        Text("\(v.name) (\(v.language))").tag(v.identifier)
                    }
                }
                Toggle("Listen for “Hey Jarvis”", isOn: flag("jarvisWake"))
                Text("Keeps the microphone open while the island runs, and macOS shows its orange dot. What it hears is recognized on this Mac and never sent anywhere. "
                     + (SpeechListener.onDevice ? "" : "This Mac has no on-device recognition for English yet, so the wake word cannot run."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var scripting: some View {
        let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/cornerstone-island").path
        let link = NSHomeDirectory() + "/.local/bin/cornerstone-island"
        return Form {
            Section("Command line tool") {
                Text("Scripts drive the island with the same commands as on Omarchy.").foregroundStyle(.secondary)
                LabeledContent("cornerstone-island") {
                    Button(FileManager.default.fileExists(atPath: link) ? "Installed in ~/.local/bin · Reinstall" : "Install in ~/.local/bin") {
                        do {
                            try FileManager.default.createDirectory(atPath: NSHomeDirectory() + "/.local/bin", withIntermediateDirectories: true)
                            try? FileManager.default.removeItem(atPath: link)
                            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: tool)
                            note = "Installed. If the command is not found, add ~/.local/bin to your PATH."
                        } catch { note = error.localizedDescription }
                    }
                }
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
                Text("""
                cornerstone-island toast "Build finished" "0 errors" checkmark.circle.fill green
                cornerstone-island activity build '{"title":"Building","progress":0.4}'
                cornerstone-island endActivity build "Done"
                cornerstone-island timer 25m "Focus"
                cornerstone-island jarvis ask "what's on today?"
                cornerstone-island set style menubar
                """)
                .font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            }
            Section("Try it") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], alignment: .leading) {
                    ForEach(Island.demos, id: \.self) { d in Button(d) { _ = island.demo(d) } }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// Runs an agent once and reports what came back.
enum AgentTest {
    static func run(_ agent: Agent, done: @escaping (_ reply: String, _ error: String) -> Void) {
        guard let path = Agents.locate(agent.command) else { done("", "\(agent.command) was not found."); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = agent.invocation(prompt: "Reply with the single word: ready", conversation: "", acts: false)
            p.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = (Agents.searchFolders() + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
            p.environment = env
            let out = Pipe(), err = Pipe()
            p.standardOutput = out; p.standardError = err; p.standardInput = FileHandle.nullDevice
            var stream = AgentStream(format: agent.format)
            var problem = ""
            do {
                try p.run()
                DispatchQueue.global().asyncAfter(deadline: .now() + 90) { if p.isRunning { p.terminate() } }
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
                stream.feed(String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
                stream.finish()
                p.waitUntilExit()
                group.wait()
                if !stream.error.isEmpty { problem = stream.error }
                else if stream.text.isEmpty {
                    let e = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    problem = e.isEmpty ? "No reply (exit code \(p.terminationStatus)). It may need signing in." : Format.clip(e, 400)
                }
            } catch { problem = error.localizedDescription }
            let reply = stream.text
            DispatchQueue.main.async { done(reply, problem) }
        }
    }
}

/// Walks through getting an agent working: installed, signed in, answering.
struct AgentSetup: View {
    let agent: Agent
    @ObservedObject var jarvis: Jarvis
    let done: (_ use: Bool) -> Void
    @State private var path: String?
    @State private var testing = false
    @State private var reply = ""
    @State private var problem = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Set up \(agent.name)").font(.title3.bold())
            step(1, "Install it", ok: path != nil) {
                if let path { Text(path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                else {
                    Text("“\(agent.command)” was not found on this Mac.").font(.caption).foregroundStyle(.secondary)
                    if !agent.install.isEmpty {
                        Text(agent.install).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        HStack {
                            Button("Install in Terminal") { Terminal.run(agent.install) }
                            Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(agent.install, forType: .string) }
                            Button("Check again") { path = Agents.locate(agent.command) }
                        }
                    } else { Button("Check again") { path = Agents.locate(agent.command) } }
                }
            }
            step(2, "Sign in", ok: !reply.isEmpty) {
                Text("Open it in Terminal once and sign in there. Close the Terminal window when it is done.").font(.caption).foregroundStyle(.secondary)
                Button("Open \(agent.name) in Terminal") { Terminal.run(agent.signIn.isEmpty ? agent.command : agent.signIn) }.disabled(path == nil)
            }
            step(3, "Test it", ok: !reply.isEmpty) {
                HStack {
                    Button(testing ? "Asking…" : "Ask it to say “ready”") {
                        testing = true; reply = ""; problem = ""
                        AgentTest.run(agent) { r, e in testing = false; reply = r; problem = e }
                    }
                    .disabled(path == nil || testing)
                    if testing { ProgressView().controlSize(.small) }
                }
                if !reply.isEmpty { Text("It answered: \(Format.clip(reply, 200))").font(.caption).foregroundStyle(.green) }
                if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            }
            HStack {
                Spacer()
                Button("Close") { done(false) }
                Button("Use \(agent.name)") { done(true) }.keyboardShortcut(.defaultAction).disabled(path == nil)
            }
        }
        .padding(22).frame(width: 480)
        .onAppear { path = Agents.locate(agent.command) }
    }

    private func step<Content: View>(_ n: Int, _ title: String, ok: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "\(n).circle").font(.title3).foregroundStyle(ok ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                content()
            }
        }
    }
}

/// Adds or changes an agent. Everything about an agent is data, so any command line agent can be plugged in.
struct AgentEditor: View {
    @State var agent: Agent
    let isNew: Bool
    let done: (Agent?) -> Void

    private func words(_ get: @escaping () -> [String], _ set: @escaping ([String]) -> Void) -> Binding<String> {
        Binding(get: { get().joined(separator: " ") }, set: { set($0.split(separator: " ").map(String.init)) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "Add an agent" : "Edit \(agent.name)").font(.title3.bold())
            Form {
                TextField("Name", text: $agent.name, prompt: Text("Hermes"))
                TextField("Command", text: $agent.command, prompt: Text("hermes, or a full path"))
                TextField("Arguments", text: words({ agent.arguments }, { agent.arguments = $0 }), prompt: Text("-p {prompt}"))
                TextField("To continue a conversation", text: words({ agent.resumeArguments }, { agent.resumeArguments = $0 }), prompt: Text("--conversation {conversation}"))
                TextField("To act without asking", text: words({ agent.actArguments }, { agent.actArguments = $0 }), prompt: Text("optional"))
                Picker("Its output is", selection: $agent.format) {
                    Text("Plain text").tag("text")
                    Text("Antigravity stream-json").tag("antigravity")
                }
                TextField("Install command", text: $agent.install, prompt: Text("optional"))
                TextField("Sign-in command", text: $agent.signIn, prompt: Text("optional; defaults to the command"))
            }
            Text("{prompt} is replaced by the question, as one argument. Arguments are separated by spaces.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }
                Button(isNew ? "Add" : "Save") {
                    var a = agent
                    a.name = a.name.trimmingCharacters(in: .whitespaces)
                    a.command = a.command.trimmingCharacters(in: .whitespaces)
                    if !a.arguments.contains(where: { $0.contains("{prompt}") }) { a.arguments.append("{prompt}") }
                    done(a)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(agent.name.trimmingCharacters(in: .whitespaces).isEmpty || agent.command.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22).frame(width: 520)
    }
}

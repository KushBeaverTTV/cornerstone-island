import Foundation

/// A command line agent Jarvis can talk to. Each is described by data, so swapping or adding one needs no code.
public struct Agent: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    /// The program's name (looked up in the usual folders) or its full path.
    public var command: String
    /// Arguments for one question. "{prompt}" is replaced by the question.
    public var arguments: [String]
    /// Added to continue a conversation; "{conversation}" is replaced by its id. Empty when the agent cannot.
    public var resumeArguments: [String]
    /// Added only when "Let the agent act without asking" is on.
    public var actArguments: [String]
    /// "antigravity" (its stream-json events) or "text" (whatever it prints is the reply).
    public var format: String
    /// Shown in the setup steps.
    public var install: String
    public var signIn: String
    /// Opens the same conversation in Terminal. "{conversation}" is replaced; empty when the agent cannot.
    public var terminalArguments: [String]

    public init(id: String, name: String, command: String, arguments: [String], resumeArguments: [String] = [], actArguments: [String] = [],
                format: String = "text", install: String = "", signIn: String = "", terminalArguments: [String] = []) {
        self.id = id; self.name = name; self.command = command; self.arguments = arguments; self.resumeArguments = resumeArguments
        self.actArguments = actArguments; self.format = format; self.install = install; self.signIn = signIn; self.terminalArguments = terminalArguments
    }

    /// The full argument list for one run.
    public func invocation(prompt: String, conversation: String, acts: Bool) -> [String] {
        var args = arguments.map { $0.replacingOccurrences(of: "{prompt}", with: prompt) }
        if acts { args += actArguments }
        if !conversation.isEmpty { args += resumeArguments.map { $0.replacingOccurrences(of: "{conversation}", with: conversation) } }
        return args
    }
}

public enum Agents {
    /// Antigravity is the default; the others are ready-made starting points that can be edited in Settings.
    public static let builtIn: [Agent] = [
        Agent(id: "antigravity", name: "Antigravity", command: "agy",
              arguments: ["--output-format", "stream-json", "--print={prompt}"],
              resumeArguments: ["--conversation", "{conversation}"],
              actArguments: ["--dangerously-skip-permissions"],
              format: "antigravity",
              install: "curl -fsSL https://antigravity.google/cli/install.sh | bash",
              signIn: "agy",
              terminalArguments: ["--resume", "{conversation}"]),
        Agent(id: "claude", name: "Claude Code", command: "claude", arguments: ["-p", "{prompt}"],
              actArguments: ["--dangerously-skip-permissions"], install: "npm install -g @anthropic-ai/claude-code", signIn: "claude"),
        Agent(id: "gemini", name: "Gemini CLI", command: "gemini", arguments: ["-p", "{prompt}"],
              install: "npm install -g @google/gemini-cli", signIn: "gemini"),
        Agent(id: "codex", name: "Codex", command: "codex", arguments: ["exec", "{prompt}"],
              install: "npm install -g @openai/codex", signIn: "codex"),
    ]

    /// Folders command line tools are installed into. Apps started from Finder do not get the shell's PATH.
    public static func searchFolders(home: String = NSHomeDirectory()) -> [String] {
        ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/bin", "\(home)/.npm-global/bin", "\(home)/.bun/bin", "/usr/bin"]
    }

    /// The full path of an agent's program, or nil when it is not installed.
    public static func locate(_ command: String, folders: [String] = searchFolders(), isExecutable: (String) -> Bool = FileManager.default.isExecutableFile) -> String? {
        if command.hasPrefix("/") { return isExecutable(command) ? command : nil }
        if command.isEmpty || command.contains("/") { return nil }
        return folders.map { "\($0)/\(command)" }.first(where: isExecutable)
    }

    /// The saved agents over the built-in ones: a saved agent with a built-in's id replaces it.
    public static func merged(saved: [Agent]) -> [Agent] {
        var out = builtIn.map { b in saved.first { $0.id == b.id } ?? b }
        out += saved.filter { s in !builtIn.contains { $0.id == s.id } }
        return out
    }

    public static func load(from url: URL = Paths.agents) -> [Agent] {
        guard let d = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([Agent].self, from: d) else { return builtIn }
        return merged(saved: saved)
    }

    public static func save(_ agents: [Agent], to url: URL = Paths.agents) {
        let changed = agents.filter { a in !builtIn.contains(a) }
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(changed) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: url, options: .atomic)
    }

    /// A safe id for a new agent from its name.
    public static func slug(_ name: String, taken: [String]) -> String {
        let base = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { if !($1 == "-" && $0.hasSuffix("-")) { $0.append($1) } }
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let root = base.isEmpty ? "agent" : base
        var id = root, n = 2
        while taken.contains(id) { id = "\(root)-\(n)"; n += 1 }
        return id
    }
}

/// Reads what an agent prints while it runs and keeps the reply so far.
public struct AgentStream {
    public let format: String
    public private(set) var reply = ""
    public private(set) var final = ""
    public private(set) var conversation = ""
    public private(set) var status = ""
    public private(set) var error = ""
    private var partial = ""

    public init(format: String) { self.format = format }

    /// The reply as it stands: the finished one when there is one, else what has streamed.
    public var text: String { (final.isEmpty ? reply : final).trimmingCharacters(in: .whitespacesAndNewlines) }

    public mutating func feed(_ chunk: String) {
        if format != "antigravity" { reply += chunk; status = "Responding…"; return }
        partial += chunk
        while let nl = partial.firstIndex(of: "\n") {
            let line = String(partial[..<nl]).trimmingCharacters(in: .whitespaces)
            partial = String(partial[partial.index(after: nl)...])
            if !line.isEmpty { event(line) }
        }
    }

    /// Call when the agent's output ends, for a last line with no newline.
    public mutating func finish() {
        let line = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        partial = ""
        if format == "antigravity" && !line.isEmpty { event(line) }
    }

    private mutating func event(_ line: String) {
        guard let ev = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return }
        switch ev["event"] as? String {
        case "init":
            if let id = ev["conversation_id"] as? String, !id.isEmpty { conversation = id }
        case "step_update":
            let su = ev["step_update"] as? [String: Any] ?? [:]
            if let id = su["conversation_id"] as? String, !id.isEmpty { conversation = id }
            if let delta = su["text_delta"] as? String, !delta.isEmpty {
                reply += delta; status = "Responding…"
            } else {
                let label = AgentStream.summarize(su["step_type"] as? String ?? "", tool: su["tool_name"] as? String ?? "")
                if !label.isEmpty { status = label }
            }
        case "result":
            let res = ev["result"] as? [String: Any] ?? [:]
            if let id = res["conversation_id"] as? String, !id.isEmpty { conversation = id }
            if let r = res["response"] as? String, !r.isEmpty { final = r }
            if let s = res["status"] as? String, s != "SUCCESS" { error = (res["error"] as? String) ?? s }
        default: break
        }
    }

    /// A short line for what the agent is doing.
    public static func summarize(_ stepType: String, tool: String = "") -> String {
        let st = (stepType + " " + tool).lowercased().trimmingCharacters(in: .whitespaces)
        if st.isEmpty || st.hasPrefix("user_input") || st.hasPrefix("checkpoint") { return "" }
        if st.contains("think") || st.contains("plan") { return "Thinking…" }
        if st.contains("command") || st.contains("shell") || st.contains("terminal") { return "Running command…" }
        if st.contains("search") || st.contains("grep") || st.contains("find") || st.contains("web") { return "Searching…" }
        if st.contains("read") || st.contains("view") || st.contains("list") { return "Checking files…" }
        if st.contains("write") || st.contains("edit") || st.contains("replace") { return "Making changes…" }
        if st.contains("agent_response") { return "Responding…" }
        return "Working…"
    }
}

public enum JarvisText {
    /// Put before the first question of a conversation.
    public static let framing = "[Cornerstone Jarvis: voice and quick-ask mode from the Mac's island. The user is speaking or quick-typing. "
        + "Respond concisely in 1-3 short, natural sentences unless asked for detail. Avoid markdown tables, raw file paths, or long code blocks in spoken answers.]\n\n"

    static func sub(_ s: String, _ pattern: String, _ with: String) -> String {
        s.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
    }

    /// Turns a markdown reply into clean spoken English, at most about 480 characters.
    public static func forSpeech(_ text: String) -> String {
        if text.isEmpty { return "" }
        var s = sub(text, "```[\\s\\S]*?```", " I've shown the code on screen. ")
        s = sub(s, "`([^`]+)`", "$1")
        s = sub(s, "\\[([^\\]]+)\\]\\([^)]+\\)", "$1")
        s = sub(s, "(https?|file)://\\S+", "")
        s = sub(s, "[*_#~>|]+", " ")
        s = sub(s, "\\s+", " ").trimmingCharacters(in: .whitespaces)
        guard s.count > 480 else { return s }
        let cut = String(s.prefix(480))
        let ends = [". ", "! ", "? "].compactMap { cut.range(of: $0, options: .backwards)?.lowerBound }.map { cut.distance(from: cut.startIndex, to: $0) }
        if let last = ends.max(), last > 120 { return String(cut.prefix(last + 1)) }
        return cut.trimmingCharacters(in: .whitespaces) + "."
    }

    /// The words after "hey jarvis" in what was heard, or nil when the wake words are not there.
    public static func afterWake(_ heard: String) -> String? {
        let t = heard.lowercased()
        guard let r = t.range(of: #"\b(hey|hay|a|ok|okay)[ ,]+jarvis\b[ ,.!?]*"#, options: .regularExpression) else { return nil }
        return String(heard[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

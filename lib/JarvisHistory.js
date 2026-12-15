.pragma library

// Pure helpers for Cornerstone Jarvis chat history, thread summaries, and
// timeline rendering. Kept dependency-free so QML unit tests verify every edge
// case directly.

var MAX_MESSAGES = 60
var MAX_THREADS = 20
var MAX_TEXT_CHARS = 16000

function sanitizeText(value, limit) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  var cap = limit > 0 ? limit : MAX_TEXT_CHARS
  if (s.length > cap) s = s.slice(0, cap - 1).trim() + "…"
  return s
}

function normalizeRole(role) {
  var r = String(role || "").toLowerCase()
  if (r === "user" || r === "assistant" || r === "error") return r
  return ""
}

function safeTimestamp(value, fallback) {
  var n = Number(value)
  if (isFinite(n) && n > 0) return n
  var fb = Number(fallback)
  return isFinite(fb) && fb > 0 ? fb : 0
}

// Turn a parsed state.json payload into a clean, bounded list of committed
// messages: [{ id, role, text, ts }]. Falls back cleanly to legacy
// { prompt, reply } payloads before a daemon upgrade/restart.
function normalizeHistory(data) {
  if (!data || typeof data !== "object") return []
  var out = []
  var raw = data.history
  if (Array.isArray(raw)) {
    if (raw.length === 0) return []
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i]
      if (!item || typeof item !== "object") continue
      var role = normalizeRole(item.role)
      var text = sanitizeText(item.text, MAX_TEXT_CHARS)
      if (!role || !text) continue
      out.push({
        id: sanitizeText(item.id, 96) || ("m-" + i + "-" + role),
        role: role,
        text: text,
        ts: safeTimestamp(item.ts, 0)
      })
    }
    return out.length > MAX_MESSAGES ? out.slice(out.length - MAX_MESSAGES) : out
  }

  // Legacy fallback (single-turn state without a history array).
  var prompt = sanitizeText(data.prompt, MAX_TEXT_CHARS)
  var reply = sanitizeText(data.reply, MAX_TEXT_CHARS)
  var phase = String(data.phase || "idle")
  var ts = safeTimestamp(data.updatedAt, data.startedAt)
  if (prompt) {
    out.push({ id: "legacy-user", role: "user", text: prompt, ts: safeTimestamp(data.startedAt, ts) })
  }
  if (reply && phase !== "thinking" && phase !== "transcribing") {
    out.push({ id: "legacy-assistant", role: "assistant", text: reply, ts: ts })
  }
  return out
}

// Deterministic fingerprint of a committed history list so QML only replaces
// the Repeater model when messages actually change (never during streaming or
// 150 ms busy polling).
function historySignature(list) {
  if (!Array.isArray(list) || list.length === 0) return ""
  var parts = new Array(list.length)
  for (var i = 0; i < list.length; i++) {
    var m = list[i]
    parts[i] = m.id + "|" + m.role + "|" + m.ts + "|" + m.text.length + "|" + m.text.slice(0, 24) + "|" + m.text.slice(-16)
  }
  return parts.join("\n")
}

// Normalize saved thread summaries from state.json for the Recent Chats list.
function normalizeThreads(data) {
  if (!data || typeof data !== "object" || !Array.isArray(data.threads)) return []
  var out = []
  var seen = {}
  for (var i = 0; i < data.threads.length; i++) {
    var t = data.threads[i]
    if (!t || typeof t !== "object") continue
    var id = sanitizeText(t.id, 96)
    if (!id || seen[id]) continue
    seen[id] = true
    var title = sanitizeText(t.title, 96) || "Untitled chat"
    var msgCount = Math.max(0, Math.floor(Number(t.messageCount) || 0))
    var turns = Math.max(0, Math.floor(Number(t.turnCount) || 0))
    out.push({
      id: id,
      conversationId: sanitizeText(t.conversationId, 128),
      title: title,
      createdAt: safeTimestamp(t.createdAt, 0),
      updatedAt: safeTimestamp(t.updatedAt, t.createdAt),
      turnCount: turns,
      messageCount: msgCount
    })
    if (out.length >= MAX_THREADS) break
  }
  return out
}

function threadsSignature(list) {
  if (!Array.isArray(list) || list.length === 0) return ""
  var parts = new Array(list.length)
  for (var i = 0; i < list.length; i++) {
    var t = list[i]
    parts[i] = t.id + "|" + t.updatedAt + "|" + t.turnCount + "|" + t.messageCount + "|" + t.title
  }
  return parts.join("\n")
}

// Keep the displayed turn count consistent with actual messages on screen.
function deriveTurnCount(history, reportedTurnCount) {
  if (!Array.isArray(history) || history.length === 0) return 0
  var assistantCount = 0
  var userCount = 0
  for (var i = 0; i < history.length; i++) {
    if (history[i].role === "assistant") assistantCount++
    else if (history[i].role === "user") userCount++
  }
  if (assistantCount > 0) return assistantCount
  if (userCount > 0) return userCount
  var rep = Math.max(0, Math.floor(Number(reportedTurnCount) || 0))
  return rep
}

// Build the ordered timeline shown in Jarvis Mini: committed history plus any
// active in-progress assistant stream or inline error card.
function buildTimeline(history, phase, streamingReply, statusLine, error) {
  var list = Array.isArray(history) ? history.slice() : []
  var p = String(phase || "idle")
  var stream = sanitizeText(streamingReply, MAX_TEXT_CHARS)
  var status = sanitizeText(statusLine, 120)
  var err = sanitizeText(error, 512)

  if (p === "transcribing" || p === "thinking") {
    list.push({
      id: "live-assistant",
      role: "assistant",
      text: stream,
      streaming: true,
      status: status || (p === "transcribing" ? "Transcribing…" : "Thinking…"),
      ts: 0
    })
  } else if (p === "error" && err) {
    var last = list.length > 0 ? list[list.length - 1] : null
    if (!last || last.role !== "error" || last.text !== err) {
      list.push({
        id: "live-error",
        role: "error",
        text: err,
        streaming: false,
        status: "",
        ts: 0
      })
    }
  }
  return list
}

function formatTime(tsSeconds, twelveHour) {
  var s = Number(tsSeconds) || 0
  if (s <= 0) return ""
  var d = new Date(s * 1000)
  if (isNaN(d.getTime())) return ""
  var h = d.getHours()
  var m = d.getMinutes()
  var mm = m < 10 ? "0" + m : String(m)
  if (twelveHour) {
    var suffix = h >= 12 ? "PM" : "AM"
    var h12 = h % 12
    if (h12 === 0) h12 = 12
    return h12 + ":" + mm + " " + suffix
  }
  var hh = h < 10 ? "0" + h : String(h)
  return hh + ":" + mm
}

var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function formatThreadTime(tsSeconds, nowMs, twelveHour) {
  var s = Number(tsSeconds) || 0
  if (s <= 0) return ""
  var d = new Date(s * 1000)
  if (isNaN(d.getTime())) return ""
  var now = new Date(nowMs > 0 ? nowMs : Date.now())
  var sameDay = d.getFullYear() === now.getFullYear()
    && d.getMonth() === now.getMonth()
    && d.getDate() === now.getDate()
  if (sameDay) return formatTime(s, twelveHour)
  var yest = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
  if (d.getFullYear() === yest.getFullYear()
      && d.getMonth() === yest.getMonth()
      && d.getDate() === yest.getDate()) {
    return "Yesterday"
  }
  return MONTHS[d.getMonth()] + " " + d.getDate()
}

function formatTranscript(history) {
  if (!Array.isArray(history) || history.length === 0) return ""
  var lines = []
  for (var i = 0; i < history.length; i++) {
    var m = history[i]
    if (!m || !m.text) continue
    var who = m.role === "user" ? "You" : (m.role === "error" ? "Jarvis (error)" : "Jarvis")
    lines.push(who + ":\n" + m.text)
  }
  return lines.join("\n\n")
}

function lastUserPrompt(history) {
  if (!Array.isArray(history)) return ""
  for (var i = history.length - 1; i >= 0; i--) {
    if (history[i] && history[i].role === "user" && history[i].text) return history[i].text
  }
  return ""
}

function userPromptHistory(history) {
  if (!Array.isArray(history)) return []
  var out = []
  for (var i = 0; i < history.length; i++) {
    if (history[i] && history[i].role === "user" && history[i].text) out.push(history[i].text)
  }
  return out
}

function escapeHtml(text) {
  return String(text === undefined || text === null ? "" : text)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
}

function formatInlineMarkdown(escaped, accentHex) {
  var accent = accentHex || "#7aa2f7"
  // Protect inline code spans first so bold/link regexes never touch them.
  var codeTokens = []
  var s = escaped.replace(/`([^`\n]+)`/g, function(_, code) {
    var idx = codeTokens.length
    codeTokens.push('<span style="font-family:monospace;background-color:rgba(255,255,255,0.09);"> ' + code + ' </span>')
    return "\u0001CODE" + idx + "\u0002"
  })
  // Markdown links: [label](https://... or file://...)
  s = s.replace(/\[([^\]]+)\]\(((?:https?|file):\/\/[^)\s]+)\)/g, function(_, label, url) {
    return '<a href="' + url + '" style="color:' + accent + ';text-decoration:none;">' + label + "</a>"
  })
  // Bold (**text**)
  s = s.replace(/\*\*([^*\n]+)\*\*/g, "<b>$1</b>")
  // Restore inline code spans
  s = s.replace(/\u0001CODE(\d+)\u0002/g, function(_, idx) {
    return codeTokens[Number(idx)] || ""
  })
  return s
}

// Safely render assistant markdown into Qt RichText. All raw HTML is escaped
// before formatting so arbitrary program output can never inject tags or images.
function formatRichText(text, accentHex, dimHex) {
  var raw = String(text === undefined || text === null ? "" : text)
  if (!raw) return ""
  var accent = accentHex || "#7aa2f7"
  var dim = dimHex || "#9aa5ce"
  var parts = raw.split(/```/)
  var html = []
  for (var i = 0; i < parts.length; i++) {
    if (i % 2 === 1) {
      // Fenced code block: strip optional language tag on first line
      var block = parts[i].replace(/^[a-zA-Z0-9_+-]*\r?\n/, "").replace(/\s+$/, "")
      html.push(
        '<div style="font-family:monospace;font-size:10px;background-color:rgba(0,0,0,0.28);margin:4px 0;padding:4px;">'
        + escapeHtml(block).replace(/\n/g, "<br/>")
        + "</div>"
      )
    } else {
      var lines = parts[i].split(/\r?\n/)
      var rendered = []
      for (var j = 0; j < lines.length; j++) {
        var ln = lines[j]
        if (/^---+$/.test(ln.trim())) {
          rendered.push('<span style="color:' + dim + ';">────────</span>')
          continue
        }
        var hm = ln.match(/^\s*#{1,4}\s+(.+)$/)
        if (hm) {
          rendered.push('<b style="color:' + accent + ';">' + formatInlineMarkdown(escapeHtml(hm[1]), accent) + "</b>")
          continue
        }
        var bm = ln.match(/^(\s*)[-*]\s+(.+)$/)
        if (bm) {
          var indent = bm[1].length >= 2 ? "&nbsp;&nbsp;" : ""
          rendered.push(indent + "• " + formatInlineMarkdown(escapeHtml(bm[2]), accent))
          continue
        }
        rendered.push(formatInlineMarkdown(escapeHtml(ln), accent))
      }
      html.push(rendered.join("<br/>"))
    }
  }
  return html.join("")
}

var SLASH_COMMANDS = [
  { cmd: "/gaming", desc: "Gaming Prep: reclaim AI VRAM & check rig", runNow: true },
  { cmd: "/stream", desc: "Stream Prep: Wave:3, storage, replay & GPU", runNow: true },
  { cmd: "/focus", desc: "Focus Mode: 25m timer + mute Discord", runNow: true },
  { cmd: "/pc", desc: "Live GPU, audio, rig & service status", runNow: true },
  { cmd: "/gpu", desc: "GPU VRAM, load & temperature", runNow: true },
  { cmd: "/gamemode", desc: "Toggle Game Mode (AI VRAM)", runNow: true },
  { cmd: "/reclaim", desc: "Free local AI VRAM immediately", runNow: true },
  { cmd: "/clip", desc: "Save 30s replay clip", runNow: true },
  { cmd: "/rec", desc: "Toggle screen recording", runNow: true },
  { cmd: "/output ", desc: "Switch audio output (headset|speakers|hdmi)", runNow: false },
  { cmd: "/vol ", desc: "Set volume 0-100 (e.g. /vol 60)", runNow: false },
  { cmd: "/mute", desc: "Mute audio output", runNow: true },
  { cmd: "/unmute", desc: "Unmute audio output", runNow: true },
  { cmd: "/play", desc: "Play / pause active media player", runNow: true },
  { cmd: "/next", desc: "Skip to next track / video", runNow: true },
  { cmd: "/prev", desc: "Previous track / video", runNow: true },
  { cmd: "/discord mute", desc: "Toggle Discord mic mute", runNow: true },
  { cmd: "/messages", desc: "Open Google Messages window", runNow: true },
  { cmd: "/texts", desc: "Read recent unread Google Messages texts", runNow: true },
  { cmd: "/text ", desc: "Draft & open Google Messages (copies draft)", runNow: false },
  { cmd: "/summon ", desc: "Focus an open window (e.g. /summon steam)", runNow: false },
  { cmd: "/ws ", desc: "Switch Hyprland workspace (1-10)", runNow: false },
  { cmd: "/timer ", desc: "Start Dynamic Island timer (e.g. /timer 10m)", runNow: false },
  { cmd: "/kill ", desc: "Safely end a frozen app (taskman-end)", runNow: false },
  { cmd: "/fix-audio", desc: "Restart PipeWire audio stack", runNow: true },
  { cmd: "/fix-wave3", desc: "Reset Elgato Wave:3 USB device", runNow: true },
  { cmd: "/diagnose", desc: "AI crash & failed service diagnosis", runNow: true },
  { cmd: "/plugins", desc: "Health audit of all Cornerstone plugins", runNow: true },
  { cmd: "/remember ", desc: "Save a preference or fact to Jarvis memory", runNow: false },
  { cmd: "/memory", desc: "Show Jarvis saved long-term memories", runNow: true },
  { cmd: "/help", desc: "List all instant PC commands", runNow: true }
]

function filterSlashCommands(input) {
  var s = String(input || "").trim()
  if (s.indexOf("/") !== 0 || s.indexOf("\n") !== -1) return []
  var low = s.toLowerCase()
  var out = []
  for (var i = 0; i < SLASH_COMMANDS.length; i++) {
    var item = SLASH_COMMANDS[i]
    if (item.cmd.toLowerCase().indexOf(low) === 0 || (low.length > 1 && item.desc.toLowerCase().indexOf(low.slice(1)) !== -1)) {
      out.push(item)
      if (out.length >= 6) break
    }
  }
  return out
}

function messageCount(history) {
  return Array.isArray(history) ? history.length : 0
}

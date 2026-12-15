import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/Format.js" as Format
import "../lib/Glyphs.js" as Glyphs
import "../lib/JarvisHistory.js" as JarvisHistory

// Cornerstone Jarvis: hands-free voice, instant PC control & quick-ask bridge
// to the default agent. This part is optional: it needs the cornerstone-jarvis
// service (from Cornerstone Desktop), and without it the orb stays hidden and
// the card says how to start it. Watches ~/.local/state/cornerstone-jarvis/state.json
// updated atomically by cornerstone-jarvis.service and dispatches commands via
// the cornerstone-jarvis CLI.
Item {
  id: jarvis

  property var island: null

  readonly property string statePath: Quickshell.env("HOME") + "/.local/state/cornerstone-jarvis/state.json"

  // Demo override: when set to an object, overrides live state for `demo jarvis`.
  property var stand: undefined

  property string _phase: "idle"
  property bool _wakeEnabled: false
  property bool _wakeGated: false
  property string _wakeGateReason: ""
  property string _wakeError: ""
  property bool _ttsEnabled: true
  property string _speedMode: "balanced"
  property bool _safeMode: false
  property bool _contextEnabled: true
  property string _threadId: ""
  property string _conversationId: ""
  property string _prompt: ""
  property string _statusLine: ""
  property var _toolSteps: []
  property var _queuedPrompts: []
  property int _queueCount: 0
  property var _pendingAction: null
  property var _attachments: ({ screenshotPath: "", clipboard: "", hasScreenshot: false, hasClipboard: false })
  property var _vitals: ({})
  property string _reply: ""
  property string _streamingReply: ""
  property string _error: ""
  property string _notice: ""
  property double _noticeAt: 0
  property var _history: []
  property var _threads: []
  property string _historySig: ""
  property string _threadsSig: ""
  property double _startedAt: 0
  property double _updatedAt: 0
  property real _level: 0
  property int _turnCount: 0
  property bool _wakeReady: false
  property bool _ttsReady: false
  property double now: Date.now()
  property bool known: false
  property bool daemonAvailable: false

  readonly property bool demoActive: stand !== undefined && stand !== null
  readonly property string phase: demoActive ? String(stand.phase || "reply") : _phase
  readonly property bool wakeEnabled: demoActive ? (stand.wakeEnabled !== false) : _wakeEnabled
  readonly property bool wakeGated: demoActive ? (stand.wakeGated === true) : _wakeGated
  readonly property string wakeGateReason: demoActive ? String(stand.wakeGateReason || "") : _wakeGateReason
  readonly property string wakeError: demoActive ? "" : _wakeError
  readonly property bool ttsEnabled: demoActive ? (stand.ttsEnabled !== false) : _ttsEnabled
  readonly property string speedMode: demoActive ? String(stand.speedMode || "balanced") : _speedMode
  readonly property bool safeMode: demoActive ? (stand.safeMode === true) : _safeMode
  readonly property bool contextEnabled: demoActive ? (stand.contextEnabled !== false) : _contextEnabled
  readonly property string threadId: demoActive ? String(stand.threadId || "demo-1") : _threadId
  readonly property string conversationId: demoActive ? String(stand.conversationId || "") : _conversationId
  readonly property string prompt: demoActive ? String(stand.prompt || "") : _prompt
  readonly property string statusLine: demoActive ? String(stand.statusLine || "") : _statusLine
  readonly property var toolSteps: demoActive ? (stand.toolSteps || []) : _toolSteps
  readonly property var queuedPrompts: demoActive ? (stand.queuedPrompts || []) : _queuedPrompts
  readonly property int queueCount: demoActive ? Number(stand.queueCount || 0) : _queueCount
  readonly property var pendingAction: demoActive ? (stand.pendingAction || null) : _pendingAction
  readonly property bool hasPendingAction: pendingAction !== null && pendingAction !== undefined && String(pendingAction.label || "") !== ""
  readonly property var attachments: demoActive ? (stand.attachments || ({ hasScreenshot: false, hasClipboard: false })) : _attachments
  readonly property var vitals: demoActive ? (stand.vitals || ({})) : _vitals
  readonly property string reply: demoActive ? String(stand.reply || "") : _reply
  readonly property string streamingReply: demoActive ? String(stand.streamingReply || "") : _streamingReply
  readonly property string error: demoActive ? String(stand.error || "") : _error
  readonly property string notice: demoActive ? String(stand.notice || "") : _notice
  readonly property double noticeAt: demoActive ? Number(stand.noticeAt || 0) : _noticeAt
  readonly property var history: demoActive ? (stand.history || []) : _history
  readonly property var threads: demoActive ? (stand.threads || []) : _threads
  readonly property double startedAt: demoActive ? Number(stand.startedAt || 0) : _startedAt
  readonly property double updatedAt: demoActive ? Number(stand.updatedAt || 0) : _updatedAt
  readonly property real level: demoActive ? Number(stand.level || 0) : _level
  readonly property int turnCount: demoActive
    ? JarvisHistory.deriveTurnCount(stand.history || [], stand.turnCount)
    : _turnCount
  readonly property bool wakeReady: demoActive ? true : _wakeReady
  readonly property bool ttsReady: demoActive ? true : _ttsReady

  readonly property bool listening: phase === "listening"
  readonly property bool transcribing: phase === "transcribing"
  readonly property bool thinking: phase === "thinking"
  readonly property bool speaking: phase === "speaking"
  readonly property bool busy: listening || transcribing || thinking || speaking
  readonly property bool live: busy
  readonly property bool hasReply: reply !== "" || history.length > 0
  readonly property bool hasHistory: history.length > 0 || transcribing || thinking || hasError
  readonly property bool hasError: phase === "error" && error !== ""
  readonly property bool hasNotice: notice !== "" && noticeAt > 0 && (now - noticeAt * 1000) < 4200
  readonly property bool hasSavedThreads: threads.length > 0

  readonly property string elapsed: {
    if (!startedAt) return "0:00"
    var s = Math.max(0, Math.floor((now - startedAt * 1000) / 1000))
    var m = Math.floor(s / 60)
    var r = s % 60
    return m + ":" + (r < 10 ? "0" + r : String(r))
  }

  signal replyArrived()

  function runCli(args) {
    if (demoActive) return
    Quickshell.execDetached(["cornerstone-jarvis"].concat(args))
  }

  function refresh() {
    now = Date.now()
    stateFile.reload()
    var vAt = Number(_vitals && _vitals.updatedAt || 0)
    if (!demoActive && daemonAvailable && (vAt <= 0 || (now / 1000 - vAt) > 15)) {
      refreshVitals()
    }
  }

  function listen() { runCli(["listen"]) }
  function ask(text) {
    var t = String(text || "").trim()
    if (!t) return
    runCli(["ask", t])
  }
  function interrupt(text) {
    var t = String(text || "").trim()
    if (!t) return
    runCli(["interrupt", t])
  }
  function stop() { runCli(["stop"]) }
  function clearQueue() { runCli(["clear-queue"]) }
  function reset() { runCli(["reset"]) }
  function toggleWake() { runCli(["wake", "toggle"]) }
  function setWake(mode) { runCli(["wake", mode || "toggle"]) }
  function toggleTts() { runCli(["tts", "toggle"]) }
  function setTts(mode) { runCli(["tts", mode || "toggle"]) }
  function cycleMode() { runCli(["mode", "cycle"]) }
  function setMode(mode) { runCli(["mode", mode || "cycle"]) }
  function toggleSafe() { runCli(["safe", "toggle"]) }
  function toggleContext() { runCli(["context", "toggle"]) }
  function attachScreen() { runCli(["attach-screen"]) }
  function attachClipboard() { runCli(["attach-clipboard"]) }
  function attachFile(path) {
    var p = String(path || "").trim()
    if (!p) return
    runCli(["attach-file", p])
  }
  function clearAttachments() { runCli(["clear-attachments"]) }
  function replay(text) {
    var t = String(text || "").trim()
    if (t) runCli(["speak", t])
    else runCli(["replay"])
  }
  function confirmAction() { runCli(["confirm"]) }
  function denyAction() { runCli(["deny"]) }
  function runQuick(action) {
    var a = String(action || "").trim()
    if (!a) return
    runCli(["quick", a])
  }
  function refreshVitals() { runCli(["vitals"]) }
  function loadThread(id) {
    var tid = String(id || "").trim()
    if (!tid) return
    runCli(["load", tid])
  }
  function deleteThread(id) {
    var tid = String(id || "").trim()
    if (!tid) return
    runCli(["delete-thread", tid])
  }
  function clearHistory() { runCli(["clear-history"]) }

  function openUrl(url) {
    var u = String(url || "").trim()
    if (/^(https?|mailto|file):/i.test(u)) {
      Quickshell.execDetached(["xdg-open", u])
    }
  }

  function orbClick() {
    if (!island || !island.stage) return
    if (island.stage.open && island.stage.panel === "jarvis") {
      island.stage.collapse()
    } else {
      island.stage.openJarvis(false, 18000)
    }
  }

  function copyText(value) {
    var text = String(value || "").trim()
    if (!text) return
    Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy', "sh", text])
  }

  function copyReply() { copyText(reply) }

  function copyConversation() {
    var transcript = JarvisHistory.formatTranscript(history)
    if (transcript) copyText(transcript)
  }

  // The command from the island's "handoff" setting; empty when none is set.
  readonly property string handoff: island && island.settings ? island.settings.handoff : ""

  // Continue the conversation in a terminal, with the command from "handoff".
  // Does nothing when no handoff command is set (the card then shows no button).
  function popOut() {
    var agent = handoff
    if (agent === "") return
    var work = (island && island.settings && island.settings.handoffDir) || Quickshell.env("HOME")
    var cid = String(conversationId || "").trim()
    if (cid !== "" && /^[a-zA-Z0-9_-]+$/.test(cid)) {
      Quickshell.execDetached([
        "omarchy-launch-tui", "--app-id=org.omarchy.agy", "sh", "-c",
        'cd "$1" 2>/dev/null || true; exec ' + agent + ' --resume "$2"',
        "sh", work, cid
      ])
    } else {
      Quickshell.execDetached([
        "omarchy-launch-tui", "--app-id=org.omarchy.agy", "sh", "-c",
        'cd "$1" 2>/dev/null || true; exec ' + agent,
        "sh", work
      ])
    }
    if (island && island.stage) island.stage.collapse()
  }

  function applyState(raw) {
    var data = null
    try { data = JSON.parse(String(raw || "")) } catch (e) { return }
    if (!data || typeof data !== "object") return
    daemonAvailable = true
    now = Date.now()

    var prevPhase = _phase
    var prevTurn = _turnCount
    var nextPhase = String(data.phase || "idle")
    var nextHistory = JarvisHistory.normalizeHistory(data)
    var nextHistorySig = JarvisHistory.historySignature(nextHistory)
    var nextThreads = JarvisHistory.normalizeThreads(data)
    var nextThreadsSig = JarvisHistory.threadsSignature(nextThreads)
    var nextTurn = JarvisHistory.deriveTurnCount(nextHistory, data.turnCount)

    _phase = nextPhase
    _wakeEnabled = data.wakeEnabled === true
    _wakeGated = data.wakeGated === true
    _wakeGateReason = String(data.wakeGateReason || "")
    _wakeError = String(data.wakeError || "")
    _ttsEnabled = data.ttsEnabled === true
    _speedMode = String(data.speedMode || "balanced")
    _safeMode = data.safeMode === true
    _contextEnabled = data.contextEnabled !== false
    _threadId = String(data.threadId || "")
    _conversationId = String(data.conversationId || "")
    _prompt = String(data.prompt || "")
    _statusLine = String(data.statusLine || "")
    _toolSteps = Array.isArray(data.toolSteps) ? data.toolSteps : []
    _queuedPrompts = Array.isArray(data.queuedPrompts) ? data.queuedPrompts : []
    _queueCount = Number(data.queueCount) || _queuedPrompts.length
    _pendingAction = (data.pendingAction && typeof data.pendingAction === "object") ? data.pendingAction : null
    _attachments = (data.attachments && typeof data.attachments === "object")
      ? data.attachments
      : ({ screenshotPath: "", clipboard: "", hasScreenshot: false, hasClipboard: false })
    _vitals = (data.vitals && typeof data.vitals === "object") ? data.vitals : ({})
    _reply = String(data.reply || "")
    _streamingReply = String(data.streamingReply || "")
    _error = String(data.error || "")
    _notice = String(data.notice || "")
    _noticeAt = Number(data.noticeAt) || 0
    _startedAt = Number(data.startedAt) || 0
    _updatedAt = Number(data.updatedAt) || 0
    _level = Number(data.level) || 0
    _turnCount = nextTurn
    _wakeReady = data.wakeReady === true
    _ttsReady = data.ttsReady === true

    if (nextHistorySig !== _historySig) {
      _historySig = nextHistorySig
      _history = nextHistory
    }
    if (nextThreadsSig !== _threadsSig) {
      _threadsSig = nextThreadsSig
      _threads = nextThreads
    }

    if (!known) {
      known = true
      return
    }
    if (nextPhase === "error" && prevPhase !== "error" && _error !== "" && island && island.hud) {
      island.hud.show({
        layout: "toast",
        title: "Jarvis",
        body: Format.clip(Format.plain(_error), 200),
        icon: Glyphs.ERROR,
        tone: "urgent",
        duration: 4000
      })
    }
    if ((nextPhase === "reply" || nextPhase === "speaking") && (prevPhase === "thinking" || nextTurn > prevTurn) && _reply !== "") {
      replyArrived()
    }
  }

  FileView {
    id: stateFile
    path: jarvis.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: jarvis.applyState(text())
  }

  Timer {
    interval: jarvis.busy ? 150 : 600
    repeat: true
    running: !jarvis.demoActive && (jarvis.busy || jarvis.hasNotice)
    onTriggered: {
      jarvis.now = Date.now()
      if (jarvis.busy) stateFile.reload()
    }
  }
}

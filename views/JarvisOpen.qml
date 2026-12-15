import QtQuick
import qs.Commons
import "../ui"
import "../lib/Glyphs.js" as Glyphs
import "../lib/JarvisHistory.js" as JarvisHistory

// Cornerstone Jarvis Command Center: calm, scrollable multi-turn voice, quick-ask,
// and 1-click PC Master card in the Dynamic Island. Features rich selectable
// markdown replies, live PC vitals, PC Control Deck, prompt queueing, inline
// destructive-action confirmation, screenshot/clipboard attach, Wide/Compact
// resizing, Speed Mode selector, and an optional one-click terminal handoff
// (only shown when the island's "handoff" setting names a command).
Item {
  id: view

  property var island: null
  readonly property var look: island.look
  readonly property var jarvis: island.jarvis
  readonly property var stage: island.stage
  readonly property int pad: look.s(14)

  // "chat" | "threads" | "control"
  property string activeTab: "chat"
  property string copiedId: ""
  property bool copiedAll: false
  property bool stickToBottom: true
  property bool programmaticScroll: false
  property bool confirmClear: false
  property int promptHistIdx: -1
  property string promptDraft: ""
  property int slashIdx: 0
  property string dynamicTip: ""
  property bool dynamicTipBottom: false
  readonly property var slashMatches: JarvisHistory.filterSlashCommands(promptInput.text)

  // Live hover tooltip text for every single button & pill in Jarvis.
  readonly property string activeTip: {
    if (speedMouse.containsMouse) return "Speed mode (" + speedLabel + ") — click to cycle Fast / Auto / Deep"
    if (wakeMouse.containsMouse) {
      if (jarvis.wakeEnabled && !jarvis.wakeReady && jarvis.daemonAvailable)
        return "Wake word error: " + (jarvis.wakeError || "not ready")
      return jarvis.wakeEnabled
        ? (jarvis.wakeGated ? "Hey Jarvis paused (" + (jarvis.wakeGateReason || "mic in use") + ") — click to toggle" : "Hey Jarvis hands-free wake word ON — click to disable")
        : "Hey Jarvis wake word OFF — click to enable"
    }
    if (controlBtn.hovered) return "PC Control Deck — rituals, audio, GPU, Messages (Ctrl+K)"
    if (historyBtn.hovered) return "Recent chats — switch or delete saved threads"
    if (wideBtn.hovered) return stage.jarvisWide ? "Switch to compact view (Ctrl+W)" : "Expand to Wide Command Center (Ctrl+W)"
    if (pinBtn.hovered) return stage.jarvisPinned ? "Unpin Jarvis (auto-collapse on leave)" : "Pin Jarvis open while working"
    if (ttsBtn.hovered) return jarvis.ttsEnabled ? "Voice replies ON — click to mute TTS" : "Voice replies muted — click to enable TTS"
    if (closeBtn.hovered) return "Close Jarvis (Esc)"
    if (screenBtn.hovered) return "Attach screenshot of focused monitor"
    if (clipBtn.hovered) return "Attach clipboard (image, PDF, audio, video, file, or text)"
    if (sendBtn.hovered) return (jarvis.thinking || jarvis.transcribing) ? "Queue follow-up (Enter · Ctrl+Enter to interrupt)" : "Send message (Enter · Shift+Enter newline)"
    if (talkBtn.hovered) return jarvis.listening ? "Stop listening & send voice" : (jarvis.busy ? "Stop active task & clear queue" : "Start voice prompt (Super+Alt+J)")
    if (agyBtn.hovered) return "Continue this conversation in your terminal agent"
    if (copyAllBtn.hovered) return "Copy full conversation transcript"
    if (newBtn.hovered) return "Archive thread & start new chat (Ctrl+N)"
    return dynamicTip
  }
  readonly property bool activeTipBottom: {
    if (speedMouse.containsMouse || wakeMouse.containsMouse || controlBtn.hovered || historyBtn.hovered
        || wideBtn.hovered || pinBtn.hovered || ttsBtn.hovered || closeBtn.hovered) return false
    if (screenBtn.hovered || clipBtn.hovered || sendBtn.hovered || talkBtn.hovered
        || agyBtn.hovered || copyAllBtn.hovered || newBtn.hovered) return true
    return dynamicTipBottom
  }

  readonly property var historyList: jarvis.history || []
  readonly property var threadList: jarvis.threads || []
  readonly property var vitals: jarvis.vitals || ({})
  readonly property var gpuVitals: vitals.gpu || ({})
  readonly property var audioVitals: vitals.audio || ({})
  readonly property var rigVitals: vitals.rig || ({})
  readonly property var vitalWarnings: Array.isArray(vitals.warnings) ? vitals.warnings : []
  readonly property bool twelveHour: island && island.settings ? island.settings.twelveHour : true

  readonly property bool showLiveStream: jarvis.transcribing || jarvis.thinking
  readonly property bool showUnrecordedError: {
    if (!jarvis.hasError) return false
    var n = historyList.length
    if (n === 0) return true
    var last = historyList[n - 1]
    return !last || last.role !== "error" || last.text !== jarvis.error
  }
  readonly property bool showLiveBubble: showLiveStream || showUnrecordedError
  readonly property bool hasVisibleMessages: historyList.length > 0 || showLiveBubble
  readonly property bool hasAttachments: Boolean(jarvis.attachments && (jarvis.attachments.hasScreenshot || jarvis.attachments.hasClipboard || jarvis.attachments.hasMedia))
  readonly property var mediaAttachments: (jarvis.attachments && Array.isArray(jarvis.attachments.mediaFiles)) ? jarvis.attachments.mediaFiles : []
  readonly property bool showVitalsStrip: activeTab === "chat" && (Boolean(gpuVitals.totalGb) || vitalWarnings.length > 0)

  readonly property color stateTone: jarvis.listening ? look.urgent
    : (jarvis.speaking ? look.green
    : (jarvis.hasError ? look.urgent
    : (jarvis.hasPendingAction ? look.orange : look.accent)))

  readonly property string statusBadge: {
    if (activeTab === "threads") return threadList.length + (threadList.length === 1 ? " chat" : " chats")
    if (activeTab === "control") return "PC Master"
    if (jarvis.listening) return "Listening · " + jarvis.elapsed
    if (jarvis.transcribing) return "Transcribing…"
    if (jarvis.thinking) return jarvis.statusLine || "Thinking…"
    if (jarvis.speaking) return "Speaking…"
    if (jarvis.hasPendingAction) return "Confirm"
    if (jarvis.hasError) return "Error"
    if (jarvis.turnCount > 0) return jarvis.turnCount + (jarvis.turnCount === 1 ? " turn" : " turns")
    if (historyList.length > 0) return historyList.length + (historyList.length === 1 ? " msg" : " msgs")
    return jarvis.daemonAvailable || jarvis.demoActive ? "Ready" : "Offline"
  }

  readonly property string speedLabel: jarvis.speedMode === "fast" ? "Fast"
    : (jarvis.speedMode === "deep" ? "Deep" : "Auto")

  readonly property color speedTone: jarvis.speedMode === "fast" ? look.green
    : (jarvis.speedMode === "deep" ? look.accent : look.fgDim)

  function focusInput() {
    Qt.callLater(function() {
      if (stage.jarvisTyping && view.visible && view.activeTab === "chat") promptInput.forceActiveFocus()
    })
  }

  function isNearBottom() {
    var maxY = Math.max(0, scroller.contentHeight - scroller.height)
    return maxY - scroller.contentY <= view.look.s(28)
  }

  function scrollToBottom(force) {
    if (!force && !stickToBottom) return
    Qt.callLater(function() {
      var maxY = Math.max(0, scroller.contentHeight - scroller.height)
      view.programmaticScroll = true
      scroller.contentY = maxY
      view.programmaticScroll = false
      view.stickToBottom = true
    })
  }

  onVisibleChanged: {
    if (visible) {
      confirmClear = false
      if (stage.jarvisTyping) {
        activeTab = "chat"
        focusInput()
      }
      scrollToBottom(true)
    } else {
      activeTab = "chat"
      confirmClear = false
    }
  }

  Connections {
    target: view.stage
    function onJarvisTypingChanged() {
      if (view.stage.jarvisTyping && view.visible) {
        view.activeTab = "chat"
        view.focusInput()
      }
    }
  }

  Connections {
    target: view.jarvis
    function onHistoryChanged() { view.scrollToBottom(false) }
    function onStreamingReplyChanged() { view.scrollToBottom(false) }
    function onPhaseChanged() {
      if (view.jarvis.listening || view.jarvis.thinking) {
        view.activeTab = "chat"
        view.scrollToBottom(false)
      }
    }
  }

  Timer {
    id: copiedTimer
    interval: 1400
    onTriggered: {
      view.copiedId = ""
      view.copiedAll = false
    }
  }

  Timer {
    id: confirmClearTimer
    interval: 3500
    onTriggered: view.confirmClear = false
  }

  // Absorb stray clicks on the card background so missing a button never collapses Jarvis.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.ArrowCursor
    onClicked: {
      if (view.stage.jarvisTyping) view.stage.jarvisTyping = false
    }
  }

  // ---- Header
  Item {
    id: header
    x: view.pad
    y: view.pad - view.look.s(2)
    width: parent.width - view.pad * 2
    height: view.look.s(28)

    Rectangle {
      id: emblem
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: view.look.s(24)
      height: width
      radius: width / 2
      color: Util.alpha(view.stateTone, 0.16)
      border.width: 1
      border.color: Util.alpha(view.stateTone, view.jarvis.busy ? 0.55 : 0.25)

      Label {
        anchors.centerIn: parent
        look: view.look
        mono: true
        size: 13
        text: view.jarvis.speaking ? Glyphs.SPEAKER : Glyphs.SPARKLE
        color: view.stateTone
      }

      SequentialAnimation on opacity {
        running: view.jarvis.busy && view.visible && !view.look.still
        loops: Animation.Infinite
        NumberAnimation { to: 0.55; duration: view.look.ms(750); easing.type: Easing.InOutSine }
        NumberAnimation { to: 1.0; duration: view.look.ms(750); easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) emblem.opacity = 1.0
      }
    }

    Item {
      id: headerLeft
      anchors.left: emblem.right
      anchors.leftMargin: view.look.s(7)
      anchors.right: controls.left
      anchors.rightMargin: view.look.s(6)
      anchors.verticalCenter: parent.verticalCenter
      height: parent.height
      clip: true

      Label {
        id: titleLabel
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        look: view.look
        size: 13
        weight: Font.DemiBold
        text: "Jarvis"
        color: view.look.fg
      }

      Rectangle {
        readonly property real availW: Math.max(0, headerLeft.width - titleLabel.implicitWidth - view.look.s(6))
        visible: availW >= view.look.s(38)
        anchors.left: titleLabel.right
        anchors.leftMargin: view.look.s(6)
        anchors.verticalCenter: parent.verticalCenter
        height: view.look.s(18)
        width: Math.min(availW, Math.min(view.look.s(155), statusLabel.implicitWidth + view.look.s(12)))
        radius: height / 2
        color: Util.alpha(view.jarvis.busy || view.jarvis.hasError || view.jarvis.hasPendingAction ? view.stateTone : view.look.fg,
                          view.jarvis.busy || view.jarvis.hasError || view.jarvis.hasPendingAction ? 0.16 : 0.08)

        Label {
          id: statusLabel
          anchors.centerIn: parent
          width: Math.max(0, parent.width - view.look.s(10))
          horizontalAlignment: Text.AlignHCenter
          look: view.look
          size: 10
          weight: Font.Medium
          text: view.statusBadge
          color: view.jarvis.busy || view.jarvis.hasError || view.jarvis.hasPendingAction ? view.stateTone : view.look.fgDim
        }
      }
    }

    Row {
      id: controls
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.look.s(3)

      // Speed / Model Mode Pill (Fast / Auto / Deep)
      Rectangle {
        height: view.look.s(22)
        width: speedRow.implicitWidth + view.look.s(12)
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        color: Util.alpha(view.speedTone, speedMouse.containsMouse ? 0.22 : 0.11)
        border.width: 1
        border.color: Util.alpha(view.speedTone, speedMouse.containsMouse ? 0.42 : 0.18)

        Row {
          id: speedRow
          anchors.centerIn: parent
          spacing: view.look.s(3)
          Label {
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            mono: true
            size: 9
            text: view.jarvis.speedMode === "fast" ? Glyphs.BOLT : Glyphs.SPARKLE
            color: view.speedTone
          }
          Label {
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10
            weight: Font.DemiBold
            text: view.speedLabel
            color: view.speedTone
          }
        }

        MouseArea {
          id: speedMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: view.jarvis.cycleMode()
        }
      }

      // Accurate "Hey Jarvis" wake pill (checks wakeReady so errors are never masked!)
      Rectangle {
        height: view.look.s(22)
        width: wakeRow.implicitWidth + view.look.s(12)
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        readonly property bool wakeBroken: view.jarvis.wakeEnabled && !view.jarvis.wakeReady && view.jarvis.daemonAvailable
        readonly property color chipTone: !view.jarvis.wakeEnabled ? view.look.fgDim
          : (wakeBroken ? view.look.urgent
          : (view.jarvis.wakeGated ? view.look.orange : view.look.green))
        color: Util.alpha(chipTone, wakeMouse.containsMouse ? 0.22 : 0.12)
        border.width: 1
        border.color: Util.alpha(chipTone, wakeMouse.containsMouse ? 0.42 : 0.18)

        Row {
          id: wakeRow
          anchors.centerIn: parent
          spacing: view.look.s(4)

          Rectangle {
            width: view.look.s(6)
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: parent.parent.chipTone
          }

          Label {
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10
            weight: Font.DemiBold
            text: !view.jarvis.wakeEnabled ? "Off"
              : (parent.parent.wakeBroken ? "Wake err"
              : (view.jarvis.wakeGated ? "Paused" : "Wake"))
            color: parent.parent.chipTone
          }
        }

        MouseArea {
          id: wakeMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: view.jarvis.toggleWake()
        }
      }

      // PC Control Deck toggle
      RoundButton {
        id: controlBtn
        look: view.look
        glyphSize: 12
        glyph: Glyphs.SLIDERS
        backed: view.activeTab === "control"
        color: view.activeTab === "control" ? view.look.accent : (view.vitalWarnings.length > 0 ? view.look.orange : view.look.fgDim)
        onClicked: {
          view.confirmClear = false
          view.activeTab = view.activeTab === "control" ? "chat" : "control"
          if (view.activeTab === "control") {
            view.stage.jarvisTyping = false
            view.jarvis.refreshVitals()
          }
        }
      }

      // Recent chats drawer toggle
      RoundButton {
        id: historyBtn
        visible: view.jarvis.hasSavedThreads || view.activeTab === "threads"
        look: view.look
        glyphSize: 12
        glyph: Glyphs.HISTORY
        backed: view.activeTab === "threads"
        color: view.activeTab === "threads" ? view.look.accent : view.look.fgDim
        onClicked: {
          view.confirmClear = false
          view.activeTab = view.activeTab === "threads" ? "chat" : "threads"
          if (view.activeTab === "threads") view.stage.jarvisTyping = false
        }
      }

      // Wide / Compact size toggle
      RoundButton {
        id: wideBtn
        look: view.look
        glyphSize: 11
        glyph: view.stage.jarvisWide ? Glyphs.COMPRESS : Glyphs.EXPAND
        backed: view.stage.jarvisWide
        color: view.stage.jarvisWide ? view.look.accent : view.look.fgDim
        onClicked: view.stage.jarvisWide = !view.stage.jarvisWide
      }

      // Pin open
      RoundButton {
        id: pinBtn
        look: view.look
        glyphSize: 11
        glyph: view.stage.jarvisPinned ? Glyphs.PIN : Glyphs.PIN_OFF
        backed: view.stage.jarvisPinned
        color: view.stage.jarvisPinned ? view.look.accent : view.look.fgDim
        onClicked: view.stage.jarvisPinned = !view.stage.jarvisPinned
      }

      // Spoken TTS toggle
      RoundButton {
        id: ttsBtn
        look: view.look
        glyphSize: 12
        glyph: Glyphs.volume(1, !view.jarvis.ttsEnabled)
        color: view.jarvis.ttsEnabled ? view.look.accent : view.look.fgDim
        onClicked: view.jarvis.toggleTts()
      }

      RoundButton {
        id: closeBtn
        look: view.look
        glyphSize: 11
        glyph: Glyphs.CLOSE
        onClicked: view.stage.collapse()
      }
    }
  }

  // ---- Live 1-Line PC Vitals Strip (Chat mode)
  Rectangle {
    id: vitalsStrip
    visible: view.showVitalsStrip
    x: view.pad
    y: header.y + header.height + view.look.s(6)
    width: parent.width - view.pad * 2
    height: visible ? view.look.s(22) : 0
    radius: view.look.s(8)
    color: view.vitalWarnings.length > 0 ? Util.alpha(view.look.orange, 0.11) : Util.alpha(view.look.fg, 0.045)
    border.width: 1
    border.color: view.vitalWarnings.length > 0 ? Util.alpha(view.look.orange, 0.25) : Util.alpha(view.look.fg, 0.06)

    Row {
      anchors.left: parent.left
      anchors.leftMargin: view.look.s(9)
      anchors.right: vitalsRight.left
      anchors.rightMargin: view.look.s(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.look.s(8)
      clip: true

      Label {
        visible: Boolean(view.gpuVitals.totalGb)
        look: view.look
        mono: true
        size: 9.5
        text: "GPU " + (view.gpuVitals.usedGb || 0) + "/" + (view.gpuVitals.totalGb || 0) + "G · "
          + Math.round(Number(view.gpuVitals.tempC || 0)) + "°C"
        color: Number(view.gpuVitals.vramPct || 0) >= 85 ? view.look.orange : view.look.fgDim
      }

      Label {
        visible: view.audioVitals.volumePct !== undefined && view.audioVitals.volumePct !== null
        look: view.look
        mono: true
        size: 9.5
        text: (Boolean(view.gpuVitals.totalGb) ? "·  " : "")
          + (view.audioVitals.muted ? "Vol Muted" : ("Vol " + view.audioVitals.volumePct + "%"))
        color: view.audioVitals.muted ? view.look.orange : view.look.fgDim
      }

      Label {
        visible: view.jarvis.safeMode
        look: view.look
        size: 9.5
        weight: Font.DemiBold
        text: Glyphs.SHIELD + " Safe"
        color: view.look.green
      }
    }

    Rectangle {
      id: vitalsRight
      anchors.right: parent.right
      anchors.rightMargin: view.look.s(4)
      anchors.verticalCenter: parent.verticalCenter
      height: view.look.s(16)
      width: vitalsActionLbl.implicitWidth + view.look.s(10)
      radius: height / 2
      color: Util.alpha(view.vitalWarnings.length > 0 ? view.look.orange : view.look.accent,
                        vitalsActionMouse.containsMouse ? 0.25 : 0.12)

      Label {
        id: vitalsActionLbl
        anchors.centerIn: parent
        look: view.look
        size: 9.5
        weight: Font.DemiBold
        text: view.vitalWarnings.length > 0 ? (Glyphs.WARNING + " " + view.vitalWarnings[0]) : "PC Control"
        color: view.vitalWarnings.length > 0 ? view.look.orange : view.look.accent
      }

      MouseArea {
        id: vitalsActionMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          view.activeTab = "control"
          view.stage.jarvisTyping = false
          view.jarvis.refreshVitals()
        }
      }
    }
  }

  // ---- Main Stage (Active Chat | Recent Chats | PC Control Deck)
  Rectangle {
    id: transcriptBox
    x: view.pad
    y: (view.showVitalsStrip ? vitalsStrip.y + vitalsStrip.height : header.y + header.height) + view.look.s(6)
    width: parent.width - view.pad * 2
    height: (view.activeTab === "chat"
      ? (attachRow.visible ? attachRow.y : inputRow.y)
      : footer.y) - y - view.look.s(7)
    radius: view.look.s(14)
    color: Util.alpha(view.look.fg, 0.04)
    border.width: 1
    border.color: Util.alpha(dropZone.containsDrag ? view.look.green : (view.jarvis.listening ? view.look.urgent : view.look.fg),
                             dropZone.containsDrag ? 0.65 : (view.jarvis.listening ? 0.35 : 0.07))
    clip: true

    // Drag-and-drop ANY media file (image, PDF, audio, video, code) directly onto Jarvis!
    DropArea {
      id: dropZone
      anchors.fill: parent
      onDropped: function(drop) {
        if (drop.hasUrls && drop.urls.length > 0) {
          for (var i = 0; i < Math.min(4, drop.urls.length); i++) {
            view.jarvis.attachFile(String(drop.urls[i]))
          }
          drop.acceptProposedAction()
        } else if (drop.hasText && drop.text.trim() !== "") {
          view.jarvis.attachFile(drop.text.trim())
          drop.acceptProposedAction()
        }
      }
    }

    // ---------------- 1. Active Chat View
    Item {
      visible: view.activeTab === "chat"
      anchors.fill: parent

      // Calm empty state with instant PC Master starter chips
      Column {
        visible: !view.hasVisibleMessages && !view.jarvis.listening
        anchors.centerIn: parent
        width: parent.width - view.look.s(30)
        spacing: view.look.s(5)

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          look: view.look
          mono: true
          size: 16
          text: Glyphs.SPARKLE
          color: Util.alpha(view.look.accent, 0.82)
        }

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          look: view.look
          size: 12
          weight: Font.DemiBold
          text: view.jarvis.daemonAvailable || view.jarvis.demoActive ? "Master of your PC — ask Jarvis anything" : "Jarvis daemon offline"
          color: view.look.fg
        }

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          look: view.look
          size: 10.5
          text: view.jarvis.daemonAvailable || view.jarvis.demoActive
            ? 'Say "Hey Jarvis", type /help for instant PC commands, or click a quick starter:'
            : "Start cornerstone-jarvis.service to use voice & quick-ask."
          color: view.look.fgDim
        }

        Flow {
          visible: view.jarvis.daemonAvailable || view.jarvis.demoActive
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: view.look.s(6)
          topPadding: view.look.s(4)

          Repeater {
            model: [
              { label: "PC Status", cmd: "/pc" },
              { label: "Game Mode", cmd: "/gamemode" },
              { label: "Diagnose Crashes", cmd: "/diagnose" },
              { label: "/help", cmd: "/help" }
            ]
            Rectangle {
              required property var modelData
              height: view.look.s(22)
              width: starterLbl.implicitWidth + view.look.s(14)
              radius: height / 2
              color: Util.alpha(view.look.accent, starterMouse.containsMouse ? 0.22 : 0.11)
              border.width: 1
              border.color: Util.alpha(view.look.accent, starterMouse.containsMouse ? 0.45 : 0.20)
              Label {
                id: starterLbl
                anchors.centerIn: parent
                look: view.look
                size: 10
                weight: Font.DemiBold
                text: parent.modelData.label
                color: view.look.fg
              }
              MouseArea {
                id: starterMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.jarvis.ask(parent.modelData.cmd)
              }
            }
          }
        }
      }

      Flickable {
        id: scroller
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: bottomBanners.top
        anchors.leftMargin: view.look.s(10)
        anchors.rightMargin: view.look.s(12)
        anchors.topMargin: view.look.s(8)
        anchors.bottomMargin: view.look.s(6)
        contentWidth: width
        contentHeight: msgCol.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        onContentYChanged: {
          if (!view.programmaticScroll) view.stickToBottom = view.isNearBottom()
        }
        onMovementEnded: view.stickToBottom = view.isNearBottom()
        onContentHeightChanged: if (view.stickToBottom) view.scrollToBottom(false)

        Column {
          id: msgCol
          width: scroller.width
          spacing: view.look.s(8)

          Repeater {
            model: view.historyList

            Item {
              id: msgItem
              required property var modelData
              readonly property bool isUser: modelData.role === "user"
              readonly property bool isError: modelData.role === "error"
              readonly property string stamp: JarvisHistory.formatTime(modelData.ts, view.twelveHour)
              readonly property real maxUserWidth: msgCol.width * 0.84
              readonly property real minUserWidth: view.look.s(84)

              width: msgCol.width
              height: bubbleRect.implicitHeight

              TextMetrics {
                id: userMetrics
                font.family: view.look.sans
                font.pixelSize: view.look.f(11)
                text: msgItem.isUser ? String(msgItem.modelData.text || "").split("\n")[0] : ""
              }

              Rectangle {
                id: bubbleRect
                anchors.right: msgItem.isUser ? parent.right : undefined
                anchors.left: msgItem.isUser ? undefined : parent.left
                width: {
                  if (!msgItem.isUser) return parent.width
                  if (String(msgItem.modelData.text || "").indexOf("\n") !== -1) return msgItem.maxUserWidth
                  var needed = Math.ceil(userMetrics.advanceWidth) + view.look.s(42)
                  return Math.min(msgItem.maxUserWidth, Math.max(msgItem.minUserWidth, needed))
                }
                implicitHeight: bubbleCol.implicitHeight + view.look.s(14)
                height: implicitHeight
                radius: view.look.s(11)
                color: msgItem.isUser
                  ? Util.alpha(view.look.accent, 0.14)
                  : (msgItem.isError ? Util.alpha(view.look.urgent, 0.12) : Util.alpha(view.look.fg, 0.055))
                border.width: 1
                border.color: msgItem.isUser
                  ? Util.alpha(view.look.accent, 0.24)
                  : (msgItem.isError ? Util.alpha(view.look.urgent, 0.30) : Util.alpha(view.look.fg, 0.065))

                HoverHandler { id: bubbleHover }

                Column {
                  id: bubbleCol
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.leftMargin: view.look.s(10)
                  anchors.rightMargin: view.look.s(10)
                  anchors.topMargin: view.look.s(7)
                  spacing: view.look.s(4)

                  // Meta row for assistant / error messages (with Replay + Copy)
                  Item {
                    visible: !msgItem.isUser
                    width: parent.width
                    height: view.look.s(16)

                    Row {
                      anchors.left: parent.left
                      anchors.right: msgActions.left
                      anchors.rightMargin: view.look.s(6)
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: view.look.s(5)

                      Label {
                        anchors.verticalCenter: parent.verticalCenter
                        look: view.look
                        mono: true
                        size: 10
                        text: msgItem.isError ? Glyphs.ERROR : Glyphs.SPARKLE
                        color: msgItem.isError ? view.look.urgent : view.look.accent
                      }

                      Label {
                        anchors.verticalCenter: parent.verticalCenter
                        look: view.look
                        size: 10
                        weight: Font.DemiBold
                        text: msgItem.isError ? "Jarvis · error" : "Jarvis"
                        color: msgItem.isError ? view.look.urgent : view.look.fgDim
                      }

                      Label {
                        visible: msgItem.stamp !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        look: view.look
                        mono: true
                        size: 9
                        text: "· " + msgItem.stamp
                        color: Util.alpha(view.look.fg, 0.38)
                      }
                    }

                    Row {
                      id: msgActions
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: view.look.s(4)

                      // Replay spoken answer button
                      Rectangle {
                        visible: !msgItem.isError && view.jarvis.ttsReady
                        width: view.look.s(20)
                        height: view.look.s(16)
                        radius: view.look.s(5)
                        color: Util.alpha(view.look.fg, replayArea.containsMouse ? 0.16 : (bubbleHover.hovered ? 0.08 : 0))
                        Label {
                          anchors.centerIn: parent
                          look: view.look
                          mono: true
                          size: 10
                          text: Glyphs.REPLAY
                          color: view.look.fgDim
                          opacity: replayArea.containsMouse || bubbleHover.hovered ? 1.0 : 0.45
                        }
                        MouseArea {
                          id: replayArea
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: view.jarvis.replay(msgItem.modelData.text)
                        }
                      }

                      // Per-message copy button
                      Rectangle {
                        width: view.look.s(20)
                        height: view.look.s(16)
                        radius: view.look.s(5)
                        readonly property bool isCopied: view.copiedId === msgItem.modelData.id
                        color: Util.alpha(isCopied ? view.look.green : view.look.fg,
                                          copyArea.containsMouse ? 0.16 : (bubbleHover.hovered || isCopied ? 0.08 : 0))

                        Label {
                          anchors.centerIn: parent
                          look: view.look
                          mono: true
                          size: 10
                          text: parent.isCopied ? Glyphs.CHECK : Glyphs.COPY
                          color: parent.isCopied ? view.look.green : view.look.fgDim
                          opacity: parent.isCopied || copyArea.containsMouse || bubbleHover.hovered ? 1.0 : 0.45
                        }

                        MouseArea {
                          id: copyArea
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            view.jarvis.copyText(msgItem.modelData.text)
                            view.copiedId = msgItem.modelData.id
                            view.copiedAll = false
                            copiedTimer.restart()
                          }
                        }
                      }
                    }
                  }

                  // User message body (clean plain text)
                  Label {
                    visible: msgItem.isUser && msgItem.modelData.text !== ""
                    width: parent.width - view.look.s(18)
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                    maximumLineCount: 120
                    lineHeight: 1.26
                    look: view.look
                    size: 11
                    text: msgItem.modelData.text
                    color: view.look.fg
                  }

                  // Assistant / error body: safely escaped RichText + mouse selectable + clickable links!
                  TextEdit {
                    id: richBody
                    visible: !msgItem.isUser && msgItem.modelData.text !== ""
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.RichText
                    wrapMode: TextEdit.Wrap
                    renderType: Text.NativeRendering
                    font.family: view.look.sans
                    font.pixelSize: view.look.f(11.5)
                    color: msgItem.isError ? view.look.urgent : view.look.fg
                    selectionColor: Util.alpha(view.look.accent, 0.45)
                    selectedTextColor: view.look.fg
                    text: msgItem.isError
                      ? JarvisHistory.escapeHtml(msgItem.modelData.text)
                      : JarvisHistory.formatRichText(msgItem.modelData.text, String(view.look.accent), String(view.look.fgDim))

                    TapHandler {
                      onTapped: function(eventPoint) {
                        var link = richBody.linkAt(eventPoint.position.x, eventPoint.position.y)
                        if (link && link !== "") view.jarvis.openUrl(link)
                      }
                    }
                  }

                  // Subtle timestamp row for user bubbles on hover
                  Label {
                    visible: msgItem.isUser && msgItem.stamp !== "" && bubbleHover.hovered
                    anchors.right: parent.right
                    look: view.look
                    mono: true
                    size: 9
                    text: msgItem.stamp
                    color: Util.alpha(view.look.fg, 0.42)
                  }
                }

                // Hover copy button on user bubbles
                Rectangle {
                  visible: msgItem.isUser && (bubbleHover.hovered || userCopyArea.containsMouse || isCopied)
                  anchors.top: parent.top
                  anchors.right: parent.right
                  anchors.topMargin: view.look.s(5)
                  anchors.rightMargin: view.look.s(5)
                  width: view.look.s(18)
                  height: view.look.s(16)
                  radius: view.look.s(4)
                  readonly property bool isCopied: view.copiedId === msgItem.modelData.id
                  color: Util.alpha(isCopied ? view.look.green : view.look.fg,
                                    userCopyArea.containsMouse ? 0.18 : 0.08)

                  Label {
                    anchors.centerIn: parent
                    look: view.look
                    mono: true
                    size: 9
                    text: parent.isCopied ? Glyphs.CHECK : Glyphs.COPY
                    color: parent.isCopied ? view.look.green : view.look.fgDim
                  }

                  MouseArea {
                    id: userCopyArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      view.jarvis.copyText(msgItem.modelData.text)
                      view.copiedId = msgItem.modelData.id
                      view.copiedAll = false
                      copiedTimer.restart()
                    }
                  }
                }
              }
            }
          }

          // Dedicated live streaming / tool activity bubble
          Rectangle {
            id: liveBubble
            visible: view.showLiveBubble
            width: msgCol.width
            implicitHeight: liveCol.implicitHeight + view.look.s(14)
            height: implicitHeight
            radius: view.look.s(11)
            readonly property bool isErr: view.showUnrecordedError && !view.showLiveStream
            color: isErr ? Util.alpha(view.look.urgent, 0.12) : Util.alpha(view.look.fg, 0.055)
            border.width: 1
            border.color: isErr ? Util.alpha(view.look.urgent, 0.30) : Util.alpha(view.look.accent, 0.25)

            Column {
              id: liveCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: view.look.s(10)
              anchors.rightMargin: view.look.s(10)
              anchors.topMargin: view.look.s(7)
              spacing: view.look.s(4)

              Item {
                width: parent.width
                height: view.look.s(16)

                Row {
                  anchors.left: parent.left
                  anchors.right: liveElapsed.left
                  anchors.rightMargin: view.look.s(6)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: view.look.s(5)

                  Label {
                    anchors.verticalCenter: parent.verticalCenter
                    look: view.look
                    mono: true
                    size: 10
                    text: liveBubble.isErr ? Glyphs.ERROR : Glyphs.SPARKLE
                    color: liveBubble.isErr ? view.look.urgent : view.look.accent
                  }

                  Label {
                    anchors.verticalCenter: parent.verticalCenter
                    look: view.look
                    size: 10
                    weight: Font.DemiBold
                    text: liveBubble.isErr ? "Jarvis · error"
                      : (view.jarvis.statusLine || (view.jarvis.transcribing ? "Transcribing…" : "Thinking…"))
                    color: liveBubble.isErr ? view.look.urgent : view.look.fgDim
                  }

                  Beacon {
                    visible: !liveBubble.isErr
                    anchors.verticalCenter: parent.verticalCenter
                    look: view.look
                    size: view.look.s(6)
                    period: 900
                    color: view.look.accent
                  }
                }

                Label {
                  id: liveElapsed
                  visible: !liveBubble.isErr && view.jarvis.thinking
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  look: view.look
                  mono: true
                  size: 9.5
                  text: view.jarvis.elapsed
                  color: Util.alpha(view.look.fg, 0.45)
                }
              }

              // Rolling tool activity chips while agent runs commands/reads files
              Flow {
                visible: !liveBubble.isErr && view.jarvis.toolSteps.length > 0
                width: parent.width
                spacing: view.look.s(4)

                Repeater {
                  model: view.jarvis.toolSteps
                  Rectangle {
                    required property var modelData
                    height: view.look.s(16)
                    width: Math.min(liveCol.width, stepLbl.implicitWidth + view.look.s(10))
                    radius: view.look.s(5)
                    color: Util.alpha(view.look.accent, 0.10)
                    Label {
                      id: stepLbl
                      anchors.centerIn: parent
                      width: Math.min(implicitWidth, parent.width - view.look.s(8))
                      look: view.look
                      mono: true
                      size: 9
                      text: String(parent.modelData || "")
                      color: view.look.fgDim
                    }
                  }
                }
              }

              Label {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                maximumLineCount: 200
                lineHeight: 1.28
                look: view.look
                size: 11.5
                text: liveBubble.isErr ? view.jarvis.error : view.jarvis.streamingReply
                color: liveBubble.isErr ? view.look.urgent : view.look.fg
              }
            }
          }
        }
      }

      // Scrollbar thumb
      Rectangle {
        readonly property bool overflow: scroller.contentHeight > scroller.height + 2
        readonly property real thumbH: Math.min(scroller.height, Math.max(view.look.s(18),
          (scroller.height / Math.max(1, scroller.contentHeight)) * scroller.height))
        readonly property real maxScroll: Math.max(1, scroller.contentHeight - scroller.height)
        readonly property real frac: Math.max(0, Math.min(1, scroller.contentY / maxScroll))
        visible: overflow
        anchors.right: parent.right
        anchors.rightMargin: view.look.s(3)
        width: view.look.s(3)
        radius: width / 2
        y: scroller.y + frac * Math.max(0, scroller.height - thumbH)
        height: thumbH
        color: Util.alpha(view.look.fg, 0.24)
      }

      // Floating "↓ Latest" pill
      Rectangle {
        visible: !view.stickToBottom && scroller.contentHeight > scroller.height + 8
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bottomBanners.top
        anchors.bottomMargin: view.look.s(6)
        height: view.look.s(20)
        width: jumpLabel.implicitWidth + view.look.s(16)
        radius: height / 2
        color: Qt.tint(view.look.surface, Util.alpha(view.look.accent, jumpMouse.containsMouse ? 0.35 : 0.22))
        border.width: 1
        border.color: Util.alpha(view.look.accent, 0.45)

        Label {
          id: jumpLabel
          anchors.centerIn: parent
          look: view.look
          size: 10
          weight: Font.DemiBold
          text: "↓  Latest"
          color: view.look.fg
        }

        MouseArea {
          id: jumpMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: view.scrollToBottom(true)
        }
      }

      // Stacked bottom banners inside chat box (Slash Palette | Confirm | Queue | Notice | Listening)
      Column {
        id: bottomBanners
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // Inline Slash-Command Autocomplete Palette (shown when typing /...)
        Rectangle {
          visible: view.slashMatches.length > 0 && promptInput.activeFocus
          width: parent.width
          height: slashCol.implicitHeight + view.look.s(8)
          color: Qt.tint(view.look.surface, Util.alpha(view.look.accent, 0.08))

          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Util.alpha(view.look.accent, 0.28)
          }

          Column {
            id: slashCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: view.look.s(4)
            spacing: view.look.s(2)

            Repeater {
              model: view.slashMatches
              Rectangle {
                id: slashRow
                required property var modelData
                required property int index
                readonly property bool selected: index === Math.min(view.slashIdx, Math.max(0, view.slashMatches.length - 1))
                width: slashCol.width
                height: view.look.s(22)
                radius: view.look.s(6)
                color: selected || slashRowMouse.containsMouse ? Util.alpha(view.look.accent, 0.20) : "transparent"

                Row {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: view.look.s(8)
                  anchors.rightMargin: view.look.s(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: view.look.s(8)

                  Label {
                    look: view.look
                    mono: true
                    size: 10
                    weight: Font.DemiBold
                    text: slashRow.modelData.cmd.trim()
                    color: view.look.accent
                  }

                  Label {
                    look: view.look
                    size: 9.5
                    text: slashRow.modelData.desc
                    color: view.look.fgDim
                  }
                }

                MouseArea {
                  id: slashRowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: promptInput.applySlash(slashRow.modelData)
                }
              }
            }
          }
        }

        // Inline Safe-Mode destructive action confirmation bar
        Rectangle {
          visible: view.jarvis.hasPendingAction
          width: parent.width
          height: view.look.s(34)
          color: Util.alpha(view.look.orange, 0.16)

          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Util.alpha(view.look.orange, 0.35)
          }

          Label {
            anchors.left: parent.left
            anchors.leftMargin: view.look.s(10)
            anchors.right: confirmBtns.left
            anchors.rightMargin: view.look.s(8)
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10.5
            weight: Font.DemiBold
            text: Glyphs.SHIELD + "  " + (view.jarvis.pendingAction ? view.jarvis.pendingAction.label : "")
            color: view.look.fg
          }

          Row {
            id: confirmBtns
            anchors.right: parent.right
            anchors.rightMargin: view.look.s(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.look.s(5)

            Chip {
              look: view.look
              solid: true
              tone: view.look.orange
              textSize: 10
              text: "Confirm"
              onClicked: view.jarvis.confirmAction()
            }
            Chip {
              look: view.look
              tone: view.look.fgDim
              textSize: 10
              text: "Cancel"
              onClicked: view.jarvis.denyAction()
            }
          }
        }

        // Queued follow-up indicator
        Rectangle {
          visible: view.jarvis.queueCount > 0 && !view.jarvis.listening
          width: parent.width
          height: view.look.s(24)
          color: Util.alpha(view.look.accent, 0.12)

          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Util.alpha(view.look.accent, 0.25)
          }

          Label {
            anchors.left: parent.left
            anchors.leftMargin: view.look.s(10)
            anchors.right: clearQBtn.left
            anchors.rightMargin: view.look.s(6)
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10
            text: "Queued (" + view.jarvis.queueCount + "): " + String(view.jarvis.queuedPrompts[0] || "")
            color: view.look.fg
          }

          Label {
            id: clearQBtn
            anchors.right: parent.right
            anchors.rightMargin: view.look.s(10)
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10
            weight: Font.DemiBold
            text: "Clear"
            color: view.look.accent
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: view.jarvis.clearQueue()
            }
          }
        }

        // Transient notice bar
        Rectangle {
          visible: !view.jarvis.listening && view.jarvis.hasNotice && !view.jarvis.hasPendingAction
          width: parent.width
          height: view.look.s(24)
          color: Util.alpha(view.look.orange, 0.14)

          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Util.alpha(view.look.orange, 0.26)
          }

          Label {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: view.look.s(12)
            anchors.rightMargin: view.look.s(12)
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            size: 10
            weight: Font.Medium
            text: Glyphs.WARNING + "  " + view.jarvis.notice
            color: view.look.orange
          }
        }

        // Live listening bar
        Rectangle {
          visible: view.jarvis.listening
          width: parent.width
          height: view.look.s(30)
          color: Util.alpha(view.look.urgent, 0.14)

          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Util.alpha(view.look.urgent, 0.28)
          }

          Item {
            anchors.fill: parent
            anchors.leftMargin: view.look.s(12)
            anchors.rightMargin: view.look.s(12)

            Row {
              id: listenBars
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: view.look.s(3)

              Repeater {
                model: [0.35, 0.65, 1.0, 0.82, 0.55, 0.9, 0.6, 0.35]
                Rectangle {
                  required property real modelData
                  width: view.look.s(2.5)
                  height: view.look.s(4 + Math.min(1, view.jarvis.level * 1.6) * 14 * modelData)
                  radius: width / 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: view.look.urgent
                  Behavior on height { NumberAnimation { duration: view.look.ms(95); easing.type: Easing.OutCubic } }
                }
              }
            }

            Label {
              anchors.left: listenBars.right
              anchors.leftMargin: view.look.s(9)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              look: view.look
              size: 11
              weight: Font.Medium
              text: "Listening — stops on pause, or tap Send voice"
              color: view.look.fg
            }
          }
        }
      }
    }

    // ---------------- 2. PC Control Deck ("Master of My PC")
    Flickable {
      visible: view.activeTab === "control"
      anchors.fill: parent
      anchors.margins: view.look.s(10)
      contentWidth: width
      contentHeight: ctrlCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: ctrlCol
        width: parent.width
        spacing: view.look.s(8)

        // Live health summary banner
        Rectangle {
          width: parent.width
          height: healthCol.implicitHeight + view.look.s(12)
          radius: view.look.s(10)
          color: view.vitalWarnings.length > 0 ? Util.alpha(view.look.orange, 0.12) : Util.alpha(view.look.fg, 0.05)
          border.width: 1
          border.color: view.vitalWarnings.length > 0 ? Util.alpha(view.look.orange, 0.28) : Util.alpha(view.look.fg, 0.07)

          Column {
            id: healthCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: view.look.s(8)
            spacing: view.look.s(3)

            Label {
              width: parent.width
              look: view.look
              size: 11
              weight: Font.DemiBold
              text: view.vitalWarnings.length > 0
                ? (Glyphs.WARNING + "  " + view.vitalWarnings.join(" · "))
                : (Glyphs.CHECK + "  PC Systems Healthy")
              color: view.vitalWarnings.length > 0 ? view.look.orange : view.look.green
            }

            Label {
              width: parent.width
              look: view.look
              mono: true
              size: 9.5
              text: "GPU " + (view.gpuVitals.usedGb || 0) + "/" + (view.gpuVitals.totalGb || 0) + "G ("
                + (view.gpuVitals.vramPct || 0) + "%) · "
                + (view.gpuVitals.busyPct || 0) + "% load · "
                + Math.round(Number(view.gpuVitals.tempC || 0)) + "°C · "
                + "Wave:3 " + (view.rigVitals.wave3Alsa !== false ? "OK" : "ERR")
                + " · STT " + (view.vitals.sttOk !== false ? "OK" : "OFF")
              color: view.look.fgDim
            }
          }
        }

        // Multi-Step PC Rituals Row (1 click, whole rig ready)
        Row {
          width: parent.width
          spacing: view.look.s(5)
          readonly property real ritualW: (width - view.look.s(15)) / 4

          Repeater {
            model: [
              { id: "gaming", label: "Gaming Prep", tone: "accent" },
              { id: "stream", label: "Stream Prep", tone: "green" },
              { id: "focus", label: "Focus 25m", tone: "accent" },
              { id: "recover", label: "Rig Recover", tone: "orange" }
            ]
            Rectangle {
              required property var modelData
              width: parent.ritualW
              height: view.look.s(26)
              radius: view.look.s(8)
              readonly property color rTone: modelData.tone === "green" ? view.look.green
                : (modelData.tone === "orange" ? view.look.orange : view.look.accent)
              color: Util.alpha(rTone, rMouse.containsMouse ? 0.28 : 0.15)
              border.width: 1
              border.color: Util.alpha(rTone, rMouse.containsMouse ? 0.55 : 0.30)

              Label {
                anchors.centerIn: parent
                look: view.look
                size: 9.5
                weight: Font.DemiBold
                text: parent.modelData.label
                color: view.look.fg
              }

              MouseArea {
                id: rMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  view.jarvis.runQuick(parent.modelData.id)
                  view.activeTab = "chat"
                }
              }
            }
          }
        }

        // Quick Audio & Universal Media Bar
        Row {
          width: parent.width
          spacing: view.look.s(4)
          readonly property real aW: (width - view.look.s(28)) / 8

          Repeater {
            model: [
              { label: Glyphs.PREVIOUS, cmd: "quick:media-prev", tip: "Previous track / video" },
              { label: Glyphs.PLAY, cmd: "quick:media-toggle", tip: "Play / Pause active media" },
              { label: Glyphs.NEXT, cmd: "quick:media-next", tip: "Next track / video" },
              { label: "Vol−", cmd: "quick:vol-down", tip: "Lower volume 10%" },
              { label: view.audioVitals.muted ? "Unmt" : "Mute", cmd: "quick:audio-mute-toggle", tip: "Toggle audio mute" },
              { label: "Vol+", cmd: "quick:vol-up", tip: "Raise volume 10%" },
              { label: "Hdst", cmd: "ask:/output headset", tip: "Switch audio output to Headset" },
              { label: "Spkr", cmd: "ask:/output speakers", tip: "Switch audio output to Speakers" }
            ]
            Rectangle {
              required property var modelData
              width: parent.aW
              height: view.look.s(24)
              radius: view.look.s(7)
              color: Util.alpha(view.look.fg, aMouse.containsMouse ? 0.16 : 0.07)
              border.width: 1
              border.color: Util.alpha(view.look.fg, aMouse.containsMouse ? 0.25 : 0.10)

              Label {
                anchors.centerIn: parent
                look: view.look
                mono: true
                size: 9.5
                weight: Font.Medium
                text: parent.modelData.label
                color: view.look.fg
              }

              MouseArea {
                id: aMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: {
                  if (containsMouse) { view.dynamicTip = parent.modelData.tip; view.dynamicTipBottom = true }
                  else if (view.dynamicTip === parent.modelData.tip) view.dynamicTip = ""
                }
                onClicked: {
                  var c = parent.modelData.cmd
                  if (c.indexOf("quick:") === 0) view.jarvis.runQuick(c.slice(6))
                  else if (c.indexOf("ask:") === 0) view.jarvis.ask(c.slice(4))
                }
              }
            }
          }
        }

        // 1-Click PC Master Action Grid (2 columns)
        Grid {
          width: parent.width
          columns: view.stage.jarvisWide ? 3 : 2
          columnSpacing: view.look.s(6)
          rowSpacing: view.look.s(6)

          readonly property real cellW: (width - (columns - 1) * columnSpacing) / columns

          Repeater {
            model: [
              { id: "gamemode", label: "Game Mode", sub: "Toggle AI VRAM", tone: "accent" },
              { id: "reclaim", label: "Reclaim VRAM", sub: "Stop local STT GPU", tone: "accent" },
              { id: "clip", label: "Save 30s Clip", sub: "Replay buffer", tone: "green" },
              { id: "record", label: "Record Screen", sub: "Start / stop", tone: "urgent" },
              { id: "discord-mute", label: "Mute Discord", sub: "Toggle mic", tone: "fg" },
              { id: "messages", label: "Google Messages", sub: Number(view.vitals.unreadMessages || 0) > 0 ? (view.vitals.unreadMessages + " unread texts") : "Open SMS texts", tone: Number(view.vitals.unreadMessages || 0) > 0 ? "green" : "accent" },
              { id: "hq", label: "Cornerstone HQ", sub: "Summon window", tone: "fg" },
              { id: "sunshine", label: "Sunshine", sub: view.rigVitals.sunshine ? "Running" : "Stopped", tone: view.rigVitals.sunshine ? "green" : "fg" },
              { id: "lanmouse", label: "LAN Mouse", sub: view.rigVitals.lanMouse ? "Running" : "Stopped", tone: view.rigVitals.lanMouse ? "green" : "fg" },
              { id: "fix-audio", label: "Restart Audio", sub: "PipeWire stack", tone: "orange" },
              { id: "fix-wave3", label: "Reset Wave:3", sub: "USB recovery", tone: "orange" },
              { id: "diagnose-crash", label: "Diagnose Crash", sub: "coredumpctl + AI", tone: "urgent" },
              { id: "check-plugins", label: "Check Plugins", sub: "Full health audit", tone: "accent" }
            ]

            Rectangle {
              required property var modelData
              width: parent.cellW
              height: view.look.s(38)
              radius: view.look.s(9)
              readonly property color tileTone: modelData.tone === "accent" ? view.look.accent
                : (modelData.tone === "green" ? view.look.green
                : (modelData.tone === "orange" ? view.look.orange
                : (modelData.tone === "urgent" ? view.look.urgent : view.look.fg)))
              color: Util.alpha(tileTone, tileMouse.containsMouse ? 0.18 : 0.08)
              border.width: 1
              border.color: Util.alpha(tileTone, tileMouse.containsMouse ? 0.42 : 0.16)

              Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: view.look.s(9)
                anchors.rightMargin: view.look.s(9)
                anchors.verticalCenter: parent.verticalCenter
                spacing: view.look.s(1)

                Label {
                  width: parent.width
                  look: view.look
                  size: 10.5
                  weight: Font.DemiBold
                  text: parent.parent.modelData.label
                  color: view.look.fg
                }

                Label {
                  width: parent.width
                  look: view.look
                  size: 9
                  text: parent.parent.modelData.sub
                  color: view.look.fgDim
                }
              }

              MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  view.jarvis.runQuick(parent.modelData.id)
                  if (parent.modelData.id === "diagnose-crash" || parent.modelData.id === "check-plugins") {
                    view.activeTab = "chat"
                  }
                }
              }
            }
          }
        }

        // Jarvis Intelligence & Safety Toggles
        Row {
          width: parent.width
          spacing: view.look.s(6)

          Rectangle {
            width: (parent.width - view.look.s(6)) / 2
            height: view.look.s(30)
            radius: view.look.s(8)
            color: Util.alpha(view.jarvis.safeMode ? view.look.green : view.look.fg, safeMouse.containsMouse ? 0.18 : 0.08)
            border.width: 1
            border.color: Util.alpha(view.jarvis.safeMode ? view.look.green : view.look.fg, 0.20)
            Label {
              anchors.centerIn: parent
              look: view.look
              size: 10
              weight: Font.DemiBold
              text: Glyphs.SHIELD + "  Safe Mode: " + (view.jarvis.safeMode ? "ON" : "OFF")
              color: view.jarvis.safeMode ? view.look.green : view.look.fgDim
            }
            MouseArea {
              id: safeMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: view.jarvis.toggleSafe()
            }
          }

          Rectangle {
            width: (parent.width - view.look.s(6)) / 2
            height: view.look.s(30)
            radius: view.look.s(8)
            color: Util.alpha(view.jarvis.contextEnabled ? view.look.accent : view.look.fg, ctxMouse.containsMouse ? 0.18 : 0.08)
            border.width: 1
            border.color: Util.alpha(view.jarvis.contextEnabled ? view.look.accent : view.look.fg, 0.20)
            Label {
              anchors.centerIn: parent
              look: view.look
              size: 10
              weight: Font.DemiBold
              text: Glyphs.SPARKLE + "  PC Context: " + (view.jarvis.contextEnabled ? "ON" : "OFF")
              color: view.jarvis.contextEnabled ? view.look.accent : view.look.fgDim
            }
            MouseArea {
              id: ctxMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: view.jarvis.toggleContext()
            }
          }
        }
      }
    }

    // ---------------- 3. Recent Chats View
    Item {
      visible: view.activeTab === "threads"
      anchors.fill: parent

      Item {
        id: threadsHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: view.look.s(12)
        anchors.rightMargin: view.look.s(10)
        anchors.topMargin: view.look.s(8)
        height: view.look.s(22)

        Label {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          look: view.look
          size: 11
          weight: Font.DemiBold
          text: "Recent chats"
          color: view.look.fg
        }

        Rectangle {
          visible: view.threadList.length > 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          height: view.look.s(20)
          width: clearLbl.implicitWidth + view.look.s(14)
          radius: height / 2
          color: Util.alpha(view.confirmClear ? view.look.urgent : view.look.fg,
                            clearMouse.containsMouse ? 0.18 : 0.08)

          Label {
            id: clearLbl
            anchors.centerIn: parent
            look: view.look
            size: 10
            weight: Font.DemiBold
            text: view.confirmClear ? "Confirm clear all" : "Clear all"
            color: view.confirmClear ? view.look.urgent : view.look.fgDim
          }

          MouseArea {
            id: clearMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (!view.confirmClear) {
                view.confirmClear = true
                confirmClearTimer.restart()
              } else {
                view.confirmClear = false
                view.activeTab = "chat"
                view.jarvis.clearHistory()
              }
            }
          }
        }
      }

      Label {
        visible: view.threadList.length === 0
        anchors.centerIn: parent
        look: view.look
        size: 12
        text: "No saved chats yet"
        color: view.look.fgDim
      }

      ListView {
        visible: view.threadList.length > 0
        anchors.top: threadsHeader.bottom
        anchors.topMargin: view.look.s(6)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: view.look.s(8)
        anchors.rightMargin: view.look.s(8)
        anchors.bottomMargin: view.look.s(8)
        clip: true
        spacing: view.look.s(5)
        boundsBehavior: Flickable.StopAtBounds
        model: view.threadList

        delegate: Rectangle {
          id: threadRow
          required property var modelData
          readonly property bool isActive: modelData.id !== "" && modelData.id === view.jarvis.threadId
          readonly property string whenText: JarvisHistory.formatThreadTime(modelData.updatedAt, view.jarvis.now, view.twelveHour)
          width: ListView.view.width
          height: view.look.s(42)
          radius: view.look.s(10)
          color: isActive
            ? Util.alpha(view.look.accent, rowMouse.containsMouse ? 0.18 : 0.12)
            : Util.alpha(view.look.fg, rowMouse.containsMouse ? 0.09 : 0.04)
          border.width: 1
          border.color: isActive ? Util.alpha(view.look.accent, 0.35) : Util.alpha(view.look.fg, 0.05)

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              view.activeTab = "chat"
              view.confirmClear = false
              view.stickToBottom = true
              if (!threadRow.isActive) view.jarvis.loadThread(threadRow.modelData.id)
            }
          }

          Column {
            anchors.left: parent.left
            anchors.leftMargin: view.look.s(10)
            anchors.right: delBtn.left
            anchors.rightMargin: view.look.s(6)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.look.s(2)

            Label {
              width: parent.width
              look: view.look
              size: 11
              weight: threadRow.isActive ? Font.DemiBold : Font.Medium
              text: threadRow.modelData.title
              color: view.look.fg
            }

            Label {
              width: parent.width
              look: view.look
              mono: true
              size: 9
              text: (threadRow.isActive ? "Active · " : "")
                + threadRow.modelData.turnCount + (threadRow.modelData.turnCount === 1 ? " turn" : " turns")
                + (threadRow.whenText !== "" ? " · " + threadRow.whenText : "")
              color: threadRow.isActive ? view.look.accent : view.look.fgDim
            }
          }

          RoundButton {
            id: delBtn
            anchors.right: parent.right
            anchors.rightMargin: view.look.s(6)
            anchors.verticalCenter: parent.verticalCenter
            look: view.look
            glyphSize: 11
            glyph: Glyphs.TRASH
            color: view.look.fgDim
            opacity: rowMouse.containsMouse ? 1.0 : 0.45
            onClicked: view.jarvis.deleteThread(threadRow.modelData.id)
          }
        }
      }
    }
  }

  // ---- Pending Attachments Pill Strip (Screen / Clipboard)
  Row {
    id: attachRow
    visible: view.activeTab === "chat" && view.hasAttachments
    x: view.pad
    y: inputRow.y - height - view.look.s(5)
    height: visible ? view.look.s(20) : 0
    spacing: view.look.s(6)

    Rectangle {
      visible: Boolean(view.jarvis.attachments && view.jarvis.attachments.hasScreenshot)
      height: view.look.s(20)
      width: scrLbl.implicitWidth + view.look.s(14)
      radius: height / 2
      color: Util.alpha(view.look.accent, 0.16)
      border.width: 1; border.color: Util.alpha(view.look.accent, 0.35)
      Label {
        id: scrLbl
        anchors.centerIn: parent
        look: view.look; size: 9.5; weight: Font.DemiBold
        text: Glyphs.SCREENSHOT + "  Screen attached"
        color: view.look.accent
      }
    }

    Repeater {
      model: view.mediaAttachments
      Rectangle {
        required property var modelData
        height: view.look.s(20)
        width: Math.min(view.look.s(155), mfLbl.implicitWidth + view.look.s(14))
        radius: height / 2
        color: Util.alpha(view.look.accent, 0.16)
        border.width: 1; border.color: Util.alpha(view.look.accent, 0.35)
        Label {
          id: mfLbl
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width - view.look.s(10))
          look: view.look; size: 9.5; weight: Font.DemiBold
          text: String(parent.modelData.kind || "file").toUpperCase() + ": " + String(parent.modelData.label || "")
          color: view.look.accent
        }
      }
    }

    Rectangle {
      visible: Boolean(view.jarvis.attachments && view.jarvis.attachments.hasClipboard)
      height: view.look.s(20)
      width: cbLbl.implicitWidth + view.look.s(14)
      radius: height / 2
      color: Util.alpha(view.look.green, 0.16)
      border.width: 1; border.color: Util.alpha(view.look.green, 0.35)
      Label {
        id: cbLbl
        anchors.centerIn: parent
        look: view.look; size: 9.5; weight: Font.DemiBold
        text: Glyphs.PASTE + "  Clipboard attached"
        color: view.look.green
      }
    }

    Rectangle {
      height: view.look.s(20)
      width: clrAttLbl.implicitWidth + view.look.s(12)
      radius: height / 2
      color: Util.alpha(view.look.fg, 0.10)
      Label {
        id: clrAttLbl
        anchors.centerIn: parent
        look: view.look; size: 9.5
        text: "× Clear"
        color: view.look.fgDim
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: view.jarvis.clearAttachments()
      }
    }
  }

  // ---- Upgraded Multi-Line Composer + Attach Controls
  Item {
    id: inputRow
    visible: view.activeTab === "chat"
    x: view.pad
    y: footer.y - height - view.look.s(7)
    width: parent.width - view.pad * 2
    height: Math.max(view.look.s(30), Math.min(view.look.s(66), promptInput.contentHeight + view.look.s(14)))

    Row {
      id: attachBtns
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.look.s(3)

      RoundButton {
        id: screenBtn
        look: view.look
        glyphSize: 12
        glyph: Glyphs.SCREENSHOT
        backed: Boolean(view.jarvis.attachments && view.jarvis.attachments.hasScreenshot)
        color: backed ? view.look.accent : view.look.fgDim
        onClicked: view.jarvis.attachScreen()
      }

      RoundButton {
        id: clipBtn
        look: view.look
        glyphSize: 12
        glyph: Glyphs.PASTE
        backed: Boolean(view.jarvis.attachments && (view.jarvis.attachments.hasClipboard || view.jarvis.attachments.hasMedia))
        color: backed ? view.look.green : view.look.fgDim
        onClicked: view.jarvis.attachClipboard()
      }
    }

    Chip {
      id: sendBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      look: view.look
      solid: promptInput.text.trim() !== ""
      tone: promptInput.text.trim() !== "" ? view.look.accent : view.look.fgDim
      textSize: 11
      text: (view.jarvis.thinking || view.jarvis.transcribing) ? "Queue" : "Send"
      onClicked: promptInput.submit()
    }

    Rectangle {
      anchors.left: attachBtns.right
      anchors.leftMargin: view.look.s(5)
      anchors.right: sendBtn.left
      anchors.rightMargin: view.look.s(6)
      height: parent.height
      radius: view.look.s(15)
      color: view.look.fgFaint
      border.width: 1
      border.color: promptInput.activeFocus ? view.look.accent : Util.alpha(view.look.fg, 0.08)

      Flickable {
        id: inputFlick
        anchors.fill: parent
        anchors.leftMargin: view.look.s(12)
        anchors.rightMargin: view.look.s(12)
        anchors.topMargin: view.look.s(7)
        anchors.bottomMargin: view.look.s(7)
        contentWidth: width
        contentHeight: promptInput.contentHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TextEdit {
          id: promptInput
          width: inputFlick.width
          wrapMode: TextEdit.Wrap
          font.family: view.look.sans
          font.pixelSize: view.look.f(11)
          color: view.look.fg
          selectionColor: Util.alpha(view.look.accent, 0.5)
          renderType: Text.NativeRendering
          selectByMouse: true

          onActiveFocusChanged: {
            if (activeFocus) view.stage.jarvisTyping = true
          }

          onCursorRectangleChanged: {
            if (cursorRectangle.y < inputFlick.contentY) {
              inputFlick.contentY = cursorRectangle.y
            } else if (cursorRectangle.y + cursorRectangle.height > inputFlick.contentY + inputFlick.height) {
              inputFlick.contentY = cursorRectangle.y + cursorRectangle.height - inputFlick.height
            }
          }

          function submit(forceInterrupt) {
            var q = text.trim()
            if (q === "") return
            text = ""
            view.promptHistIdx = -1
            view.promptDraft = ""
            view.slashIdx = 0
            view.stage.jarvisTyping = false
            view.stickToBottom = true
            if (forceInterrupt) view.jarvis.interrupt(q)
            else view.jarvis.ask(q)
          }

          function applySlash(item) {
            if (!item) return
            view.slashIdx = 0
            if (item.runNow) {
              text = item.cmd.trim()
              submit(false)
            } else {
              text = item.cmd
              cursorPosition = text.length
              forceActiveFocus()
            }
          }

          onTextChanged: view.slashIdx = 0

          Keys.onPressed: function(event) {
            // Power-user keyboard shortcuts
            if (event.modifiers & Qt.ControlModifier) {
              if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true
                submit(true)
                return
              }
              if (event.key === Qt.Key_K) {
                event.accepted = true
                view.activeTab = view.activeTab === "control" ? "chat" : "control"
                if (view.activeTab === "control") view.jarvis.refreshVitals()
                return
              }
              if (event.key === Qt.Key_W) {
                event.accepted = true
                view.stage.jarvisWide = !view.stage.jarvisWide
                return
              }
              if (event.key === Qt.Key_N) {
                event.accepted = true
                view.stickToBottom = true
                view.jarvis.reset()
                return
              }
            }

            // Slash-command autocomplete navigation
            if (view.slashMatches.length > 0) {
              if (event.key === Qt.Key_Tab) {
                event.accepted = true
                var pick = view.slashMatches[Math.min(view.slashIdx, view.slashMatches.length - 1)]
                applySlash(pick)
                return
              }
              if (event.key === Qt.Key_Down) {
                event.accepted = true
                view.slashIdx = (view.slashIdx + 1) % view.slashMatches.length
                return
              }
              if (event.key === Qt.Key_Up) {
                event.accepted = true
                view.slashIdx = (view.slashIdx - 1 + view.slashMatches.length) % view.slashMatches.length
                return
              }
            }

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false
              } else {
                event.accepted = true
                submit(false)
              }
            } else if (event.key === Qt.Key_Up && cursorPosition === 0) {
              var prompts = JarvisHistory.userPromptHistory(view.historyList)
              if (prompts.length > 0) {
                event.accepted = true
                if (view.promptHistIdx === -1) {
                  view.promptDraft = text
                  view.promptHistIdx = prompts.length - 1
                } else if (view.promptHistIdx > 0) {
                  view.promptHistIdx -= 1
                }
                text = prompts[view.promptHistIdx]
                cursorPosition = text.length
              }
            } else if (event.key === Qt.Key_Down && view.promptHistIdx !== -1 && cursorPosition === text.length) {
              var prompts2 = JarvisHistory.userPromptHistory(view.historyList)
              event.accepted = true
              if (view.promptHistIdx < prompts2.length - 1) {
                view.promptHistIdx += 1
                text = prompts2[view.promptHistIdx]
              } else {
                view.promptHistIdx = -1
                text = view.promptDraft
              }
              cursorPosition = text.length
            } else if (event.key === Qt.Key_Escape) {
              event.accepted = true
              if (text !== "") {
                view.stage.jarvisTyping = false
              } else {
                view.stage.jarvisTyping = false
                view.stage.collapse()
              }
            }
          }

          Label {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            visible: promptInput.text === ""
            look: view.look
            size: 11
            text: (view.jarvis.thinking || view.jarvis.transcribing)
              ? "Queue a follow-up… (Enter to queue)"
              : "Ask Jarvis or type /help… (Shift+Enter newline)"
            color: view.look.fgDim
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        enabled: !promptInput.activeFocus
        onClicked: {
          view.stage.jarvisTyping = true
          promptInput.forceActiveFocus()
        }
      }
    }
  }

  // ---- Footer Actions
  Item {
    id: footer
    x: view.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: view.pad - view.look.s(2)
    width: parent.width - view.pad * 2
    height: view.look.s(30)

    Row {
      visible: view.activeTab === "chat"
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.look.s(7)

      Chip {
        id: talkBtn
        look: view.look
        solid: !view.jarvis.busy || view.jarvis.listening
        tone: view.jarvis.busy ? view.look.urgent : view.look.accent
        textSize: 11
        text: view.jarvis.listening ? (Glyphs.STOP + "  Send voice")
          : (view.jarvis.busy ? (Glyphs.STOP + "  Stop")
          : (view.jarvis.hasHistory ? (Glyphs.MIC + "  Follow up") : (Glyphs.MIC + "  Talk")))
        onClicked: {
          if (view.jarvis.listening) view.jarvis.listen()
          else if (view.jarvis.busy) view.jarvis.stop()
          else view.jarvis.listen()
        }
      }

      Chip {
        id: agyBtn
        // Only when the island's "handoff" setting names a command.
        visible: view.jarvis.handoff !== ""
        look: view.look
        tone: view.look.fg
        textSize: 11
        text: Glyphs.OPEN_LINK + "  Open in terminal"
        onClicked: view.jarvis.popOut()
      }
    }

    Row {
      visible: view.activeTab === "chat" && (view.jarvis.turnCount > 0 || view.jarvis.hasHistory)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.look.s(5)

      RoundButton {
        id: copyAllBtn
        visible: view.historyList.length > 0
        look: view.look
        glyphSize: 12
        backed: true
        glyph: view.copiedAll ? Glyphs.CHECK : Glyphs.COPY
        color: view.copiedAll ? view.look.green : view.look.fgDim
        onClicked: {
          view.jarvis.copyConversation()
          view.copiedId = ""
          view.copiedAll = true
          copiedTimer.restart()
        }
      }

      Chip {
        id: newBtn
        look: view.look
        tone: view.look.fgDim
        textSize: 11
        text: Glyphs.REFRESH + "  New"
        onClicked: {
          view.stickToBottom = true
          view.jarvis.reset()
        }
      }
    }

    Label {
      visible: view.activeTab === "chat" && view.jarvis.turnCount === 0 && !view.jarvis.hasHistory && !view.jarvis.busy
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      look: view.look
      size: 10
      text: "Right-click ✦ for quick voice"
      color: Util.alpha(view.look.fg, 0.42)
    }

    Chip {
      visible: view.activeTab !== "chat"
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      look: view.look
      tone: view.look.fg
      textSize: 11
      text: Glyphs.BACK + "  Back to chat"
      onClicked: {
        view.confirmClear = false
        view.activeTab = "chat"
      }
    }

    Chip {
      visible: view.activeTab === "threads"
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      look: view.look
      solid: true
      tone: view.look.accent
      textSize: 11
      text: Glyphs.PLUS + "  New chat"
      onClicked: {
        view.confirmClear = false
        view.activeTab = "chat"
        view.stickToBottom = true
        view.jarvis.reset()
      }
    }

    Chip {
      visible: view.activeTab === "control"
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      look: view.look
      tone: view.look.accent
      textSize: 11
      text: Glyphs.REFRESH + "  Refresh vitals"
      onClicked: view.jarvis.refreshVitals()
    }
  }

  // ---- Crisp Floating Hover Tooltip Pill (zero Wayland popup clipping!)
  Rectangle {
    id: hoverTipPill
    z: 200
    visible: opacity > 0.01
    opacity: view.activeTip !== "" ? 1.0 : 0.0
    anchors.horizontalCenter: parent.horizontalCenter
    y: view.activeTipBottom ? (transcriptBox.y + transcriptBox.height - height - view.look.s(6)) : (transcriptBox.y + view.look.s(6))
    height: view.look.s(22)
    width: Math.min(parent.width - view.pad * 2, tipLabel.implicitWidth + view.look.s(18))
    radius: height / 2
    color: Qt.tint(view.look.surface, Util.alpha(view.look.accent, 0.22))
    border.width: 1
    border.color: Util.alpha(view.look.accent, 0.50)

    Behavior on opacity { NumberAnimation { duration: view.look.ms(110); easing.type: Easing.OutCubic } }

    Label {
      id: tipLabel
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - view.look.s(14))
      horizontalAlignment: Text.AlignHCenter
      look: view.look
      size: 10
      weight: Font.Medium
      text: view.activeTip
      color: view.look.fg
    }
  }
}

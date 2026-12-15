import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../lib/Glyphs.js" as Glyphs

// The island's window: a click-through layer-shell strip across the top of
// one monitor, holding the island's body, its status light, its views, the
// split-off bubble and (optionally) a glow in the music's colour. Only the
// island and the bubble take the pointer.
PanelWindow {
  id: win

  property var island: null
  readonly property var look: island.look
  readonly property var stage: island.stage
  readonly property var settings: island.settings

  // ---- where
  readonly property var targetScreen: {
    // Qt offers an unnamed placeholder when the last output goes away, and
    // Hyprland can briefly show its FALLBACK output while reconnecting.
    var screens = Quickshell.screens.filter(function(s) { return s.name !== "" && s.name !== "FALLBACK" })
    if (screens.length === 0) return null
    var wanted = settings.monitor
    if (wanted === "focused" && Hyprland.focusedMonitor) wanted = Hyprland.focusedMonitor.name
    return screens.filter(function(s) { return s.name === wanted })[0] || screens[0]
  }

  screen: targetScreen
  visible: guard.ready
  color: "transparent"
  anchors { top: true; left: true; right: true }
  // Tall enough for the biggest view (Jarvis Command Center, full inbox, or outputs).
  implicitHeight: look.s(580) + topMargin

  readonly property int topMargin: settings.notch ? 0 : look.s(settings.topMargin)

  WlrLayershell.namespace: "dynamic-island"
  WlrLayershell.layer: settings.overlayLayer ? WlrLayer.Overlay : WlrLayer.Top
  // The keyboard only while the calendar's link field or Jarvis's composer is up.
  // Otherwise the island never takes focus from the app in front.
  WlrLayershell.keyboardFocus: stage.typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  exclusionMode: settings.reserveSpace ? ExclusionMode.Normal : ExclusionMode.Ignore
  exclusiveZone: settings.reserveSpace ? look.s(32) + topMargin : 0

  Shortcut {
    sequence: "Escape"
    enabled: win.stage.calendarAdding && win.stage.view === "calendar-expanded"
    onActivated: {
      win.stage.calendarAdding = false
    }
  }

  mask: Region {
    item: body
    Region { item: bubble; intersection: Intersection.Combine }
    Region { item: jarvisOrb; intersection: Intersection.Combine }
  }

  SurfaceGuard {
    id: guard
    window: win
    targetScreen: win.targetScreen
  }

  Binding {
    target: win.look
    property: "devicePixelRatio"
    value: win.devicePixelRatio > 0 ? win.devicePixelRatio : 1
  }

  // ---- the status light's state
  readonly property var lipState: {
    var v = stage.view
    var hud = island.hud.current
    var clocks = island.clocks
    var item = island.activities.current
    if (v === "hud-progress" && hud)
      return { tone: look.tone(hud.tone || "fg"), level: 0.95, progress: Math.min(1, Math.max(0, Number(hud.value) || 0)) }
    if (v === "timer" || (v === "clock-expanded" && clocks.timerActive))
      return { tone: look.orange, level: clocks.timerPaused ? 0.35 : 0.95, progress: 1 - clocks.timerProgress }
    if (v === "stopwatch" || v === "clock-expanded")
      return { tone: look.accent, level: clocks.stopwatchRunning ? 0.8 : 0.3, pulse: clocks.stopwatchRunning, period: 2000 }
    if (v.indexOf("recording") === 0)
      return { tone: look.urgent, level: 0.95, pulse: true, period: 1600 }
    if (v === "dictation" || v === "dictation-expanded")
      return { tone: island.dictation.listening ? look.urgent : look.accent, level: 0.9, pulse: true,
               period: island.dictation.listening ? 1600 : 1000 }
    if (v === "jarvis" || v === "jarvis-expanded") {
      if (island.jarvis.listening) return { tone: look.urgent, level: 0.95, pulse: true, period: 1400 }
      if (island.jarvis.speaking) return { tone: look.green, level: 0.9, pulse: true, period: 1100 }
      if (island.jarvis.busy) return { tone: look.accent, level: 0.9, pulse: true, period: 1000 }
      return { tone: look.accent, level: 0.65 }
    }
    if ((v === "activity" || v === "activity-expanded") && item)
      return item.progress >= 0 ? { tone: look.tone(item.color), level: 0.95, progress: item.progress }
                                : { tone: look.tone(item.color), level: 0.8, pulse: true, period: 1800 }
    if (v === "media" || v === "hud-track" || v === "media-expanded")
      return { tone: island.media.tint, level: island.media.playing ? (v === "media-expanded" ? 0.6 : 0.9) : 0.25,
               pulse: island.media.playing, period: 900 }
    if (v === "notification" || v === "notification-actions")
      return { tone: stage.banner && stage.banner.critical ? look.urgent : look.accent, level: 0.55 }
    if ((v === "hud-label" || v === "hud-toast") && hud)
      return { tone: look.tone(hud.tone || "accent"), level: 0.85 }
    if (v === "mic")
      return { tone: island.privacy.cameraInUse ? look.green : look.orange, level: 0.85, pulse: true, period: 2400 }
    if (v === "calendar")
      return { tone: look.accent, level: 0.85, pulse: true, period: 2400 }
    if (v === "inbox")
      return { tone: look.accent, level: 0.6 }
    if (stage.resting)
      return { tone: look.accent, level: v === "idle-hover" ? 0.6 : 0.32 }
    return { tone: look.accent, level: 0.2 }
  }

  Item {
    id: stage_
    anchors.fill: parent

    // Inspects browser temp MPRIS art files (e.g. /tmp/.com.google.Chrome.XXXX)
    // inside the PanelWindow where Canvas.available is true, distinguishing
    // opaque album art from transparent browser logos.
    Image {
      id: browserArtMeasure
      visible: false
      cache: false
      asynchronous: true
      source: win.island.media.isBrowserArt ? win.island.media.rawArtUrl : ""
      onStatusChanged: {
        var url = win.island.media.rawArtUrl
        if (!win.island.media.isBrowserArt || !url) return
        if (status === Image.Error) win.island.media.reportBrowserArt(url, 0, 0, null)
        else if (status === Image.Ready) browserArtProbe.inspect(url)
      }
    }

    Canvas {
      id: browserArtProbe
      width: 16
      height: 16
      opacity: 0
      enabled: false
      renderTarget: Canvas.Image
      property string pendingUrl: ""

      function inspect(url) {
        if (!url) return
        pendingUrl = url
        if (!available) return
        if (isImageLoaded(url)) unloadImage(url)
        loadImage(url)
      }

      onAvailableChanged: {
        if (available && pendingUrl !== "" && pendingUrl === win.island.media.rawArtUrl)
          inspect(pendingUrl)
      }

      onImageLoaded: {
        var url = pendingUrl
        if (!url || url !== win.island.media.rawArtUrl) return
        if (isImageError(url)) {
          win.island.media.reportBrowserArt(url, 0, 0, null)
          return
        }
        var w = browserArtMeasure.implicitWidth
        var h = browserArtMeasure.implicitHeight
        var alphas = null
        if (available) {
          var ctx = getContext("2d")
          if (ctx) {
            ctx.clearRect(0, 0, width, height)
            ctx.drawImage(url, 0, 0, width, height)
            var d = ctx.getImageData(0, 0, width, height).data
            if (d && d.length >= width * height * 4) {
              alphas = [
                d[3],
                d[(width - 1) * 4 + 3],
                d[((height - 1) * width) * 4 + 3],
                d[(height * width - 1) * 4 + 3]
              ]
            }
          }
        }
        win.island.media.reportBrowserArt(url, w, h, alphas)
        unloadImage(url)
      }
    }

    // The body's size follows the current view's: a quick ease-out, the
    // shell's motion, instead of a spring.
    property real w: win.look.s(win.stage.target.w)
    property real h: win.look.s(win.stage.target.h)
    property real r: win.look.s(win.stage.target.r)

    Behavior on w { NumberAnimation { duration: win.look.ms(260); easing.type: Easing.Bezier; easing.bezierCurve: win.look.easeOut } }
    Behavior on h { NumberAnimation { duration: win.look.ms(260); easing.type: Easing.Bezier; easing.bezierCurve: win.look.easeOut } }
    Behavior on r { NumberAnimation { duration: win.look.ms(260); easing.type: Easing.Bezier; easing.bezierCurve: win.look.easeOut } }

    readonly property bool settled: Math.abs(w - win.look.s(win.stage.target.w)) < win.look.s(18)
      && Math.abs(h - win.look.s(win.stage.target.h)) < win.look.s(12)

    // The fillets that blend a notch into the screen's edge.
    readonly property real ear: win.look.s(9)

    // A soft light behind the island in the music's colour while it plays
    // ("glow": true). Only this goes through a blur; the body never does.
    Rectangle {
      id: glow
      readonly property bool lit: win.settings.glow && win.island.media.playing
        && ["media", "media-expanded", "hud-track"].indexOf(win.stage.view) !== -1
      x: body.x - win.look.s(4)
      y: body.y + win.look.s(2)
      width: body.width + win.look.s(8)
      height: body.height + win.look.s(2)
      radius: body.radius
      color: win.island.media.tint
      opacity: lit ? breath : 0
      visible: opacity > 0.01
      property real breath: 0.5

      Behavior on opacity { NumberAnimation { duration: win.look.ms(240); easing.type: Easing.OutCubic } }

      SequentialAnimation on breath {
        running: glow.lit && !win.look.still
        loops: Animation.Infinite
        NumberAnimation { to: 0.28; duration: 1600; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.55; duration: 1600; easing.type: Easing.InOutSine }
      }

      layer.enabled: visible
      layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 40; autoPaddingEnabled: true }
    }

    // The opaque island body: rendered as a native Qt SceneGraph Rectangle
    // instead of Shape.CurveRenderer so dynamic hover/expand animations never
    // re-tessellate Bezier shaders or leak transparent strips through the body
    // on Mesa AGX / fractional scales.
    Rectangle {
      id: bodyBg
      visible: body.width > 4
      x: body.x
      y: win.settings.notch ? -1 : body.y
      width: body.width
      height: win.settings.notch ? (body.y + body.height + 1) : body.height
      topLeftRadius: win.settings.notch ? 0 : body.radius
      topRightRadius: win.settings.notch ? 0 : body.radius
      bottomLeftRadius: body.radius
      bottomRightRadius: body.radius
      border.width: 1
      border.color: win.look.rim
      gradient: Gradient {
        GradientStop { position: 0; color: win.look.bodyTop }
        GradientStop { position: 1; color: win.look.bodyBottom }
      }
      opacity: body.opacity
      scale: body.scale
      transformOrigin: Item.Top
    }

    // Static concave ear fillets for notch style: painted once on theme/scale
    // change and translated with the body, so they never re-tessellate on hover.
    Canvas {
      id: leftEar
      visible: win.settings.notch && body.width > stage_.ear * 2
      x: body.x - stage_.ear
      y: 0
      width: stage_.ear + 2
      height: stage_.ear + 1
      opacity: body.opacity
      renderTarget: Canvas.Image

      readonly property real earR: stage_.ear
      readonly property color topColor: win.look.bodyTop
      readonly property color bottomColor: win.look.bodyAt(Math.min(0.28, stage_.ear / Math.max(1, win.look.s(win.stage.target.h))))
      readonly property color rimColor: win.look.rim
      readonly property real dpr: win.look.devicePixelRatio

      onEarRChanged: requestPaint()
      onTopColorChanged: requestPaint()
      onBottomColorChanged: requestPaint()
      onRimColorChanged: requestPaint()
      onDprChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        if (!ctx) return
        ctx.reset()
        var e = earR
        var grad = ctx.createLinearGradient(0, 0, 0, e)
        grad.addColorStop(0, String(topColor))
        grad.addColorStop(1, String(bottomColor))
        ctx.fillStyle = grad
        ctx.beginPath()
        ctx.moveTo(0, 0)
        ctx.lineTo(width, 0)
        ctx.lineTo(width, e)
        ctx.lineTo(e, e)
        ctx.arc(0, e, e, 0, -Math.PI / 2, true)
        ctx.closePath()
        ctx.fill()

        ctx.strokeStyle = String(rimColor)
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.arc(0.5, e, e, 0, -Math.PI / 2, true)
        ctx.stroke()
      }
    }

    Canvas {
      id: rightEar
      visible: win.settings.notch && body.width > stage_.ear * 2
      x: body.x + body.width - 2
      y: 0
      width: stage_.ear + 2
      height: stage_.ear + 1
      opacity: body.opacity
      renderTarget: Canvas.Image

      readonly property real earR: stage_.ear
      readonly property color topColor: win.look.bodyTop
      readonly property color bottomColor: win.look.bodyAt(Math.min(0.28, stage_.ear / Math.max(1, win.look.s(win.stage.target.h))))
      readonly property color rimColor: win.look.rim
      readonly property real dpr: win.look.devicePixelRatio

      onEarRChanged: requestPaint()
      onTopColorChanged: requestPaint()
      onBottomColorChanged: requestPaint()
      onRimColorChanged: requestPaint()
      onDprChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        if (!ctx) return
        ctx.reset()
        var e = earR
        var grad = ctx.createLinearGradient(0, 0, 0, e)
        grad.addColorStop(0, String(topColor))
        grad.addColorStop(1, String(bottomColor))
        ctx.fillStyle = grad
        ctx.beginPath()
        ctx.moveTo(0, 0)
        ctx.lineTo(width, 0)
        ctx.arc(width, e, e, -Math.PI / 2, Math.PI, true)
        ctx.lineTo(0, e)
        ctx.closePath()
        ctx.fill()

        ctx.strokeStyle = String(rimColor)
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.arc(width - 0.5, e, e, -Math.PI / 2, Math.PI, true)
        ctx.stroke()
      }
    }

    // The island itself: a plain rectangle that clips by scissor (an
    // offscreen layer would soften everything inside at fractional scales)
    // and holds the content. The shapes above paint it.
    Rectangle {
      id: body
      x: win.look.snap((stage_.width - width) / 2)
      y: win.look.snap(win.topMargin)
      width: win.look.snap(Math.max(0, stage_.w))
      height: win.look.snap(Math.max(0, stage_.h))
      radius: Math.max(0, Math.min(stage_.r, height / 2, width / 2))
      color: "transparent"
      clip: true
      opacity: width < 4 ? 0 : 1
      scale: press.pressed && win.stage.view !== "jarvis-expanded" ? 0.97 : 1
      transformOrigin: Item.Top

      Behavior on scale { NumberAnimation { duration: win.look.ms(120); easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: win.look.ms(120); easing.type: Easing.OutCubic } }

      HoverHandler {
        onHoveredChanged: win.stage.hovered = hovered
      }

      MouseArea {
        id: press
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: win.stage.view === "jarvis-expanded" ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: function(mouse) { win.stage.clicked(mouse.button) }
        onWheel: function(wheel) {
          if (!win.stage.open || win.stage.view === "media-expanded")
            win.island.sound.nudge(wheel.angleDelta.y)
        }
      }

      // Along the lip, clear of the rounded corners.
      Lip {
        readonly property real inset: Math.min(body.radius, body.height / 2) * 0.85 + win.look.s(6)
        x: win.look.snap(inset)
        width: Math.max(0, body.width - inset * 2)
        height: Math.max(2, win.look.snap(win.look.s(2)))
        y: win.look.snap(body.height - height - win.look.s(2))
        look: win.look
        tone: win.lipState.tone
        level: win.lipState.level
        progress: win.lipState.progress === undefined ? -1 : win.lipState.progress
        pulse: win.lipState.pulse === true
        period: win.lipState.period || 1400
        sweeps: win.island.sweeps
      }

      ViewHost {
        width: body.width
        height: body.height
        island: win.island
        settled: stage_.settled
      }
    }

    // The second live activity, in its own circle beside the island.
    Rectangle {
      id: bubble

      readonly property real d: win.look.s(32)
      readonly property bool shown: win.stage.showBubble

      width: d
      height: d
      radius: d / 2
      y: win.settings.notch ? win.look.s(4) : win.topMargin
      x: shown ? body.x + body.width + win.look.s(8) : body.x + body.width - d
      gradient: Gradient {
        GradientStop { position: 0; color: win.look.bodyTop }
        GradientStop { position: 1; color: win.look.bodyBottom }
      }
      border.width: 1
      border.color: win.look.rim
      opacity: shown ? 1 : 0
      scale: shown ? 1 : 0.96
      visible: opacity > 0.01
      clip: true

      Behavior on x { NumberAnimation { duration: win.look.ms(260); easing.type: Easing.Bezier; easing.bezierCurve: win.look.easeOut } }
      Behavior on opacity { NumberAnimation { duration: win.look.ms(bubble.shown ? 180 : 120); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: win.look.ms(180); easing.type: Easing.OutCubic } }

      BubbleFace {
        anchors.fill: parent
        island: win.island
        kind: win.stage.secondary
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: win.stage.bubbleClicked()
      }
    }

    // Always-on Cornerstone Jarvis orb (✦) docked beside the island — visually
    // distinct from dictation's microphone icon.
    // Left-click: open Jarvis Mini card. Right-click: quick voice talk (or stop & send).
    // Middle-click: toggle hands-free "Hey Jarvis" wake word.
    Rectangle {
      id: jarvisOrb

      readonly property var jarvis: win.island.jarvis
      readonly property real d: win.look.s(32)
      readonly property bool shown: win.settings.showJarvis
        && (jarvis.daemonAvailable || jarvis.busy || jarvis.demoActive)
        && !win.stage.open
        && win.stage.view !== "hidden"
      readonly property color orbTone: jarvis.listening ? win.look.urgent
        : (jarvis.speaking ? win.look.green
        : (jarvis.busy ? win.look.accent
        : (jarvis.hasPendingAction ? win.look.orange
        : (jarvis.wakeEnabled ? ((jarvis.wakeGated || !jarvis.wakeReady) ? win.look.orange : win.look.accent) : win.look.fgDim))))

      width: d
      height: d
      radius: d / 2
      y: win.settings.notch ? win.look.s(4) : win.topMargin
      x: shown
        ? (win.stage.showBubble ? bubble.x + bubble.width + win.look.s(6) : body.x + body.width + win.look.s(8))
        : body.x + body.width - d
      gradient: Gradient {
        GradientStop { position: 0; color: win.look.bodyTop }
        GradientStop { position: 1; color: win.look.bodyBottom }
      }
      border.width: jarvis.busy ? 1.5 : 1
      border.color: jarvis.busy ? orbTone : (orbMouse.containsMouse ? win.look.accent : win.look.rim)
      opacity: shown ? 1 : 0
      scale: orbMouse.pressed ? 0.92 : (shown ? 1 : 0.96)
      visible: opacity > 0.01

      Behavior on x { NumberAnimation { duration: win.look.ms(260); easing.type: Easing.Bezier; easing.bezierCurve: win.look.easeOut } }
      Behavior on opacity { NumberAnimation { duration: win.look.ms(jarvisOrb.shown ? 180 : 120); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: win.look.ms(140); easing.type: Easing.OutCubic } }

      Text {
        id: orbGlyph
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: jarvisOrb.jarvis.speaking ? Glyphs.SPEAKER : Glyphs.SPARKLE
        font.family: win.look.mono
        font.pixelSize: win.look.f(jarvisOrb.jarvis.speaking ? 13 : 15)
        color: jarvisOrb.orbTone
        renderType: Text.NativeRendering

        SequentialAnimation on opacity {
          running: jarvisOrb.jarvis.busy && jarvisOrb.visible && !win.look.still
          loops: Animation.Infinite
          NumberAnimation { to: 0.45; duration: 750; easing.type: Easing.InOutSine }
          NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
          onRunningChanged: if (!running) orbGlyph.opacity = 1.0
        }
      }

      // Subtle wake-word / active-thread status dot on the top-right rim
      Rectangle {
        visible: jarvisOrb.jarvis.wakeEnabled || jarvisOrb.jarvis.busy || jarvisOrb.jarvis.hasReply
        width: win.look.s(6)
        height: width
        radius: width / 2
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: win.look.s(3)
        color: jarvisOrb.jarvis.listening ? win.look.urgent
          : (jarvisOrb.jarvis.hasPendingAction ? win.look.orange
          : (jarvisOrb.jarvis.busy ? win.look.accent
          : (jarvisOrb.jarvis.wakeEnabled
            ? ((jarvisOrb.jarvis.wakeGated || !jarvisOrb.jarvis.wakeReady) ? win.look.orange : win.look.green)
            : win.look.accent)))
      }

      MouseArea {
        id: orbMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (mouse.button === Qt.RightButton) win.island.jarvis.listen()
          else if (mouse.button === Qt.MiddleButton) win.island.jarvis.toggleWake()
          else win.island.jarvis.orbClick()
        }
      }
    }
  }
}

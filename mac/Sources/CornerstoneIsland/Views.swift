import AppKit
import IslandCore
import SwiftUI

/// Colors for the island: black like a notch, or following the Mac's light and dark appearance.
struct Look {
    let black: Bool
    var fg: Color { black ? .white : .primary }
    var dim: Color { fg.opacity(0.62) }
    var faint: Color { fg.opacity(0.12) }
    var rim: Color { fg.opacity(black ? 0.14 : 0.18) }
    var accent: Color { .accentColor }

    func tone(_ name: String) -> Color {
        switch name {
        case "urgent", "red": return .red
        case "green": return .green
        case "orange", "yellow": return .orange
        case "blue": return .blue
        case "purple": return .purple
        case "fg": return fg
        default: return .accentColor
        }
    }

    var body: AnyShapeStyle {
        black ? AnyShapeStyle(LinearGradient(colors: [.black, Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
              : AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
    }
}

/// The island's outline: hanging from the top edge like a notch, or a rounded card under the menu bar.
struct NotchShape: Shape {
    var r: CGFloat
    var hanging: Bool
    var animatableData: CGFloat { get { r } set { r = newValue } }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        guard w > 1, h > 1 else { return Path() }
        if !hanging { return Path(roundedRect: rect, cornerRadius: min(r, h / 2, w / 2)) }
        let c = min(r, h, w / 2)
        let e = max(0, min(8, h - c))
        var p = Path()
        p.move(to: CGPoint(x: -e, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: e), control: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 0, y: h - c))
        p.addQuadCurve(to: CGPoint(x: c, y: h), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: w - c, y: h))
        p.addQuadCurve(to: CGPoint(x: w, y: h - c), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: w, y: e))
        p.addQuadCurve(to: CGPoint(x: w + e, y: 0), control: CGPoint(x: w, y: 0))
        p.closeSubpath()
        return p
    }
}

/// An SF Symbol when the name is one, else the text itself (an emoji, say).
struct Icon: View {
    let name: String
    var size: CGFloat = 13
    var body: some View {
        if name.isEmpty { EmptyView() }
        else if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil { Image(systemName: name).font(.system(size: size, weight: .semibold)) }
        else { Text(name).font(.system(size: size)) }
    }
}

struct Bar: View {
    let value: Double
    let color: Color
    let track: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color).frame(width: max(0, g.size.width * Format.clamp01(value)))
            }
        }
        .frame(height: 4)
    }
}

struct RoundButton: View {
    let icon: String
    var size: CGFloat = 28
    var tint: Color
    var fill: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tint)
                .frame(width: size, height: size).background(fill, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

struct Chip: View {
    let icon: String
    let text: String
    let tint: Color
    let fill: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                if !text.isEmpty { Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(tint).padding(.horizontal, 10).frame(height: 26).background(fill, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

extension Island {
    static let canvas = CGSize(width: 680, height: 380)
    /// The gap between the menu bar and the card in menu bar style.
    var topInset: CGFloat { settings.menuBar ? 6 : 0 }
    var compactHeight: CGFloat { CGFloat(IslandCore.Layout.shape("idle", barHeight: settings.menuBar ? 0 : barHeight).h) }
    var showsOrb: Bool { settings.bool("jarvis") && settings.bool("jarvisOrb") && !settings.menuBar && !open }
    var showsBubble: Bool { !secondary.isEmpty && !settings.menuBar }
    var orbSize: CGFloat { max(18, compactHeight - 4) }
    static let bubbleWidth: CGFloat = 86

    /// Where the pointer can touch the island, in the canvas's own coordinates (origin top left): the pill first.
    var hitRects: [CGRect] {
        let s = shape, mid = Island.canvas.width / 2
        var rects = [CGRect(x: mid - CGFloat(s.w) / 2, y: topInset, width: CGFloat(s.w), height: CGFloat(s.h))]
        if showsOrb { rects.append(CGRect(x: mid - CGFloat(s.w) / 2 - 10 - orbSize, y: topInset, width: orbSize + 4, height: compactHeight)) }
        if showsBubble { rects.append(CGRect(x: mid + CGFloat(s.w) / 2 + 8, y: topInset, width: Island.bubbleWidth, height: compactHeight)) }
        return rects
    }

    func clockText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = settings.bool("twelveHour") ? "h:mm" : "HH:mm"
        return f.string(from: date)
    }

    /// What the idle pill cycles through.
    var tickerItems: [(text: String, tone: String)] {
        var list = [(clockText(now), "")]
        if settings.idleFace == "clock" { return list }
        let f = DateFormatter(); f.dateFormat = "EEE d"
        list.append((f.string(from: now), ""))
        if power.present { list.append((Format.percent(power.level), power.charging ? "green" : (power.low ? "urgent" : ""))) }
        if let n = next, n.start > now, n.start.timeIntervalSince(now) < 12 * 3600 {
            list.append((Format.until(n.start.timeIntervalSince1970, now: now.timeIntervalSince1970), "accent"))
        }
        return list
    }

    /// A symbol and a few words for the menu bar item.
    var summary: (symbol: String, text: String) {
        let t = seconds1970
        switch live.first ?? "" {
        case "jarvis": return ("sparkle", jarvis.listening ? "Listening" : (jarvis.speaking ? "Speaking" : "Thinking…"))
        case "timer": return ("timer", Format.clock(clocks.timerLeft(now: t)))
        case "activity": return ("bolt.fill", Format.clip(activities.current?.title ?? "", 18))
        case "media": return (media.playing ? "music.note" : "pause.fill", Format.clip(media.title, 22))
        case "stopwatch": return ("stopwatch", Format.clock(clocks.stopwatchElapsed(now: t)))
        case "calendar": return ("calendar", Format.clip(next?.title ?? "", 18))
        case "mic": return (privacy.cameraInUse ? "video.fill" : "mic.fill", "")
        default: return ("sparkle", "")
        }
    }
}

struct IslandRoot: View {
    @ObservedObject var island: Island

    var body: some View {
        let look = Look(black: island.settings.black)
        let shape = island.shape
        let scale = CGFloat(island.settings.scale)
        let w = CGFloat(shape.w), h = CGFloat(shape.h)
        let hanging = !island.settings.menuBar
        let outline = NotchShape(r: CGFloat(shape.r), hanging: hanging)
        let curve = Animation.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.26)

        ZStack(alignment: .top) {
            Color.clear
            content(look)
                .frame(width: w, height: h)
                .foregroundStyle(look.fg)
                .background(outline.fill(look.body))
                .clipShape(outline)
                .overlay(outline.stroke(look.rim, lineWidth: w > 1 ? 1 : 0))
                .shadow(color: .black.opacity(island.open || !hanging ? 0.3 : 0), radius: 14, y: 6)
                .contentShape(Rectangle())
                .onTapGesture { island.tapPill() }
                .padding(.top, island.topInset)
            if island.showsOrb {
                Orb(island: island, look: look)
                    .offset(x: -(w / 2 + 10 + island.orbSize / 2), y: (island.compactHeight - island.orbSize) / 2)
            }
            if island.showsBubble {
                Bubble(island: island, look: look)
                    .frame(width: Island.bubbleWidth, height: island.compactHeight)
                    .background(NotchShape(r: island.compactHeight / 2, hanging: false).fill(look.body))
                    .overlay(Capsule().stroke(look.rim, lineWidth: 1))
                    .foregroundStyle(look.fg)
                    .contentShape(Rectangle())
                    .onTapGesture { island.expand(island.secondary) }
                    .offset(x: w / 2 + 8 + Island.bubbleWidth / 2)
                    .transition(.opacity)
            }
        }
        .frame(width: Island.canvas.width, height: Island.canvas.height, alignment: .top)
        .scaleEffect(scale, anchor: .top)
        .frame(width: Island.canvas.width * scale, height: Island.canvas.height * scale, alignment: .top)
        .animation(curve, value: shape)
        .animation(curve, value: island.secondary)
    }

    @ViewBuilder func content(_ look: Look) -> some View {
        let view = island.view
        Group {
            switch view {
            case "hidden": Color.clear
            case "idle", "idle-hover": IdleView(island: island, look: look)
            case "media": MediaCompact(island: island, look: look)
            case "jarvis": JarvisCompact(island: island, look: look)
            case "mic": PrivacyCompact(island: island, look: look)
            case "timer", "stopwatch": ClockCompact(island: island, look: look, timer: view == "timer")
            case "activity": ActivityCompact(island: island, look: look)
            case "calendar": CalendarCompact(island: island, look: look)
            case "hud-progress", "hud-label", "hud-track", "hud-toast": HudView(island: island, look: look)
            case "media-expanded": MediaOpen(island: island, look: look)
            case "jarvis-expanded": JarvisOpen(island: island, look: look)
            case "clock-expanded": ClockOpen(island: island, look: look)
            case "activity-expanded": ActivityOpen(island: island, look: look)
            case "calendar-expanded": CalendarOpen(island: island, look: look)
            case "outputs-expanded": OutputsOpen(island: island, look: look)
            default: HomeOpen(island: island, look: look)
            }
        }
        .id(view)
        .transition(.opacity)
    }
}

extension Island {
    func tapPill() {
        if open { return }
        if hud.current != nil { hud.advance(now: Island.ms); return }
        expand(live.first ?? "")
    }
}

// MARK: Closed

/// Lead, text and trail in one row: the shape of every closed view.
struct CompactRow<Lead: View, Trail: View>: View {
    let text: String
    var color: Color
    @ViewBuilder var lead: Lead
    @ViewBuilder var trail: Trail
    var body: some View {
        HStack(spacing: 8) {
            lead
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(color).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            trail
        }
        .padding(.horizontal, 13)
    }
}

struct IdleView: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let items = island.tickerItems
        let face = island.settings.idleFace
        if face == "none" || items.isEmpty { Color.clear } else {
            let item = items[face == "ticker" ? island.tickerIndex % items.count : 0]
            Text(item.text).font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(item.tone.isEmpty ? look.fg : look.tone(item.tone))
                .id(item.text).transition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: item.text)
        }
    }
}

struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    let look: Look
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
            else { ZStack { look.faint; Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundStyle(look.dim) } }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

struct MediaCompact: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        CompactRow(text: island.media.title, color: look.fg) {
            Artwork(image: island.media.art, size: min(20, island.compactHeight - 6), look: look)
        } trail: {
            Image(systemName: island.media.playing ? "waveform" : "pause.fill").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(look.accent).symbolEffect(.variableColor.iterative, isActive: island.media.playing)
        }
    }
}

struct JarvisCompact: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let j = island.jarvis
        let tone: Color = j.listening ? .red : (j.speaking ? .green : look.accent)
        let text = j.listening ? (j.heard.isEmpty ? "Listening" : j.heard) : (j.speaking ? "Jarvis speaking" : (j.statusLine.isEmpty ? "Jarvis thinking…" : j.statusLine))
        CompactRow(text: text, color: look.fg) {
            Image(systemName: j.listening ? "mic.fill" : (j.speaking ? "speaker.wave.2.fill" : "sparkle")).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone)
        } trail: {
            if j.listening {
                HStack(spacing: 2) {
                    ForEach(Array([0.55, 1.0, 0.78, 0.45].enumerated()), id: \.offset) { _, k in
                        Capsule().fill(tone).frame(width: 2.5, height: 4 + min(1, j.level * 1.4) * 12 * k)
                    }
                }
                .animation(.easeOut(duration: 0.11), value: j.level)
            } else if j.thinking {
                Text(j.elapsed(now: island.now)).font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(tone)
            } else {
                Circle().fill(tone).frame(width: 8, height: 8)
            }
        }
    }
}

struct PrivacyCompact: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let cam = island.privacy.cameraInUse && island.settings.bool("camera")
        CompactRow(text: cam ? "Camera in use" : "Microphone in use", color: look.fg) {
            Image(systemName: cam ? "video.fill" : "mic.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(cam ? Color.green : Color.orange)
        } trail: {
            Circle().fill(cam ? Color.green : Color.orange).frame(width: 8, height: 8)
        }
    }
}

struct ClockCompact: View {
    @ObservedObject var island: Island
    let look: Look
    let timer: Bool
    var body: some View {
        let t = island.seconds1970
        let c = island.clocks
        let tone: Color = timer ? .orange : look.accent
        CompactRow(text: timer ? (c.timerLabel.isEmpty ? "Timer" : c.timerLabel) : "Stopwatch", color: look.fg) {
            Image(systemName: timer ? "timer" : "stopwatch").font(.system(size: 13, weight: .semibold)).foregroundStyle(tone)
        } trail: {
            Text(timer ? Format.clock(c.timerLeft(now: t).rounded(.up)) : Format.clock(c.stopwatchElapsed(now: t), tenths: c.stopwatchRunning))
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle((timer ? c.timerPaused : !c.stopwatchRunning) ? look.dim : tone)
        }
    }
}

struct ActivityCompact: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        if let a = island.activities.current {
            let tone = look.tone(a.color)
            CompactRow(text: a.title, color: look.fg) {
                Icon(name: a.icon.isEmpty ? "bolt.fill" : a.icon).foregroundStyle(tone)
            } trail: {
                Text(!a.value.isEmpty ? a.value : (a.progress >= 0 ? Format.percent(a.progress) : ""))
                    .font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(tone)
            }
        }
    }
}

struct CalendarCompact: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        if let n = island.next {
            CompactRow(text: n.title, color: look.fg) {
                Image(systemName: "calendar").font(.system(size: 12, weight: .semibold)).foregroundStyle(look.accent)
            } trail: {
                Text(Format.until(n.start.timeIntervalSince1970, now: island.seconds1970)).font(.system(size: 11, weight: .bold)).foregroundStyle(look.accent)
            }
        }
    }
}

struct HudView: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        if let hud = island.hud.current {
            let tone = look.tone(hud.tone.isEmpty ? "accent" : hud.tone)
            switch hud.layout {
            case "progress":
                HStack(spacing: 10) {
                    Icon(name: hud.icon, size: 14).foregroundStyle(tone).frame(width: 20)
                    Bar(value: hud.value, color: tone, track: look.faint)
                    Text(hud.valueText).font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(look.dim).frame(minWidth: 34, alignment: .trailing)
                }
                .padding(.horizontal, 16)
            case "label":
                HStack(spacing: 8) {
                    Icon(name: hud.icon, size: 13).foregroundStyle(tone)
                    Text(hud.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
                .padding(.horizontal, 16)
            default:
                HStack(spacing: 12) {
                    if hud.layout == "track" { Artwork(image: island.media.art, size: 42, look: look) }
                    else { Icon(name: hud.icon.isEmpty ? "bell.fill" : hud.icon, size: 20).foregroundStyle(tone).frame(width: 42, height: 42).background(tone.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hud.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        if !hud.body.isEmpty { Text(hud.body).font(.system(size: 12)).foregroundStyle(look.dim).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
            }
        }
    }
}

/// The small pill beside the island for the second thing going on.
struct Bubble: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let t = island.seconds1970
        HStack(spacing: 5) {
            switch island.secondary {
            case "timer":
                Image(systemName: "timer").foregroundStyle(.orange)
                Text(Format.clock(island.clocks.timerLeft(now: t).rounded(.up)))
            case "stopwatch":
                Image(systemName: "stopwatch").foregroundStyle(look.accent)
                Text(Format.clock(island.clocks.stopwatchElapsed(now: t)))
            case "activity":
                Icon(name: island.activities.current?.icon ?? "bolt.fill", size: 11).foregroundStyle(look.tone(island.activities.current?.color ?? ""))
                Text((island.activities.current?.progress ?? -1) >= 0 ? Format.percent(island.activities.current?.progress ?? 0) : "")
            case "media":
                Image(systemName: island.media.playing ? "waveform" : "pause.fill").foregroundStyle(look.accent)
                    .symbolEffect(.variableColor.iterative, isActive: island.media.playing)
            case "calendar":
                Image(systemName: "calendar").foregroundStyle(look.accent)
                Text(island.next.map { Format.until($0.start.timeIntervalSince1970, now: t).replacingOccurrences(of: "in ", with: "") } ?? "")
            default:
                Image(systemName: island.privacy.cameraInUse ? "video.fill" : "mic.fill").foregroundStyle(.orange)
            }
        }
        .font(.system(size: 11, weight: .bold).monospacedDigit())
        .lineLimit(1)
    }
}

/// The Jarvis button beside the island: click to talk, click again to send.
struct Orb: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let j = island.jarvis
        let tone: Color = j.listening ? .red : (j.speaking ? .green : look.accent)
        Image(systemName: j.listening ? "mic.fill" : "sparkle")
            .font(.system(size: island.orbSize * 0.46, weight: .semibold))
            .foregroundStyle(j.active ? tone : look.fg)
            .frame(width: island.orbSize, height: island.orbSize)
            .background(Circle().fill(look.body))
            .overlay(Circle().stroke(j.active ? tone.opacity(0.7) : look.rim, lineWidth: 1))
            .contentShape(Circle())
            .onTapGesture { if j.thinking || j.speaking { j.stop() } else { island.jarvisListen() } }
            .contextMenu {
                Button("Open Jarvis") { island.openPanel("jarvis") }
                Button("New conversation") { island.jarvis.reset() }
                Button("Jarvis settings…") { island.showSettings?("jarvis") }
            }
            .help("Talk to Jarvis")
    }
}

// MARK: Open

struct HomeOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let f: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEE, d MMMM"; return f }()
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(island.clockText(island.now)).font(.system(size: 30, weight: .light).monospacedDigit())
                    if let n = island.next {
                        Text("\(n.title)  ·  \(island.clockText(n.start))").font(.system(size: 12)).foregroundStyle(look.accent).lineLimit(1)
                    } else {
                        Text(f.string(from: island.now) + (island.calendar.allDay.isEmpty ? "" : "  ·  " + island.calendar.allDay.joined(separator: ", ")))
                            .font(.system(size: 12)).foregroundStyle(look.dim).lineLimit(1)
                    }
                }
                Spacer()
                if island.power.present {
                    VStack(alignment: .trailing, spacing: 2) {
                        Image(systemName: island.power.charging ? "battery.100.bolt" : (island.power.low ? "battery.25" : "battery.75")).font(.system(size: 22))
                            .foregroundStyle(island.power.charging ? Color.green : (island.power.low ? Color.red : look.fg))
                        Text(Format.percent(island.power.level) + (island.power.charging ? " · charging" : "")).font(.system(size: 11).monospacedDigit()).foregroundStyle(look.dim)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                ForEach([5, 15, 25], id: \.self) { m in
                    Chip(icon: "timer", text: "\(m)m", tint: .orange, fill: look.faint) {
                        island.clocks.startTimer(seconds: Double(m * 60), label: "", now: Date().timeIntervalSince1970); island.collapse()
                    }
                }
                Chip(icon: "stopwatch", text: "", tint: look.accent, fill: look.faint) { island.clocks.toggleStopwatch(now: Date().timeIntervalSince1970); island.collapse() }
                Chip(icon: "calendar", text: "", tint: look.accent, fill: look.faint) { island.openPanel("calendar") }
                if island.settings.bool("jarvis") { Chip(icon: "sparkle", text: "Jarvis", tint: look.accent, fill: look.faint) { island.openPanel("jarvis") } }
                Chip(icon: "gearshape.fill", text: "", tint: look.dim, fill: look.faint) { island.showSettings?(""); island.collapse() }
            }
        }
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 15)
    }
}

struct MediaOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let m = island.media
        let pos = m.position(now: island.now)
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Artwork(image: m.art, size: 78, look: look)
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.title.isEmpty ? "Nothing playing" : m.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(m.artist).font(.system(size: 13)).foregroundStyle(look.dim).lineLimit(1)
                    Text(m.album).font(.system(size: 11)).foregroundStyle(look.dim.opacity(0.8)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text(Format.clock(pos)).frame(width: 38, alignment: .leading)
                Bar(value: m.duration > 0 ? pos / m.duration : 0, color: look.fg.opacity(0.85), track: look.faint)
                Text(Format.clock(m.duration)).frame(width: 38, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundStyle(look.dim)
            HStack(spacing: 18) {
                Color.clear.frame(width: 30, height: 30)
                Spacer()
                RoundButton(icon: "backward.fill", size: 34, tint: look.fg, fill: .clear) { m.control("previous track") }
                RoundButton(icon: m.playing ? "pause.fill" : "play.fill", size: 40, tint: look.fg, fill: look.faint) { m.control("playpause") }
                RoundButton(icon: "forward.fill", size: 34, tint: look.fg, fill: .clear) { m.control("next track") }
                Spacer()
                RoundButton(icon: "hifispeaker.fill", size: 30, tint: look.dim, fill: look.faint) { island.openPanel("outputs") }.help("Sound output")
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
    }
}

struct OutputsOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Sound output").font(.system(size: 13, weight: .semibold))
                Spacer()
                RoundButton(icon: "xmark", size: 22, tint: look.dim, fill: look.faint) { island.collapse() }
            }
            .frame(height: 30)
            ForEach(island.sound.outputs.prefix(6)) { o in
                Button { island.sound.choose(o.id) } label: {
                    HStack {
                        Image(systemName: "hifispeaker.fill").foregroundStyle(look.dim)
                        Text(o.name).lineLimit(1)
                        Spacer()
                        if o.id == island.sound.current { Image(systemName: "checkmark").foregroundStyle(look.accent) }
                    }
                    .font(.system(size: 12, weight: .medium)).padding(.horizontal, 12).frame(height: 36)
                    .background(o.id == island.sound.current ? look.faint : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

struct ClockOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let t = island.seconds1970
        let c = island.clocks
        let timer = c.timerActive && island.focus != "stopwatch"
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(timer ? (c.timerLabel.isEmpty ? "Timer" : c.timerLabel) : "Stopwatch").font(.system(size: 12, weight: .semibold)).foregroundStyle(look.dim)
                Text(timer ? Format.clock(c.timerLeft(now: t).rounded(.up)) : Format.clock(c.stopwatchElapsed(now: t), tenths: true))
                    .font(.system(size: 36, weight: .light).monospacedDigit()).foregroundStyle(timer ? Color.orange : look.fg)
                if timer { Bar(value: c.timerProgress(now: t), color: .orange, track: look.faint) }
            }
            Spacer(minLength: 0)
            if timer {
                RoundButton(icon: c.timerPaused ? "play.fill" : "pause.fill", size: 40, tint: .orange, fill: look.faint) { island.clocks.toggleTimer(now: Date().timeIntervalSince1970) }
                RoundButton(icon: "xmark", size: 40, tint: look.fg, fill: look.faint) { island.clocks.cancelTimer(); island.collapse() }
            } else {
                RoundButton(icon: c.stopwatchRunning ? "pause.fill" : "play.fill", size: 40, tint: look.accent, fill: look.faint) { island.clocks.toggleStopwatch(now: Date().timeIntervalSince1970) }
                RoundButton(icon: "arrow.counterclockwise", size: 40, tint: look.fg, fill: look.faint) { island.clocks.resetStopwatch(); island.collapse() }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 18)
    }
}

struct ActivityOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        if let a = island.activities.current {
            let tone = look.tone(a.color)
            HStack(spacing: 14) {
                Icon(name: a.icon.isEmpty ? "bolt.fill" : a.icon, size: 20).foregroundStyle(tone)
                    .frame(width: 44, height: 44).background(tone.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(a.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Spacer()
                        Text(!a.value.isEmpty ? a.value : (a.progress >= 0 ? Format.percent(a.progress) : "")).font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundStyle(tone)
                    }
                    if !a.subtitle.isEmpty { Text(a.subtitle).font(.system(size: 12)).foregroundStyle(look.dim).lineLimit(1) }
                    if a.progress >= 0 { Bar(value: a.progress, color: tone, track: look.faint) }
                }
                RoundButton(icon: "xmark", size: 24, tint: look.dim, fill: look.faint) { _ = island.activities.end(id: a.id); island.collapse() }.help("Dismiss")
            }
            .padding(.horizontal, 20)
        }
    }
}

struct CalendarOpen: View {
    @ObservedObject var island: Island
    let look: Look
    var body: some View {
        let day: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEE, d MMMM"; return f }()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(day.string(from: island.now)).font(.system(size: 14, weight: .semibold))
                Spacer()
                RoundButton(icon: "xmark", size: 22, tint: look.dim, fill: look.faint) { island.collapse() }
            }
            if !island.calendar.allowed {
                Spacer()
                VStack(spacing: 10) {
                    Text("Allow calendar access to see your next meetings here.").font(.system(size: 12)).foregroundStyle(look.dim)
                    Chip(icon: "calendar", text: "Allow calendar access", tint: look.accent, fill: look.faint) { island.calendar.ask() }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else if island.calendar.upcoming.isEmpty {
                Spacer()
                Text("Nothing coming up today or tomorrow.").font(.system(size: 12)).foregroundStyle(look.dim).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ForEach(island.calendar.upcoming.prefix(5)) { e in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2).fill(look.accent).frame(width: 3, height: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Text((Calendar.current.isDateInToday(e.start) ? "" : "Tomorrow · ") + island.clockText(e.start) + " – " + island.clockText(e.end) + (e.place.isEmpty ? "" : " · " + e.place))
                                .font(.system(size: 11)).foregroundStyle(look.dim).lineLimit(1)
                        }
                        Spacer()
                        if e.start > island.now && e.start.timeIntervalSince(island.now) < 12 * 3600 {
                            Text(Format.until(e.start.timeIntervalSince1970, now: island.seconds1970)).font(.system(size: 11, weight: .bold)).foregroundStyle(look.accent)
                        } else if e.start <= island.now {
                            Text("now").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
    }
}

struct JarvisOpen: View {
    @ObservedObject var island: Island
    let look: Look
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let j = island.jarvis
        let status = j.listening ? "Listening" : (j.thinking ? (j.statusLine.isEmpty ? "Thinking…" : j.statusLine) + "  " + j.elapsed(now: island.now) : (j.speaking ? "Speaking" : (j.turns > 0 ? "\(j.turns) turn\(j.turns == 1 ? "" : "s")" : "")))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle").foregroundStyle(look.accent)
                Text("Jarvis").font(.system(size: 13, weight: .semibold))
                Text((j.agent?.name ?? "No agent") + (status.isEmpty ? "" : "  ·  " + status)).font(.system(size: 11)).foregroundStyle(look.dim).lineLimit(1)
                Spacer(minLength: 4)
                RoundButton(icon: island.settings.bool("jarvisSpeak") ? "speaker.wave.2.fill" : "speaker.slash.fill", size: 24, tint: look.dim, fill: look.faint) {
                    island.set("jarvisSpeak", !island.settings.bool("jarvisSpeak"))
                }.help("Read replies out loud")
                RoundButton(icon: "terminal.fill", size: 24, tint: look.dim, fill: look.faint) { j.openInTerminal() }.help("Continue in Terminal")
                RoundButton(icon: "plus", size: 24, tint: look.dim, fill: look.faint) { j.reset() }.help("New conversation")
                RoundButton(icon: "xmark", size: 24, tint: look.dim, fill: look.faint) { island.collapse() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if j.listening {
                        Text(j.heard.isEmpty ? "Go ahead…" : j.heard).font(.system(size: 13)).foregroundStyle(look.dim)
                    } else {
                        if !j.question.isEmpty { Text(j.question).font(.system(size: 11)).foregroundStyle(look.dim) }
                        if !j.error.isEmpty { Text(j.error).font(.system(size: 13)).foregroundStyle(.orange) }
                        else if !j.reply.isEmpty { Text(j.reply).font(.system(size: 13)).textSelection(.enabled) }
                        else if !j.thinking { Text("Ask anything. Click the microphone to talk, or type below.").font(.system(size: 12)).foregroundStyle(look.dim) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                TextField("Ask Jarvis…", text: $draft)
                    .textFieldStyle(.plain).font(.system(size: 13)).focused($focused)
                    .onSubmit { let q = draft; draft = ""; island.jarvisAsk(q) }
                if j.thinking || j.speaking {
                    RoundButton(icon: "stop.fill", size: 26, tint: .red, fill: look.faint) { j.stop() }.help("Stop")
                } else {
                    RoundButton(icon: "mic.fill", size: 26, tint: j.listening ? .red : look.accent, fill: look.faint) { island.jarvisListen() }.help("Talk")
                }
            }
            .padding(.leading, 14).padding(.trailing, 5).frame(height: 36)
            .background(look.faint, in: Capsule())
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .onChange(of: focused) { _, on in island.typing = on }
    }
}

import AppKit
import Combine
import IslandCore
import SwiftUI

/// The island's window: borderless, above the menu bar, on every Space, and never the app's main window.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Lets a click on the island act straight away instead of only bringing the window forward.
final class ClickThroughHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let island = Island()
    private var panel: IslandPanel!
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private let server = LocalSocket.Server()
    private var monitors: [Any] = []
    private var subs: [AnyCancellable] = []
    private var refreshQueued = false
    private let menu = NSMenu()

    func applicationDidFinishLaunching(_ note: Notification) {
        // One island at a time: a second launch just opens the one already running.
        if LocalSocket.send(["expand"], timeout: 2) != nil { exit(0) }
        NSApp.setActivationPolicy(.accessory)

        island.start()
        island.showSettings = { [weak self] tab in self?.openSettings(tab) }
        island.onLayout = { [weak self] in self?.queueRefresh() }
        let me = island
        _ = server.start { args in DispatchQueue.main.sync { MainActor.assumeIsolated { me.handle(args) } } }

        panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.contentView = ClickThroughHost(rootView: IslandRoot(island: island))

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        buildMenu()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        subs = [island.objectWillChange.sink { [weak self] _ in self?.queueRefresh() }]
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            let down = e.type == .leftMouseDown
            Task { @MainActor in self?.pointer(down: down) }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            let down = e.type == .leftMouseDown
            MainActor.assumeIsolated { self?.pointer(down: down) }
            return e
        }) { monitors.append(l) }

        launchArguments()
        refresh()
    }

    func applicationWillTerminate(_ note: Notification) {
        island.jarvis.stop()
        server.stop()
    }

    /// `--demo <kind>`, `--set key=value` and `--settings <tab>`: used for screenshots.
    private func launchArguments() {
        let args = CommandLine.arguments
        for (i, a) in args.enumerated() where i + 1 < args.count {
            let v = args[i + 1]
            if a == "--demo" { _ = island.demo(v) }
            if a == "--set", let eq = v.firstIndex(of: "=") { _ = island.handle(["set", String(v[..<eq]), String(v[v.index(after: eq)...])]) }
            if a == "--settings" { openSettings(v) }
        }
    }

    // MARK: Placement

    private var screen: NSScreen? {
        if island.settings.followPointer, let s = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) { return s }
        return NSScreen.screens.first
    }

    private func queueRefresh() {
        guard !refreshQueued else { return }
        refreshQueued = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.refreshQueued = false
                self?.refresh()
            }
        }
    }

    /// Puts the window where the settings say and brings the menu bar item up to date.
    private func refresh() {
        guard let screen, panel != nil else { return }
        let s = island.settings
        let scale = CGFloat(s.scale)
        let size = CGSize(width: Island.canvas.width * scale, height: Island.canvas.height * scale)
        let appearance = s.black ? NSAppearance(named: .darkAqua) : nil
        if panel.appearance != appearance { panel.appearance = appearance }

        var bar = screen.frame.maxY - screen.visibleFrame.maxY
        if bar < 20 { bar = NSStatusBar.system.thickness }
        let unscaled = Double(bar / scale)
        if abs(island.barHeight - unscaled) > 0.01 { island.barHeight = unscaled; island.objectWillChange.send() }

        var frame: CGRect
        var visible = true
        if s.menuBar {
            let anchor = statusItem.button?.window?.frame ?? CGRect(x: screen.frame.maxX - 200, y: screen.frame.maxY - bar, width: 30, height: bar)
            let slack = (Island.canvas.width - CGFloat(island.shape.w)) / 2 * scale - 8
            let x = min(max(anchor.midX - size.width / 2, screen.frame.minX - slack), screen.frame.maxX - size.width + slack)
            frame = CGRect(x: x, y: anchor.minY - size.height, width: size.width, height: size.height)
            visible = island.open || island.hud.current != nil
        } else {
            frame = CGRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height)
        }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if visible && !panel.isVisible { panel.orderFrontRegardless() }
        if !visible && panel.isVisible { panel.orderOut(nil) }

        let summary = s.menuBar ? island.summary : (symbol: "sparkle", text: "")
        if let button = statusItem.button {
            let title = summary.text.isEmpty ? "" : " " + summary.text
            if button.title != title { button.title = title }
            if button.toolTip != summary.symbol {
                button.toolTip = summary.symbol
                button.image = NSImage(systemSymbolName: summary.symbol, accessibilityDescription: "Cornerstone Island")
                button.imagePosition = .imageLeading
            }
        }
        pointer(down: false)
    }

    /// The window lets clicks through everywhere except on the island itself.
    private func pointer(down: Bool) {
        guard panel != nil else { return }
        let p = NSEvent.mouseLocation
        let scale = CGFloat(island.settings.scale)
        let f = panel.frame
        let rects = island.hitRects.map { r in
            CGRect(x: f.minX + r.minX * scale, y: f.maxY - (r.minY + r.height) * scale, width: r.width * scale, height: r.height * scale)
        }
        let shown = panel.isVisible
        let inside = shown && rects.contains { $0.contains(p) }
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        island.hover(shown && (rects.first?.contains(p) ?? false))
        if down && !inside && island.open {
            if let item = statusItem.button?.window?.frame, item.contains(p) { return }
            island.collapse()
        }
        if island.settings.followPointer, !island.settings.menuBar, let s = screen, !s.frame.intersects(f) { queueRefresh() }
    }

    // MARK: Menu bar item

    private func buildMenu() {
        func item(_ title: String, _ action: Selector, _ key: String = "") {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            menu.addItem(i)
        }
        item("Open Island", #selector(menuToggle))
        item("Ask Jarvis…", #selector(menuJarvis))
        menu.addItem(.separator())
        item("Settings…", #selector(menuSettings), ",")
        menu.addItem(.separator())
        item("Quit Cornerstone Island", #selector(menuQuit), "q")
    }

    @objc private func statusClicked() {
        let e = NSApp.currentEvent
        let wantsMenu = !island.settings.menuBar || e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true
        if wantsMenu {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            island.toggle()
        }
    }
    @objc private func menuToggle() { island.toggle() }
    @objc private func menuJarvis() { island.openPanel("jarvis"); panel.makeKey() }
    @objc private func menuSettings() { openSettings("") }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: Settings

    func openSettings(_ tab: String) {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 620, height: 560), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "Cornerstone Island"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            settingsWindow = w
        }
        settingsWindow?.contentViewController = NSHostingController(rootView: SettingsView(island: island, jarvis: island.jarvis, tab: tab.isEmpty ? "general" : tab))
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

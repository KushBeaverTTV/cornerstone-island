import XCTest
@testable import IslandCore

final class LayoutTests: XCTestCase {
    func testRankAndView() {
        XCTAssertEqual(Layout.rankLive(["media": true, "timer": true, "jarvis": false]), ["timer", "media"])
        var s = Layout.Scene()
        XCTAssertEqual(Layout.chooseView(s), "idle")
        s.hovered = true; XCTAssertEqual(Layout.chooseView(s), "idle-hover")
        s.idleHidden = true; s.hovered = false; XCTAssertEqual(Layout.chooseView(s), "hidden")
        s.live = ["timer", "media"]; XCTAssertEqual(Layout.chooseView(s), "timer")
        s.hud = "toast"; XCTAssertEqual(Layout.chooseView(s), "hud-toast")
        s.open = true; XCTAssertEqual(Layout.chooseView(s), "clock-expanded")
        s.focus = "media"; XCTAssertEqual(Layout.chooseView(s), "idle-expanded")
        s.hasMedia = true; XCTAssertEqual(Layout.chooseView(s), "media-expanded")
        s.panel = "jarvis"; XCTAssertEqual(Layout.chooseView(s), "jarvis-expanded")
    }

    func testShapes() {
        XCTAssertEqual(Layout.shape("idle"), Layout.Shape(w: 126, h: 32, r: 16))
        XCTAssertEqual(Layout.shape("nonsense"), Layout.shape("idle"))
        XCTAssertEqual(Layout.shape("outputs-expanded", outputs: 3).h, 62 + 120 + 8)
        XCTAssertEqual(Layout.shape("outputs-expanded", outputs: 40).h, Layout.shape("outputs-expanded", outputs: 6).h)
        XCTAssertEqual(Layout.shape("media", barHeight: 24), Layout.Shape(w: 300, h: 24, r: 12))
        XCTAssertEqual(Layout.shape("media-expanded", barHeight: 24).h, 218)
        for v in Layout.allViews { XCTAssertGreaterThanOrEqual(Layout.shape(v).w, 0, v) }
    }
}

final class FormatTests: XCTestCase {
    func testClockPercentUntil() {
        XCTAssertEqual(Format.clock(65), "1:05")
        XCTAssertEqual(Format.clock(3665), "1:01:05")
        XCTAssertEqual(Format.clock(5.37, tenths: true), "0:05.3")
        XCTAssertEqual(Format.clock(-4), "0:00")
        XCTAssertEqual(Format.percent(0.426), "43%"); XCTAssertEqual(Format.percent(7), "100%")
        XCTAssertEqual(Format.until(20, now: 0), "now")
        XCTAssertEqual(Format.until(12 * 60, now: 0), "in 12m")
        XCTAssertEqual(Format.until(125 * 60, now: 0), "in 2h 5m")
        XCTAssertEqual(Format.until(120 * 60, now: 0), "in 2h")
    }

    func testParseDuration() {
        XCTAssertEqual(Format.parseDuration("25"), 1500)
        XCTAssertEqual(Format.parseDuration("25m"), 1500)
        XCTAssertEqual(Format.parseDuration("90s"), 90)
        XCTAssertEqual(Format.parseDuration("1h30m"), 5400)
        XCTAssertEqual(Format.parseDuration("1 hour and 5 minutes"), 3900)
        XCTAssertEqual(Format.parseDuration("10:00"), 600)
        XCTAssertEqual(Format.parseDuration("1:00:05"), 3605)
        XCTAssertEqual(Format.parseDuration("25x"), 0)
        XCTAssertEqual(Format.parseDuration("soon"), 0)
        XCTAssertEqual(Format.parseDuration(""), 0)
    }

    func testClip() {
        XCTAssertEqual(Format.clip("hello", 10), "hello")
        XCTAssertEqual(Format.clip("hello world", 7), "hello…")
        XCTAssertEqual(Format.clip(nil, 4), "")
    }
}

final class HudTests: XCTestCase {
    func testSameKeyReplacesAndOthersQueue() {
        var q = HudQueue()
        q.show(HudSpec(layout: "toast", key: "a", title: "one", durationMs: 4000), now: 0)
        q.show(HudSpec(layout: "toast", key: "a", title: "two", durationMs: 4000), now: 100)
        XCTAssertEqual(q.current?.title, "two"); XCTAssertTrue(q.queue.isEmpty)
        for i in 0..<5 { q.show(HudSpec(layout: "label", key: "k\(i)", title: "q\(i)"), now: 200) }
        XCTAssertEqual(q.queue.map(\.title), ["q2", "q3", "q4"])
        XCTAssertFalse(q.tick(now: 4000)); XCTAssertTrue(q.tick(now: 4100))
        XCTAssertEqual(q.current?.title, "q2")
    }

    func testLevelCoversThenToastReturns() {
        var q = HudQueue()
        q.show(HudSpec(layout: "toast", title: "Build finished", durationMs: 4000), now: 0)
        q.show(HudSpec(layout: "progress", key: "volume", value: 0.4), now: 1000)
        XCTAssertEqual(q.current?.key, "volume")
        q.show(HudSpec(layout: "progress", key: "volume", value: 0.5), now: 1500)
        XCTAssertEqual(q.current?.value, 0.5); XCTAssertEqual(q.endsAt, 1500 + 1600)
        XCTAssertTrue(q.tick(now: 3100))
        XCTAssertEqual(q.current?.title, "Build finished"); XCTAssertEqual(q.endsAt, 3100 + 3000)
        XCTAssertTrue(q.tick(now: 6100)); XCTAssertNil(q.current)
    }

    func testDismissAndMinimum() {
        var q = HudQueue()
        q.show(HudSpec(layout: "label", key: "x", durationMs: 5), now: 0)
        XCTAssertEqual(q.endsAt, 600)
        q.show(HudSpec(layout: "label", key: "y"), now: 0)
        q.dismiss(keys: ["x"], now: 10)
        XCTAssertEqual(q.current?.key, "y")
        q.clear(); XCTAssertNil(q.current)
    }
}

final class ActivityTests: XCTestCase {
    func testUpsertKeepsFieldsAndExpires() {
        var a = Activities()
        XCTAssertEqual(a.upsert(id: " ", payload: [:], now: 0), "missing id")
        XCTAssertEqual(a.upsert(id: "build", payload: ["title": "Building", "progress": 0.4, "ttl": 10], now: 100), "ok")
        XCTAssertEqual(a.upsert(id: "build", payload: ["progress": 3], now: 101), "ok")
        XCTAssertEqual(a.current?.title, "Building"); XCTAssertEqual(a.current?.progress, 1); XCTAssertEqual(a.current?.expires, 110)
        _ = a.upsert(id: "other", payload: ["progress": -2], now: 102)
        XCTAssertEqual(a.current?.id, "other"); XCTAssertEqual(a.current?.progress, -1)
        XCTAssertFalse(a.expire(now: 109)); XCTAssertTrue(a.expire(now: 110))
        XCTAssertEqual(a.all.map(\.id), ["other"])
        XCTAssertNotNil(a.end(id: "other")); XCTAssertNil(a.end(id: "other"))
    }
}

final class SettingsTests: XCTestCase {
    func testDefaultsAndBadValues() {
        let s = Settings(["style": "sideways", "scale": 9, "jarvisWake": "yes", "idleFace": "clock"])
        XCTAssertFalse(s.menuBar); XCTAssertEqual(s.scale, 2); XCTAssertFalse(s.bool("jarvisWake")); XCTAssertEqual(s.idleFace, "clock")
        XCTAssertFalse(Settings().bool("jarvisActs")); XCTAssertFalse(Settings().bool("jarvisWake"))
        XCTAssertEqual(Settings().string("jarvisAgent"), "antigravity"); XCTAssertEqual(Settings().mediaSource, "apps")
        XCTAssertNil(Settings.parse(Data("{\"style\":".utf8))); XCTAssertNil(Settings.parse(Data("[1]".utf8)))
        let back = Settings.parse(Settings(["style": "menubar"]).encoded())
        XCTAssertEqual(back?.menuBar, true); XCTAssertEqual(back?.values.count, Settings.defaults.count)
    }
}

final class AgentTests: XCTestCase {
    func testAntigravityInvocation() {
        let agy = Agents.builtIn[0]
        XCTAssertEqual(agy.invocation(prompt: "hi there", conversation: "", acts: false), ["--output-format", "stream-json", "--print=hi there"])
        XCTAssertEqual(agy.invocation(prompt: "hi", conversation: "c1", acts: true),
                       ["--output-format", "stream-json", "--print=hi", "--dangerously-skip-permissions", "--conversation", "c1"])
    }

    func testLocateMergeSlug() {
        let have: Set<String> = ["/opt/homebrew/bin/agy", "/x/custom"]
        XCTAssertEqual(Agents.locate("agy", folders: ["/a", "/opt/homebrew/bin"], isExecutable: have.contains), "/opt/homebrew/bin/agy")
        XCTAssertNil(Agents.locate("claude", folders: ["/a"], isExecutable: have.contains))
        XCTAssertEqual(Agents.locate("/x/custom", isExecutable: have.contains), "/x/custom")
        XCTAssertNil(Agents.locate("../agy", isExecutable: { _ in true }))
        var mine = Agents.builtIn[0]; mine.command = "/x/custom"
        let extra = Agent(id: "hermes", name: "Hermes", command: "hermes", arguments: ["{prompt}"])
        let merged = Agents.merged(saved: [mine, extra])
        XCTAssertEqual(merged.count, Agents.builtIn.count + 1); XCTAssertEqual(merged[0].command, "/x/custom"); XCTAssertEqual(merged.last?.id, "hermes")
        XCTAssertEqual(Agents.slug("My Agent!", taken: ["my-agent"]), "my-agent-2"); XCTAssertEqual(Agents.slug("??", taken: []), "agent")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("island-\(UUID().uuidString)/agents.json")
        Agents.save(merged, to: url)
        XCTAssertEqual(Agents.load(from: url), merged)
        XCTAssertEqual(Agents.load(from: url.appendingPathExtension("none")), Agents.builtIn)
    }

    func testStreamFromDocumentedEvents() {
        var s = AgentStream(format: "antigravity")
        s.feed("{\"event\":\"init\",\"conversation_id\":\"c3b6\",\"init\":{\"permission_mode\":\"request-review\"}}\n{\"event\":\"step_upd")
        XCTAssertEqual(s.conversation, "c3b6")
        s.feed("ate\",\"step_update\":{\"step_index\":1,\"state\":\"ACTIVE\",\"step_type\":\"tool\",\"tool_name\":\"run_command\"}}\n")
        XCTAssertEqual(s.status, "Running command…")
        s.feed("not json\n{\"event\":\"step_update\",\"step_update\":{\"step_type\":\"agent_response\",\"text_delta\":\"Git re\"}}\n")
        s.feed("{\"event\":\"step_update\",\"step_update\":{\"step_type\":\"agent_response\",\"text_delta\":\"base.\\n\"}}\n")
        XCTAssertEqual(s.text, "Git rebase."); XCTAssertEqual(s.status, "Responding…")
        s.feed("{\"event\":\"result\",\"result\":{\"conversation_id\":\"c3b6\",\"status\":\"SUCCESS\",\"response\":\"Git rebase rewrites.\\n\"}}")
        XCTAssertEqual(s.text, "Git rebase.")
        s.finish()
        XCTAssertEqual(s.text, "Git rebase rewrites."); XCTAssertEqual(s.error, "")
        var bad = AgentStream(format: "antigravity")
        bad.feed("{\"event\":\"result\",\"result\":{\"status\":\"ERROR\",\"error\":\"authentication required\"}}\n")
        XCTAssertEqual(bad.error, "authentication required")
        var plain = AgentStream(format: "text")
        plain.feed("Hello "); plain.feed("there\n"); plain.finish()
        XCTAssertEqual(plain.text, "Hello there")
    }

    func testSpeechAndWake() {
        XCTAssertEqual(JarvisText.forSpeech("**Done.** See `main.swift` and [docs](https://x.y/z)."), "Done. See main.swift and docs.")
        XCTAssertEqual(JarvisText.forSpeech("Here:\n```\nlet a = 1\n```\nOK"), "Here: I've shown the code on screen. OK")
        let long = String(repeating: "This is a sentence. ", count: 40)
        let spoken = JarvisText.forSpeech(long)
        XCTAssertLessThanOrEqual(spoken.count, 480); XCTAssertTrue(spoken.hasSuffix("."))
        XCTAssertEqual(JarvisText.afterWake("Hey Jarvis, what time is it"), "what time is it")
        XCTAssertEqual(JarvisText.afterWake("okay jarvis"), "")
        XCTAssertNil(JarvisText.afterWake("jarvis is a film character"))
        XCTAssertNil(JarvisText.afterWake("what a day"))
    }
}

final class ClockTests: XCTestCase {
    func testTimerPauseResumeFinish() {
        var c = Clocks()
        c.startTimer(seconds: 0, label: "", now: 0); XCTAssertFalse(c.timerActive)
        c.startTimer(seconds: 100, label: "Focus", now: 1000)
        XCTAssertEqual(c.timerLeft(now: 1025), 75); XCTAssertEqual(c.timerProgress(now: 1025), 0.25)
        c.toggleTimer(now: 1025); XCTAssertTrue(c.timerPaused)
        XCTAssertEqual(c.timerLeft(now: 5000), 75); XCTAssertFalse(c.timerFinished(now: 5000))
        c.toggleTimer(now: 5000); XCTAssertEqual(c.timerLeft(now: 5010), 65)
        XCTAssertFalse(c.timerFinished(now: 5074)); XCTAssertTrue(c.timerFinished(now: 5075))
        XCTAssertFalse(c.timerActive); XCTAssertFalse(c.timerFinished(now: 5076))
    }

    func testStopwatch() {
        var c = Clocks()
        c.toggleStopwatch(now: 10); XCTAssertEqual(c.stopwatchElapsed(now: 14.5), 4.5)
        c.toggleStopwatch(now: 15); XCTAssertEqual(c.stopwatchElapsed(now: 99), 5); XCTAssertTrue(c.stopwatchActive)
        c.toggleStopwatch(now: 100); XCTAssertEqual(c.stopwatchElapsed(now: 102), 7)
        c.resetStopwatch(); XCTAssertFalse(c.stopwatchActive); XCTAssertEqual(c.stopwatchElapsed(now: 200), 0)
    }
}

final class SocketTests: XCTestCase {
    func testRoundTrip() {
        let path = NSTemporaryDirectory() + "isl-\(UUID().uuidString.prefix(8)).sock"
        XCTAssertNil(LocalSocket.send(["state"], to: path))
        let server = LocalSocket.Server(path: path)
        XCTAssertTrue(server.start { args in args.reversed().joined(separator: " ") })
        XCTAssertEqual(LocalSocket.send(["toast", "Build finished", "0 errors"], to: path), "0 errors Build finished toast")
        XCTAssertEqual(LocalSocket.send([], to: path), "")
        server.stop()
        XCTAssertNil(LocalSocket.send(["state"], to: path))
        XCTAssertFalse(LocalSocket.Server(path: "/" + String(repeating: "x", count: 200)).start { _ in "" })
    }
}

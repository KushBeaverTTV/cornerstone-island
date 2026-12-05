import Foundation

/// The timer and the stopwatch. Time is passed in (seconds), so tests drive it by hand.
public struct Clocks: Equatable {
    public private(set) var timerTotal = 0.0
    public private(set) var timerLabel = ""
    /// When a running timer ends; 0 when paused or off.
    private var timerEnds = 0.0
    /// What a paused timer has left.
    private var timerHeld = 0.0
    private var watchStarted = 0.0
    private var watchHeld = 0.0
    public private(set) var stopwatchRunning = false
    public private(set) var stopwatchActive = false

    public init() {}

    public var timerActive: Bool { timerTotal > 0 }
    public var timerPaused: Bool { timerActive && timerEnds == 0 }
    public func timerLeft(now: Double) -> Double { !timerActive ? 0 : timerPaused ? timerHeld : max(0, timerEnds - now) }
    /// 0 at the start, 1 when done.
    public func timerProgress(now: Double) -> Double { timerActive ? Format.clamp01(1 - timerLeft(now: now) / timerTotal) : 0 }

    public mutating func startTimer(seconds: Double, label: String, now: Double) {
        guard seconds > 0 else { return }
        timerTotal = seconds; timerLabel = Format.clip(label, 60); timerEnds = now + seconds; timerHeld = 0
    }
    public mutating func toggleTimer(now: Double) {
        guard timerActive else { return }
        if timerPaused { timerEnds = now + timerHeld; timerHeld = 0 } else { timerHeld = timerLeft(now: now); timerEnds = 0 }
    }
    public mutating func cancelTimer() { timerTotal = 0; timerEnds = 0; timerHeld = 0; timerLabel = "" }
    /// True once, when a running timer reaches zero; the timer is then off.
    public mutating func timerFinished(now: Double) -> Bool {
        guard timerActive, !timerPaused, now >= timerEnds else { return false }
        cancelTimer()
        return true
    }

    public func stopwatchElapsed(now: Double) -> Double { watchHeld + (stopwatchRunning ? max(0, now - watchStarted) : 0) }
    public mutating func toggleStopwatch(now: Double) {
        if stopwatchRunning { watchHeld = stopwatchElapsed(now: now); stopwatchRunning = false }
        else { watchStarted = now; stopwatchRunning = true; stopwatchActive = true }
    }
    public mutating func resetStopwatch() { watchHeld = 0; stopwatchRunning = false; stopwatchActive = false }
}

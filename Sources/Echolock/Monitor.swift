import AppKit
import EcholockAudio
import ServiceManagement
import SonarDSP
import SwiftUI

/// What happens when you walk away.
enum LeaveAction: String, CaseIterable, Identifiable {
    case lock, sleepDisplay
    var id: String { rawValue }
    var title: String { self == .lock ? "Lock the screen" : "Sleep the display" }
}

/// Runs everything: decides when to listen, feeds readings to the scorer, and locks.
/// All on the main thread.
final class Monitor: ObservableObject {
    // Settings, saved in UserDefaults.
    private let defaults = UserDefaults.standard
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled"); refresh() } }
    @Published var awayDuration: Double {
        didSet { defaults.set(awayDuration, forKey: "awayDuration"); refresh() }
    }
    @Published var idleBeforeListening: Double {
        didSet {
            defaults.set(idleBeforeListening, forKey: "idleBeforeListening")
            refresh()
        }
    }
    @Published var leaveAction: LeaveAction { didSet { defaults.set(leaveAction.rawValue, forKey: "leaveAction") } }
    @Published var frequency: Double {
        didSet {
            defaults.set(frequency, forKey: "frequency")
            engine.frequency = frequency
            refresh()
        }
    }
    @Published var calibration: Calibration? {
        didSet { defaults.set(try? JSONEncoder().encode(calibration), forKey: "calibration") }
    }

    @Published var places = TrustedPlaces() {
        didSet {
            guard places != oldValue, !isPreview else { return }
            defaults.set(try? JSONEncoder().encode(places), forKey: "trustedPlaces")
            networkChanged()
        }
    }
    /// Don't lock while a video, a call or a presentation keeps the display awake.
    @Published var holdForVideo = false {
        didSet {
            guard !isPreview else { return }
            defaults.set(holdForVideo, forKey: "holdForVideo")
            refresh()
        }
    }
    /// The Wi-Fi network's name, or nil when there is none or macOS doesn't allow reading it.
    @Published private(set) var network: String?
    @Published private(set) var wifiPermission: WiFi.Permission = .unknown

    @Published private(set) var status: Status = .starting
    @Published private(set) var score: Double?
    @Published private(set) var snr: Double?
    @Published private(set) var pausedUntil: Date?
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch { NSLog("Echolock: launch at login failed: \(error)") }
        }
    }

    enum Status: Equatable {
        case starting
        case off
        case paused
        case needsCalibration
        case problem(String)
        case inUse
        case warmingUp
        case present
        case cannotHear
        case away(remaining: Double)
        case locked
        case calibrating
        case trusted(String)
        case video
    }

    let isPreview: Bool
    let engine = SonarEngine()
    private lazy var wifi = WiFi()
    private var decider = AwayDecider()
    private var scorer = PresenceScorer(window: 2)
    private var timer: Timer?
    private var screenLocked = false
    /// While calibrating, readings go here instead of to the decider.
    var calibrationSink: ((Double?, Double?) -> Void)?

    /// For screenshots (`--showcase`): sample "You're here" state. Starts no audio and no timers.
    init(preview: Void) {
        isPreview = true
        enabled = true
        awayDuration = 8
        idleBeforeListening = 20
        leaveAction = .lock
        frequency = 20_000
        calibration = Calibration(presentScore: 0.09, awayScore: 0.012, frequency: 20_000)
        status = .present
        score = 0.06
        snr = 28
    }

    /// For `--demo`: shows the given status and presence score.
    func previewShow(_ status: Status, score: Double?) {
        guard isPreview else { return }
        if self.status != status { self.status = status }
        self.score = score
    }

    init() {
        isPreview = false
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["enabled": true, "awayDuration": 8.0, "idleBeforeListening": 20.0, "frequency": 20_000.0])
        enabled = defaults.bool(forKey: "enabled")
        awayDuration = defaults.double(forKey: "awayDuration")
        idleBeforeListening = defaults.double(forKey: "idleBeforeListening")
        leaveAction = LeaveAction(rawValue: defaults.string(forKey: "leaveAction") ?? "") ?? .lock
        frequency = defaults.double(forKey: "frequency")
        calibration = defaults.data(forKey: "calibration").flatMap { try? JSONDecoder().decode(Calibration.self, from: $0) }
        places = TrustedPlaces.decode(defaults.data(forKey: "trustedPlaces"))
        holdForVideo = defaults.bool(forKey: "holdForVideo")
        engine.frequency = frequency
        wifi.onChange = { [weak self] in self?.networkChanged() }
        engine.onReading = { [weak self] reading in self?.handle(reading) }
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.screenLocked = true
            self?.refresh()
        }
        center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.screenLocked = false
            self?.decider.reset()
            self?.refresh()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screenLocked = true; self?.refresh() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screenLocked = false; self?.decider.reset(); self?.refresh() }
        networkChanged()
    }

    // MARK: - Main loop

    /// Seconds since the last key press, click or trackpad touch.
    static var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Works out what to do now, then sleeps until something could have changed.
    func refresh() {
        guard !isPreview else { return }
        update()
        scheduleNext()
    }

    /// Wakes only when needed, to save battery: four times a second while the
    /// microphone is listening; otherwise once, at the moment the Mac could have been
    /// idle long enough to start listening. Off, locked or waiting for calibration, it
    /// doesn't wake at all: settings, unlock and wake notifications call `refresh`.
    private func scheduleNext() {
        let interval: TimeInterval?
        switch status {
        case .off, .locked, .needsCalibration, .calibrating, .trusted:
            interval = nil
        case .paused:
            interval = pausedUntil.map { max(1, $0.timeIntervalSinceNow) }
        case .problem, .video:
            interval = 10
        case .inUse where !engine.isRunning:
            interval = max(0.5, decider.settings.idleBeforeListening - Self.idleSeconds)
        default:
            interval = 0.25
        }
        timer?.invalidate()
        timer = nil
        guard let interval else { return }
        let next = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.refresh() }
        next.tolerance = interval < 1 ? 0.05 : interval * 0.1
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func update() {
        if status == .calibrating { return }
        if let until = pausedUntil, until <= Date() { pausedUntil = nil }

        let blocked: Status? = {
            if !enabled { return .off }
            if pausedUntil != nil { return .paused }
            if screenLocked { return .locked }
            if case let .trusted(name) = places.place(network: network) { return .trusted(name) }
            guard let cal = calibration, cal.isUsable, cal.frequency == frequency else { return .needsCalibration }
            if let problem = engine.blockingProblem() { return .problem(problem.message) }
            return nil
        }()
        if let blocked {
            stopListening()
            decider.reset()
            status = blocked
            return
        }

        var usual = AwayDecider.Settings()
        usual.awayDuration = awayDuration
        usual.idleBeforeListening = idleBeforeListening
        decider.settings = places.settings(usual, at: places.place(network: network))

        let idle = Self.idleSeconds
        if holdForVideo, decider.shouldListen(idleSeconds: idle), ScreenInUse.now {
            stopListening()
            decider.reset()
            status = .video
            return
        }
        if decider.shouldListen(idleSeconds: idle) {
            startListening()
        } else {
            stopListening()
        }
        let threshold = calibration?.threshold ?? .infinity
        let lockNow = decider.update(now: Date().timeIntervalSinceReferenceDate, idleSeconds: idle,
                                     score: engine.isRunning ? scorer.score : nil, snr: scorer.snr, threshold: threshold)
        status = Self.status(for: decider.state)
        if lockNow {
            stopListening()
            leave()
        }
    }

    private static func status(for state: AwayDecider.State) -> Status {
        switch state {
        case .inUse: return .inUse
        case .present: return .present
        case .warmingUp: return .warmingUp
        case .cannotHear: return .cannotHear
        case let .away(remaining): return .away(remaining: remaining)
        case .locked: return .locked
        }
    }

    private func handle(_ reading: SonarReading) {
        scorer.add(reading)
        score = scorer.score
        snr = scorer.snr
        calibrationSink?(scorer.score, scorer.snr)
    }

    func startListening() {
        guard !engine.isRunning else { return }
        scorer.reset()
        do {
            try engine.start()
        } catch {
            status = .problem(error.localizedDescription)
        }
    }

    func stopListening() {
        guard engine.isRunning else { return }
        engine.stop()
        scorer.reset()
        score = nil
        snr = nil
    }

    private func leave() {
        switch leaveAction {
        case .lock: ScreenLock.lock()
        case .sleepDisplay: ScreenLock.sleepDisplay()
        }
    }

    // MARK: - Trusted places

    private func networkChanged() {
        wifi.watch(places.enabled)
        wifiPermission = wifi.permission
        network = places.enabled ? wifi.network : nil
        refresh()
    }

    func setTrustedPlaces(_ on: Bool) {
        places.enabled = on
        if on, wifiPermission == .unknown { wifi.askForPermission() }
    }

    func askForWiFiName() { wifi.askForPermission() }

    /// How long until it locks here, for the menu's text.
    var idleHere: Double { isPreview ? idleBeforeListening : decider.settings.idleBeforeListening }

    // MARK: - Pause

    func pause(for seconds: TimeInterval) {
        pausedUntil = Date().addingTimeInterval(seconds)
        refresh()
    }

    func resume() {
        pausedUntil = nil
        refresh()
    }

    // MARK: - Calibration

    func beginCalibration() {
        stopListening()
        status = .calibrating
        startListening()
    }

    func endCalibration(_ result: Calibration?) {
        calibrationSink = nil
        stopListening()
        if let result { calibration = result }
        status = .starting
        decider.reset()
        refresh()
    }
}

/// Locks the screen the way Control-Command-Q does.
enum ScreenLock {
    static func lock() {
        // login.framework is private but has offered this function for years.
        typealias LockFn = @convention(c) () -> Void
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            unsafeBitCast(symbol, to: LockFn.self)()
        } else {
            sleepDisplay()
        }
    }

    /// With "Require password after screen saver begins or display is turned off" set to
    /// Immediately, this also locks.
    static func sleepDisplay() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }
}

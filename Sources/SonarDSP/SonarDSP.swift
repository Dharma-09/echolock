import Foundation

/// Measures how strongly one frequency is present in a block of samples (Goertzel).
public enum Goertzel {
    /// Amplitude of `frequency` in `samples`. A full-scale sine of amplitude A returns about A.
    public static func amplitude<C: Collection>(of frequency: Double, in samples: C, sampleRate: Double) -> Double
    where C.Element == Float {
        let n = samples.count
        guard n > 0 else { return 0 }
        let k = (Double(n) * frequency / sampleRate).rounded()
        let w = 2 * Double.pi * k / Double(n)
        let coeff = 2 * cos(w)
        var s1 = 0.0, s2 = 0.0
        for x in samples {
            let s0 = Double(x) + coeff * s1 - s2
            s2 = s1
            s1 = s0
        }
        let power = s1 * s1 + s2 * s2 - coeff * s1 * s2
        return 2 * sqrt(max(power, 0)) / Double(n)
    }
}

/// One short block of microphone audio, reduced to what the detector needs.
public struct SonarReading: Equatable, Sendable {
    public var time: Double
    /// Amplitude of the tone as heard by the microphone (direct sound plus echoes).
    public var tone: Double
    /// Amplitude of nearby frequencies, for a signal-to-noise check.
    public var noise: Double

    public init(time: Double, tone: Double, noise: Double) {
        self.time = time
        self.tone = tone
        self.noise = noise
    }

    /// Tone to noise, in decibels.
    public var snr: Double { 20 * log10(max(tone, 1e-12) / max(noise, 1e-12)) }
}

/// Turns a stream of measurements into a presence score.
///
/// A person in front of the laptop is never perfectly still. Breathing and small
/// movements change the echo of the ultrasonic tone, so its received strength
/// wobbles. An empty room gives a steady echo. The score is the average change
/// between consecutive blocks, relative to the tone's strength: high when someone
/// is there, low when nobody is (Tarzia et al., "Sonar-based measurement of user
/// presence and attention", UbiComp 2009).
public struct PresenceScorer: Sendable {
    /// Seconds of history used for each score.
    public var window: Double
    private var history: [SonarReading] = []

    public init(window: Double = 2.0) {
        self.window = window
    }

    public mutating func add(_ m: SonarReading) {
        history.append(m)
        let cutoff = m.time - window
        if let first = history.firstIndex(where: { $0.time >= cutoff }), first > 0 {
            history.removeFirst(first)
        }
    }

    public mutating func reset() { history.removeAll() }

    /// Seconds of audio collected so far (up to `window`).
    public var span: Double {
        guard let first = history.first, let last = history.last else { return 0 }
        return last.time - first.time
    }

    /// Mean relative change of the tone between consecutive blocks; nil until there is enough audio.
    public var score: Double? {
        guard history.count >= 8 else { return nil }
        let mean = history.reduce(0) { $0 + $1.tone } / Double(history.count)
        guard mean > 0 else { return nil }
        var total = 0.0
        for i in 1..<history.count {
            total += abs(history[i].tone - history[i - 1].tone)
        }
        return total / Double(history.count - 1) / mean
    }

    /// Median signal-to-noise over the window, in dB.
    public var snr: Double? {
        guard !history.isEmpty else { return nil }
        return median(history.map(\.snr))
    }
}

/// The result of standing still, then walking away.
public struct Calibration: Codable, Equatable, Sendable {
    public var presentScore: Double
    public var awayScore: Double
    public var frequency: Double
    public var date: Date

    public init(presentScore: Double, awayScore: Double, frequency: Double, date: Date = Date()) {
        self.presentScore = presentScore
        self.awayScore = awayScore
        self.frequency = frequency
        self.date = date
    }

    /// Halfway between the two, on a log scale.
    public var threshold: Double { sqrt(presentScore * awayScore) }

    /// How clearly "here" and "away" differ. Below `minimumSeparation` the result can't be trusted.
    public var separation: Double { awayScore > 0 ? presentScore / awayScore : .infinity }

    public static let minimumSeparation = 1.6

    public var isUsable: Bool { separation >= Self.minimumSeparation }

    /// Build from the scores collected in each phase. Medians shrug off a cough or a door.
    public static func from(present: [Double], away: [Double], frequency: Double) -> Calibration? {
        guard present.count >= 3, away.count >= 3 else { return nil }
        return Calibration(presentScore: median(present), awayScore: median(away), frequency: frequency)
    }
}

/// Decides when to listen and when to lock.
public struct AwayDecider: Sendable {
    public struct Settings: Equatable, Sendable {
        /// Only listen once nobody has touched the keyboard or trackpad for this long.
        public var idleBeforeListening: Double = 20
        /// Lock once the score has stayed below the threshold for this long.
        public var awayDuration: Double = 8
        /// Ignore scores until this much audio has been heard after listening starts.
        public var warmUp: Double = 2.5
        /// Below this the tone is too faint to judge; never lock on a faint tone.
        public var minimumSNR: Double = 12

        public init() {}
    }

    public enum State: Equatable, Sendable {
        /// Someone is using the keyboard or trackpad.
        case inUse
        /// Listening, and the person seems to be there.
        case present
        /// Listening, still collecting enough audio.
        case warmingUp
        /// The tone is too faint to judge, so nothing will lock.
        case cannotHear
        /// Listening, and nobody seems to be there. Locks when `remaining` reaches 0.
        case away(remaining: Double)
        /// Locked; waits for the person to come back.
        case locked
    }

    public var settings: Settings
    public private(set) var state: State = .inUse
    private var listeningSince: Double?
    private var awaySince: Double?

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// Whether the microphone and tone should be on right now.
    public func shouldListen(idleSeconds: Double) -> Bool {
        state != .locked && idleSeconds >= settings.idleBeforeListening
    }

    /// Update with the latest facts. Returns true exactly once when it is time to lock.
    public mutating func update(now: Double, idleSeconds: Double, score: Double?, snr: Double?, threshold: Double) -> Bool {
        if state == .locked {
            // Stay locked until someone uses the Mac again.
            if idleSeconds < settings.idleBeforeListening { state = .inUse; listeningSince = nil; awaySince = nil }
            return false
        }
        guard idleSeconds >= settings.idleBeforeListening else {
            state = .inUse
            listeningSince = nil
            awaySince = nil
            return false
        }
        if listeningSince == nil { listeningSince = now }
        guard let start = listeningSince, now - start >= settings.warmUp, let score else {
            state = .warmingUp
            return false
        }
        guard let snr, snr >= settings.minimumSNR else {
            state = .cannotHear
            awaySince = nil
            return false
        }
        if score >= threshold {
            state = .present
            awaySince = nil
            return false
        }
        let since = awaySince ?? now
        awaySince = since
        let remaining = settings.awayDuration - (now - since)
        if remaining <= 0 {
            state = .locked
            awaySince = nil
            listeningSince = nil
            return true
        }
        state = .away(remaining: remaining)
        return false
    }

    /// Call when the screen was locked by something else, or the person paused.
    public mutating func reset() {
        state = .inUse
        listeningSince = nil
        awaySince = nil
    }
}

public func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let s = values.sorted()
    let m = s.count / 2
    return s.count % 2 == 0 ? (s[m - 1] + s[m]) / 2 : s[m]
}

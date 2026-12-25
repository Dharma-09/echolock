import XCTest
@testable import SonarDSP

final class SonarDSPTests: XCTestCase {
    let rate = 48_000.0
    let tone = 20_000.0
    let block = 2_400  // 50 ms

    /// Deterministic pseudo-random numbers in -1...1.
    struct Noise {
        var state: UInt64 = 0x9E3779B97F4A7C15
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(Int64(bitPattern: state >> 11) % 1_000_000) / 1_000_000
        }
    }

    /// Simulate the microphone: the tone at `amplitude(blockIndex)` plus background noise.
    func measurements(seconds: Double, amplitude: (Int) -> Double, noiseLevel: Double = 0.002) -> [SonarReading] {
        var noise = Noise()
        var out: [SonarReading] = []
        var phase = 0.0
        let blocks = Int(seconds * rate) / block
        for b in 0..<blocks {
            let a = amplitude(b)
            var samples = [Float](repeating: 0, count: block)
            for i in 0..<block {
                samples[i] = Float(a * sin(phase) + noiseLevel * noise.next())
                phase += 2 * .pi * tone / rate
            }
            let t = Double(b * block) / rate
            out.append(SonarReading(
                time: t,
                tone: Goertzel.amplitude(of: tone, in: samples, sampleRate: rate),
                noise: (Goertzel.amplitude(of: tone - 600, in: samples, sampleRate: rate)
                    + Goertzel.amplitude(of: tone + 600, in: samples, sampleRate: rate)) / 2
            ))
        }
        return out
    }

    func scores(_ ms: [SonarReading]) -> [Double] {
        var scorer = PresenceScorer(window: 2)
        var out: [Double] = []
        for m in ms {
            scorer.add(m)
            if scorer.span >= 1.9, let s = scorer.score { out.append(s) }
        }
        return out
    }

    func testGoertzelMeasuresToneAmplitude() {
        let samples = (0..<4800).map { Float(0.3 * sin(2 * Double.pi * tone * Double($0) / rate)) }
        XCTAssertEqual(Goertzel.amplitude(of: tone, in: samples, sampleRate: rate), 0.3, accuracy: 0.01)
        XCTAssertLessThan(Goertzel.amplitude(of: tone - 1000, in: samples, sampleRate: rate), 0.01)
    }

    func testPersonMakesEchoWobble() {
        // Empty room: steady echo. Person: echo strength wanders a few percent with breathing and small moves.
        var walk = Noise(state: 42)
        var level = 0.0
        let present = measurements(seconds: 12) { b in
            level = level * 0.9 + 0.02 * walk.next()
            return 0.05 * (1 + level + 0.03 * sin(Double(b) * 0.3))
        }
        let away = measurements(seconds: 12) { _ in 0.05 }

        let p = median(scores(present)), a = median(scores(away))
        XCTAssertGreaterThan(p, a * 3, "present \(p) vs away \(a)")

        let cal = Calibration.from(present: scores(present), away: scores(away), frequency: tone)!
        XCTAssertTrue(cal.isUsable)
        XCTAssertGreaterThan(p, cal.threshold)
        XCTAssertLessThan(a, cal.threshold)
    }

    func testSNRIsHighForClearToneAndLowWithoutIt() {
        let clear = measurements(seconds: 1) { _ in 0.05 }
        let silent = measurements(seconds: 1) { _ in 0 }
        XCTAssertGreaterThan(median(clear.map(\.snr)), 20)
        XCTAssertLessThan(median(silent.map(\.snr)), 12)
    }

    func testCalibrationRejectsNoDifference() {
        let cal = Calibration.from(present: [0.010, 0.011, 0.012], away: [0.009, 0.010, 0.011], frequency: tone)!
        XCTAssertFalse(cal.isUsable)
        XCTAssertNil(Calibration.from(present: [0.01], away: [0.001], frequency: tone))
    }

    func testScorerNeedsEnoughAudio() {
        var s = PresenceScorer()
        s.add(SonarReading(time: 0, tone: 0.05, noise: 0.001))
        XCTAssertNil(s.score)
    }

    // MARK: - Decider

    func testDoesNotListenWhileInUse() {
        var d = AwayDecider()
        XCTAssertFalse(d.shouldListen(idleSeconds: 5))
        XCTAssertFalse(d.update(now: 0, idleSeconds: 5, score: 0, snr: 40, threshold: 1))
        XCTAssertEqual(d.state, .inUse)
    }

    func testLocksAfterAwayDuration() {
        var d = AwayDecider()
        var locked: [Double] = []
        for i in 0...200 {
            let t = Double(i) * 0.1
            if d.update(now: t, idleSeconds: 20 + t, score: 0.001, snr: 40, threshold: 0.01) { locked.append(t) }
        }
        // 2.5 s warm-up, then 8 s away.
        XCTAssertEqual(locked.count, 1)
        XCTAssertEqual(locked.first!, 10.5, accuracy: 0.11)
        XCTAssertEqual(d.state, .locked)
    }

    func testPresenceResetsTheCountdown() {
        var d = AwayDecider()
        var lockedAt: Double?
        for i in 0...300 {
            let t = Double(i) * 0.1
            // Away, except one second of movement at 8 s.
            let score = (8.0..<9.0).contains(t) ? 0.05 : 0.001
            if d.update(now: t, idleSeconds: 20 + t, score: score, snr: 40, threshold: 0.01) { lockedAt = t; break }
        }
        XCTAssertNotNil(lockedAt)
        XCTAssertGreaterThan(lockedAt!, 16.9)
    }

    func testNeverLocksWhenToneIsTooFaint() {
        var d = AwayDecider()
        for i in 0...400 {
            let t = Double(i) * 0.1
            XCTAssertFalse(d.update(now: t, idleSeconds: 20 + t, score: 0.0001, snr: 3, threshold: 0.01))
        }
        XCTAssertEqual(d.state, .cannotHear)
    }

    func testTouchingTheMacCancelsCountdown() {
        var d = AwayDecider()
        for i in 0..<80 { _ = d.update(now: Double(i) * 0.1, idleSeconds: 20 + Double(i) * 0.1, score: 0.001, snr: 40, threshold: 0.01) }
        if case .away = d.state {} else { XCTFail("expected away, got \(d.state)") }
        XCTAssertFalse(d.update(now: 8.1, idleSeconds: 0.2, score: 0.001, snr: 40, threshold: 0.01))
        XCTAssertEqual(d.state, .inUse)
    }

    func testStaysLockedUntilSomeoneComesBack() {
        var d = AwayDecider()
        var t = 0.0
        while !d.update(now: t, idleSeconds: 20 + t, score: 0.001, snr: 40, threshold: 0.01) { t += 0.1 }
        XCTAssertFalse(d.shouldListen(idleSeconds: 100))
        XCTAssertFalse(d.update(now: t + 5, idleSeconds: 100, score: 0.001, snr: 40, threshold: 0.01))
        _ = d.update(now: t + 60, idleSeconds: 1, score: nil, snr: nil, threshold: 0.01)
        XCTAssertEqual(d.state, .inUse)
    }
}

final class TrustedPlacesTests: XCTestCase {
    private var home: TrustedPlaces { TrustedPlaces(enabled: true, networks: ["Maple 42"]) }

    func testPlaces() {
        XCTAssertEqual(home.place(network: "Maple 42"), .trusted("Maple 42"))
        XCTAssertEqual(home.place(network: "maple 42"), .elsewhere, "names must match exactly")
        XCTAssertEqual(home.place(network: nil), .elsewhere, "an unknown name is never trusted")
        XCTAssertEqual(TrustedPlaces(enabled: false, networks: ["Maple 42"]).place(network: "Maple 42"), .usual)
        XCTAssertEqual(TrustedPlaces(enabled: true).place(network: "Cafe"), .usual)
    }

    func testStricterElsewhereNeverLoosens() {
        var usual = AwayDecider.Settings()
        usual.awayDuration = 30
        usual.idleBeforeListening = 120
        XCTAssertEqual(home.settings(usual, at: .elsewhere).awayDuration, 5)
        XCTAssertEqual(home.settings(usual, at: .elsewhere).idleBeforeListening, 10)
        XCTAssertEqual(home.settings(usual, at: .usual), usual)
        usual.awayDuration = 3
        XCTAssertEqual(home.settings(usual, at: .elsewhere).awayDuration, 3)
        var easy = home
        easy.stricterElsewhere = false
        XCTAssertEqual(easy.settings(usual, at: .elsewhere), usual)
    }

    func testTrustForgetAndSave() throws {
        var p = TrustedPlaces(enabled: true)
        p.trust("Home"); p.trust("Home"); p.trust("")
        XCTAssertEqual(p.networks, ["Home"])
        XCTAssertEqual(TrustedPlaces.decode(try JSONEncoder().encode(p)), p)
        p.forget("Home")
        XCTAssertTrue(p.networks.isEmpty)
        XCTAssertEqual(TrustedPlaces.decode(nil), TrustedPlaces())
    }
}

import XCTest
@testable import SonarDSP

/// Simulated rooms: this shows the arithmetic works, not that a real Mac hears enough.
final class RangingTests: XCTestCase {
    private let rate = 48_000.0

    /// What the microphone gets when things at these distances reflect the sweep.
    private func block(_ echoes: [(metres: Double, strength: Float)], noise: Float, _ seed: inout UInt64) -> [Float] {
        let pulse = EchoRanger.pulse(sampleRate: rate)
        var out = pulse
        for e in echoes {
            let delay = e.metres * 2 / EchoRanger.speedOfSound * rate
            let whole = Int(delay), part = Float(delay - Double(whole))
            for i in 0..<pulse.count {
                let a = pulse[(i - whole + pulse.count) % pulse.count], b = pulse[(i - whole - 1 + pulse.count) % pulse.count]
                out[i] += e.strength * (a * (1 - part) + b * part)
            }
        }
        return out.map { x in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return x + noise * (Float(seed >> 40) / Float(1 << 24) - 0.5)
        }
    }

    private func motion(_ scene: (Int) -> [(metres: Double, strength: Float)]) -> [Double] {
        var ranger = EchoRanger(sampleRate: rate), seed: UInt64 = 5
        var total = [Double](repeating: 0, count: EchoRanger.bins), n = 0.0
        for t in 0..<16 {
            guard let m = ranger.motion(in: block(scene(t), noise: 0.002, &seed)) else { continue }
            total = zip(total, m).map(+)
            n += 1
        }
        return total.map { $0 / n }
    }

    func testMovementShowsAtItsDistance() {
        let m = motion { t in [(0.6, 0.1), (1.6 + 0.004 * Double(t), 0.05), (3.0, 0.1)] }
        XCTAssertEqual(Double(m.indices.max { m[$0] < m[$1] }!) * EchoRanger.bin, 1.6, accuracy: 0.11)
    }

    func testOwnMovementIsNotTakenForSomeoneBehind() {
        let own = EchoRanger.behind(motion { t in [(0.6 + 0.004 * Double(t), 0.1), (2.0, 0.05)] })
        let visitor = EchoRanger.behind(motion { t in [(0.6 + 0.004 * Double(t), 0.1), (1.8 - 0.02 * Double(t), 0.03)] })
        XCTAssertGreaterThan(visitor, own * 3)
    }
}

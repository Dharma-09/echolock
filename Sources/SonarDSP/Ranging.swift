import Foundation

/// Movement by distance. Short sweeps, played over and over, come back later from things further
/// away, so movement behind the person at the Mac can be told from that person's own, which a
/// steady tone can't do. Used by `sonar-probe lean-in` to find out whether a Mac hears it at all.
public struct EchoRanger {
    public static let speedOfSound = 343.0
    public static let low = 17_500.0, high = 21_500.0
    /// Seconds from one sweep to the next, which is also the length of a block.
    public static let period = 0.05
    /// Distances told apart, in metres.
    public static let bin = 0.1
    public static let bins = 25

    public let sampleRate: Double
    public var blockSize: Int { Int((sampleRate * Self.period).rounded()) }
    private let sweepCos: [Float]
    private let sweepSin: [Float]
    private var previous: (re: [Float], im: [Float])?

    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
        (sweepCos, sweepSin) = Self.sweep(sampleRate: sampleRate)
    }

    /// 8 ms from low to high, faded in and out so that it doesn't click.
    static func sweep(sampleRate: Double) -> ([Float], [Float]) {
        let n = Int(sampleRate * 0.008), length = 0.008
        var re: [Float] = [], im: [Float] = []
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let phase = 2 * .pi * (low * t + (high - low) * t * t / (2 * length))
            let fade = 0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(n - 1))
            re.append(Float(fade * sin(phase)))
            im.append(Float(fade * cos(phase)))
        }
        return (re, im)
    }

    /// One period of sound to play in a loop.
    public static func pulse(sampleRate: Double) -> [Float] {
        let s = sweep(sampleRate: sampleRate).0
        return s + [Float](repeating: 0, count: Int((sampleRate * period).rounded()) - s.count)
    }

    /// Movement since the last block for every distance bin, compared with the sound that goes
    /// straight from the speaker to the microphone. Nil for the first block and for silence.
    public mutating func motion(in block: [Float]) -> [Double]? {
        let n = blockSize, m = sweepCos.count
        guard block.count == n else { return nil }
        // The sweep repeats, so the block wraps around.
        var re = [Float](repeating: 0, count: n), im = re
        var top = 0, best: Float = 0
        (block + block.prefix(m)).withUnsafeBufferPointer { x in
            for i in 0..<n {
                var a: Float = 0, b: Float = 0
                for k in 0..<m {
                    a += x[i + k] * sweepCos[k]
                    b += x[i + k] * sweepSin[k]
                }
                re[i] = a
                im[i] = b
                let p = a * a + b * b
                if p > best { best = p; top = i }
            }
        }
        guard best > 1e-9 else { previous = nil; return nil }
        // The strongest arrival is the direct sound: start counting distance there, at its phase.
        let size = best.squareRoot(), c = re[top] / size, s = im[top] / size
        let reach = Int(Double(Self.bins) * Self.bin * 2 / Self.speedOfSound * sampleRate) + 1
        var now = (re: [Float](repeating: 0, count: reach), im: [Float](repeating: 0, count: reach))
        for i in 0..<reach {
            let a = re[(top + i) % n] / size, b = im[(top + i) % n] / size
            now.re[i] = a * c + b * s
            now.im[i] = b * c - a * s
        }
        defer { previous = now }
        guard let before = previous else { return nil }
        var sums = [Double](repeating: 0, count: Self.bins), counts = sums
        for i in 0..<reach {
            let metres = Double(i) / sampleRate * Self.speedOfSound / 2
            let k = Int(metres / Self.bin)
            guard k < Self.bins else { break }
            sums[k] += Double(hypot(now.re[i] - before.re[i], now.im[i] - before.im[i]))
            counts[k] += 1
        }
        return zip(sums, counts).map { $1 > 0 ? $0 / $1 : 0 }
    }

    /// Movement where a second person would be: behind the one at the Mac.
    public static func behind(_ motion: [Double], from near: Double = 1.0, to far: Double = 2.3) -> Double {
        let bins = motion.indices.filter { Double($0) * bin >= near && Double($0) * bin < far }
        return bins.isEmpty ? 0 : bins.reduce(0) { $0 + motion[$1] } / Double(bins.count)
    }
}

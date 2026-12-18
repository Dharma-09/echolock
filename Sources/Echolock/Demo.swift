import Foundation

/// The scripted demo for `--demo`: you sit at your Mac, walk away, and it locks.
enum EcholockDemo {
    static func step(_ monitor: Monitor, at t: Double) {
        let here = 0.06 + 0.01 * sin(t * 2.3) + 0.004 * sin(t * 7.1)
        let gone = 0.009 + 0.002 * sin(t * 3.7)
        switch t {
        case ..<4:
            monitor.previewShow(.present, score: here)
        case ..<5.2:
            // Walking away: the echo changes less and less.
            let x = (t - 4) / 1.2
            monitor.previewShow(.present, score: here + (gone - here) * x * x * (3 - 2 * x))
        case ..<11:
            // Counting down from 8 seconds, shown faster than real time.
            let remaining = 8 * (1 - (t - 5.2) / 5.8)
            monitor.previewShow(.away(remaining: max(remaining, 0.1)), score: gone)
        default:
            monitor.previewShow(.locked, score: nil)
        }
    }
}

// sonar-probe: plays the ultrasonic tone and prints live readings, so you can see
// whether your Mac can tell "here" from "away" before trusting it to lock.
//
//   swift run sonar-probe            # 20 kHz
//   swift run sonar-probe 19000      # another frequency
//   swift run sonar-probe lean-in    # can it hear someone come up behind you? Needs a helper.
//
// Sit still for 10 seconds, then walk away and watch "score" fall.
import EcholockAudio
import Foundation
import SonarDSP

if CommandLine.arguments.dropFirst().first == "lean-in" {
    LeanIn.run()
    RunLoop.main.run()
}

let frequency = CommandLine.arguments.dropFirst().first.flatMap(Double.init) ?? 20_000
let engine = SonarEngine()
engine.frequency = frequency
var scorer = PresenceScorer(window: 2)
var lastPrint = Date.distantPast
let start = Date()

engine.onReading = { reading in
    scorer.add(reading)
    guard Date().timeIntervalSince(lastPrint) >= 0.5 else { return }
    lastPrint = Date()
    let tone = 20 * log10(max(reading.tone, 1e-9))
    let score = scorer.score.map { String(format: "%.5f", $0) } ?? "  …    "
    let snr = scorer.snr.map { String(format: "%5.1f", $0) } ?? "  …  "
    let bar = scorer.score.map { String(repeating: "█", count: min(40, max(0, Int((log10($0) + 4) * 10)))) } ?? ""
    print(String(format: "%6.1fs  tone %6.1f dBFS  snr %@ dB  score %@  ", Date().timeIntervalSince(start), tone, snr, score) + bar)
}

SonarEngine.requestMicrophone { allowed in
    guard allowed else {
        print("Microphone access was refused. Allow your terminal in System Settings > Privacy & Security > Microphone.")
        exit(1)
    }
    do {
        try engine.start()
        print("Playing \(Int(frequency)) Hz. Sit still, then walk away. Press Control-C to stop.\n")
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
}

signal(SIGINT) { _ in
    print("\nStopped.")
    exit(0)
}
RunLoop.main.run()

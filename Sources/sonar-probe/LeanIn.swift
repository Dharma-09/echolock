import AVFoundation
import EcholockAudio
import Foundation
import SonarDSP

/// `sonar-probe lean-in`: can this Mac hear a second person come up behind you?
/// Needs a helper. Nothing is recorded; only the numbers below are kept, until it ends.
enum LeanIn {
    private static let player = AVAudioEngine(), recorder = AVAudioEngine()

    static func run() {
        if let problem = SonarEngine().blockingProblem() { print(problem.message); exit(1) }
        SonarEngine.requestMicrophone { allowed in
            guard allowed else { print(SonarEngine.Problem.microphoneDenied.message); exit(1) }
            do { try listen() } catch { print("Audio didn't start: \(error.localizedDescription)"); exit(1) }
        }
    }

    private static let steps: [(name: String, text: String)] = [
        ("still", "Sit in front of the Mac, alone, without moving much."),
        ("working", "Alone: type, lean, reach for something, as when you work."),
        ("visitor", "Keep working. Your helper walks up behind you, looks at the screen, and walks away again."),
    ]

    private static func listen() throws {
        let input = recorder.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate >= 44_100 else {
            print(SonarEngine.Problem.sampleRateTooLow(format.sampleRate).message); exit(1)
        }
        let out = player.outputNode.outputFormat(forBus: 0).sampleRate
        let mono = AVAudioFormat(standardFormatWithSampleRate: out, channels: 1)!
        let pulse = EchoRanger.pulse(sampleRate: out)
        let buffer = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(pulse.count))!
        buffer.frameLength = buffer.frameCapacity
        for (i, x) in pulse.enumerated() { buffer.floatChannelData![0][i] = x * 0.3 }
        let node = AVAudioPlayerNode()
        player.attach(node)
        player.connect(node, to: player.mainMixerNode, format: mono)

        let queue = DispatchQueue(label: "probe")
        var ranger = EchoRanger(sampleRate: format.sampleRate)
        var pending: [Float] = []
        var current: Int?
        var heard = [[[Double]]](repeating: [], count: steps.count)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { audio, _ in
            guard let channel = audio.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(audio.frameLength)))
            queue.async {
                pending += samples
                while pending.count >= ranger.blockSize {
                    let motion = ranger.motion(in: Array(pending.prefix(ranger.blockSize)))
                    pending.removeFirst(ranger.blockSize)
                    if let current, let motion { heard[current].append(motion) }
                }
            }
        }
        recorder.mainMixerNode.outputVolume = 0
        try player.start()
        try recorder.start()
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()

        DispatchQueue.global().async {
            for (i, step) in steps.enumerated() {
                print("\n\(i + 1) of \(steps.count). \(step.text)")
                for left in stride(from: 5, to: 0, by: -1) { print("  starts in \(left)"); sleep(1) }
                print("  measuring for 20 seconds…")
                queue.sync { current = i }
                sleep(20)
                queue.sync { current = nil }
            }
            queue.sync { report(heard) }
            exit(0)
        }
    }

    private static func report(_ heard: [[[Double]]]) {
        guard heard.allSatisfy({ $0.count > 100 }) else { print("Too little sound was heard to tell."); return }
        print("\nMovement by distance (thousandths of the direct sound)\n  metres " + steps.map { "  \($0.name)" }.joined())
        for bin in 3..<EchoRanger.bins {
            let row = heard.map { part in String(format: "%8.2f", median(part.map { $0[bin] }) * 1000) }
            print(String(format: "  %5.1f ", Double(bin) * EchoRanger.bin) + row.joined(separator: " "))
        }
        // One second at a time, as the app would.
        let seconds = heard.map { part in
            stride(from: 0, to: part.count - 19, by: 20).map { i in median(part[i..<(i + 20)].map { EchoRanger.behind($0) }) }
        }
        let alone = (seconds[0] + seconds[1]).max() ?? 0
        let caught = seconds[2].filter { $0 > alone * 1.3 }.count
        print(String(format: "\nBehind you: at most %.2f alone; %d of %d seconds clearly above that with a visitor.",
                     alone * 1000, caught, seconds[2].count))
        print(caught >= 4 ? "This Mac can hear a second person come closer."
            : "This Mac can't tell a second person from your own movement.")
    }
}

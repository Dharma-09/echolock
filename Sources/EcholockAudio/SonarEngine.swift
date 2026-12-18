import AVFoundation
import CoreAudio
import Foundation
import SonarDSP

/// Plays an inaudible tone through the built-in speakers and listens to its echo
/// through the built-in microphone. Audio is analysed on the Mac and never stored.
public final class SonarEngine {
    public enum Problem: Equatable {
        case microphoneDenied
        /// Headphones, AirPods or an external speaker are the output; the tone wouldn't reach the room.
        case outputNotBuiltIn(String)
        case inputNotBuiltIn(String)
        case sampleRateTooLow(Double)
        case failed(String)

        public var message: String {
            switch self {
            case .microphoneDenied:
                return "Allow microphone access in System Settings > Privacy & Security > Microphone."
            case let .outputNotBuiltIn(name):
                return "Sound is going to \(name). Echolock needs the Mac's own speakers."
            case let .inputNotBuiltIn(name):
                return "The microphone is \(name). Echolock needs the Mac's own microphone."
            case let .sampleRateTooLow(rate):
                return "The microphone runs at \(Int(rate)) Hz, too low to hear the tone."
            case let .failed(text):
                return "Audio didn't start: \(text)"
            }
        }
    }

    /// Tone frequency in Hz. Most adults can't hear above about 17 kHz.
    public var frequency: Double = 20_000
    /// Tone level, 0...1 of full scale, before the system volume.
    public var level: Float = 0.3
    /// Called on the main queue with each 50 ms reading.
    public var onReading: ((SonarReading) -> Void)?

    public private(set) var isRunning = false

    private var player: AVAudioEngine?
    private var recorder: AVAudioEngine?
    private let tone = ToneState()
    private var pending: [Float] = []
    private let analysis = DispatchQueue(label: "echolock.analysis")
    private var startTime = Date()

    public init() {}

    // MARK: - Permission

    public static var microphoneAllowed: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    public static func requestMicrophone(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { done(ok) } }
    }

    // MARK: - Devices

    /// Why listening can't start right now, if anything.
    public func blockingProblem() -> Problem? {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied { return .microphoneDenied }
        if let out = AudioDevice.defaultDevice(input: false), !out.isBuiltIn { return .outputNotBuiltIn(out.name) }
        if let input = AudioDevice.defaultDevice(input: true), !input.isBuiltIn { return .inputNotBuiltIn(input.name) }
        return nil
    }

    // MARK: - Start and stop

    public func start() throws {
        guard !isRunning else { return }
        if let problem = blockingProblem() { throw SonarError(problem: problem) }

        let recorder = AVAudioEngine()
        let input = recorder.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate >= frequency * 2 + 1000 else {
            throw SonarError(problem: .sampleRateTooLow(format.sampleRate))
        }

        let player = AVAudioEngine()
        let outputRate = player.outputNode.outputFormat(forBus: 0).sampleRate
        let monoFormat = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: 1)!
        tone.reset(frequency: frequency, sampleRate: outputRate, level: level)
        let tone = self.tone
        let source = AVAudioSourceNode(format: monoFormat) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let data = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            tone.render(into: data, count: Int(frameCount))
            return noErr
        }
        player.attach(source)
        player.connect(source, to: player.mainMixerNode, format: monoFormat)

        let blockSize = Int(format.sampleRate * 0.05)
        let rate = format.sampleRate
        startTime = Date()
        pending.removeAll()
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self, let channel = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            self.analysis.async { self.consume(samples, blockSize: blockSize, sampleRate: rate) }
        }
        // The recorder only needs its input; keep its own output silent.
        recorder.mainMixerNode.outputVolume = 0

        do {
            try player.start()
            try recorder.start()
        } catch {
            input.removeTap(onBus: 0)
            player.stop()
            recorder.stop()
            throw SonarError(problem: .failed(error.localizedDescription))
        }
        self.player = player
        self.recorder = recorder
        tone.fadeIn()
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        // Fade out so the speaker doesn't click.
        tone.fadeOut()
        let player = self.player, recorder = self.recorder
        self.player = nil
        self.recorder = nil
        recorder?.inputNode.removeTap(onBus: 0)
        recorder?.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { player?.stop() }
    }

    private func consume(_ samples: [Float], blockSize: Int, sampleRate: Double) {
        pending += samples
        while pending.count >= blockSize {
            let block = pending[0..<blockSize]
            let f = frequency
            let reading = SonarReading(
                time: Date().timeIntervalSince(startTime),
                tone: Goertzel.amplitude(of: f, in: block, sampleRate: sampleRate),
                noise: (Goertzel.amplitude(of: f - 600, in: block, sampleRate: sampleRate)
                    + Goertzel.amplitude(of: f + 600, in: block, sampleRate: sampleRate)) / 2
            )
            pending.removeFirst(blockSize)
            DispatchQueue.main.async { self.onReading?(reading) }
        }
    }
}

public struct SonarError: Error, LocalizedError {
    public let problem: SonarEngine.Problem
    public var errorDescription: String? { problem.message }
}

/// The tone generator, shared with the real-time audio thread.
/// Fades are linear ramps over 100 ms so the tone starts and stops without a click.
final class ToneState: @unchecked Sendable {
    private var phase = 0.0
    private var step = 0.0
    private var level: Float = 0
    private var gain: Float = 0
    private var target: Float = 0
    private var rampPerSample: Float = 0

    func reset(frequency: Double, sampleRate: Double, level: Float) {
        phase = 0
        step = 2 * .pi * frequency / sampleRate
        self.level = level
        gain = 0
        target = 0
        rampPerSample = 1 / Float(sampleRate * 0.1)
    }

    func fadeIn() { target = 1 }
    func fadeOut() { target = 0 }

    func render(into out: UnsafeMutablePointer<Float>, count: Int) {
        for i in 0..<count {
            if gain < target { gain = min(target, gain + rampPerSample) } else if gain > target { gain = max(target, gain - rampPerSample) }
            out[i] = Float(sin(phase)) * level * gain
            phase += step
            if phase > 2 * .pi { phase -= 2 * .pi }
        }
    }
}

/// Just enough Core Audio to tell the Mac's own speakers and mic from headphones.
struct AudioDevice {
    let id: AudioObjectID

    static func defaultDevice(input: Bool) -> AudioDevice? {
        var address = AudioObjectPropertyAddress(
            mSelector: input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? AudioDevice(id: id) : nil
    }

    var isBuiltIn: Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBuiltIn
    }

    var name: String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else { return "another device" }
        return name.takeRetainedValue() as String
    }
}

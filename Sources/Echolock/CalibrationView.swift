import AppKit
import EcholockAudio
import SonarDSP
import SwiftUI

/// Sit for 10 seconds, walk away for 12, come back at the chime.
struct CalibrationView: View {
    @EnvironmentObject var monitor: Monitor
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable {
        case intro
        case here(remaining: Int)
        case leave(remaining: Int)
        case away(remaining: Int)
        case done(Calibration)
        case failed(String)
    }

    @State private var phase: Phase = .intro
    @State private var hereScores: [Double] = []
    @State private var awayScores: [Double] = []
    @State private var snrs: [Double] = []
    @State private var timer: Timer?

    private let hereSeconds = 10, leaveSeconds = 6, awaySeconds = 12

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color.accentColor)
                .frame(height: 56)
            Text(title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Text(detail)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 360)
            if let count = countdown {
                Text("\(count)")
                    .font(.system(size: 40, weight: .medium, design: .rounded).monospacedDigit())
            }
            Spacer()
            buttons
        }
        .padding(24)
        .onDisappear { cancel() }
    }

    // MARK: - Text

    private var symbol: String {
        switch phase {
        case .intro: return "wave.3.right"
        case .here: return "person.fill"
        case .leave, .away: return "figure.walk.departure"
        case .done: return "checkmark.circle"
        case .failed: return "exclamationmark.triangle"
        }
    }

    private var title: String {
        switch phase {
        case .intro: return "Teach Echolock your room"
        case .here: return "Sit as you normally do"
        case .leave: return "Now walk away"
        case .away: return "Stay away until the chime"
        case let .done(cal): return cal.isUsable ? "All set" : "Here and away sound too alike"
        case .failed: return "Calibration didn't work"
        }
    }

    private var detail: String {
        switch phase {
        case .intro:
            return "Echolock plays a tone too high to hear and listens to its echo. Sit for 10 seconds, then walk out of the room, or at least 3 metres away, for 12 seconds. Keep the volume at about half."
        case .here: return "Hands off the keyboard and trackpad. Small movements are fine."
        case .leave: return "Get up and go now. Leave the Mac open."
        case .away: return "Listening to the empty room."
        case let .done(cal):
            if cal.isUsable {
                return String(format: "Echolock can tell you apart from an empty room (%.1f× difference). It will lock your Mac when you leave.", cal.separation)
            }
            return String(format: "The difference was only %.1f×. Try sitting closer, raising the volume, or another tone in the ⋯ menu.", cal.separation)
        case let .failed(text): return text
        }
    }

    private var countdown: Int? {
        switch phase {
        case let .here(r), let .leave(r), let .away(r): return r
        default: return nil
        }
    }

    @ViewBuilder private var buttons: some View {
        HStack {
            switch phase {
            case .intro:
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Start") { start() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            case .here, .leave, .away:
                Spacer()
                Button("Stop") { cancel(); phase = .intro }
            case let .done(cal):
                Button("Try Again") { phase = .intro }
                Spacer()
                if cal.isUsable {
                    Button("Done") { monitor.endCalibration(cal); dismiss() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            case .failed:
                Button("Close") { dismiss() }
                Spacer()
                Button("Try Again") { phase = .intro }.buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - Flow

    private func start() {
        SonarEngine.requestMicrophone { allowed in
            guard allowed else {
                phase = .failed(SonarEngine.Problem.microphoneDenied.message)
                return
            }
            if let problem = monitor.engine.blockingProblem() {
                phase = .failed(problem.message)
                return
            }
            hereScores = []
            awayScores = []
            snrs = []
            monitor.calibrationSink = { score, snr in collect(score: score, snr: snr) }
            monitor.beginCalibration()
            guard monitor.engine.isRunning else {
                phase = .failed(monitor.engine.blockingProblem()?.message ?? "Audio didn't start.")
                monitor.endCalibration(nil)
                return
            }
            phase = .here(remaining: hereSeconds)
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in tick() }
        }
    }

    private func collect(score: Double?, snr: Double?) {
        guard let score, let snr else { return }
        switch phase {
        case let .here(r) where r <= hereSeconds - 2:  // skip the first two seconds
            hereScores.append(score)
            snrs.append(snr)
        case let .away(r) where r <= awaySeconds - 2:
            awayScores.append(score)
        default: break
        }
    }

    private func tick() {
        switch phase {
        case let .here(r):
            if r > 1 { phase = .here(remaining: r - 1); return }
            if median(snrs) < AwayDecider.Settings().minimumSNR {
                finish(.failed("Echolock can't hear its tone. Turn the volume up to about half, take off headphones, and try again."))
                return
            }
            NSSound(named: "Tink")?.play()
            phase = .leave(remaining: leaveSeconds)
        case let .leave(r):
            phase = r > 1 ? .leave(remaining: r - 1) : .away(remaining: awaySeconds)
        case let .away(r):
            if r > 1 { phase = .away(remaining: r - 1); return }
            NSSound(named: "Glass")?.play()
            if let cal = Calibration.from(present: hereScores, away: awayScores, frequency: monitor.frequency) {
                finish(.done(cal))
            } else {
                finish(.failed("Not enough sound was collected. Try again."))
            }
        default:
            cancel()
        }
    }

    private func finish(_ result: Phase) {
        timer?.invalidate()
        timer = nil
        monitor.calibrationSink = nil
        monitor.stopListening()
        if case .failed = result { monitor.endCalibration(nil) }
        phase = result
    }

    private func cancel() {
        timer?.invalidate()
        timer = nil
        if monitor.status == .calibrating { monitor.endCalibration(nil) }
    }
}

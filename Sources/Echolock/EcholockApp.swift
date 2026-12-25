import AppKit
import EcholockAudio
import SonarDSP
import SwiftUI

@main
enum Main {
    @MainActor
    static func main() {
        if let demo = Showcase.demoRequest {
            let monitor = Monitor(preview: ())
            Showcase.record(path: demo.path, dark: demo.dark, duration: 13, step: { EcholockDemo.step(monitor, at: $0) }) {
                MenuView().environmentObject(monitor)
            }
        }
        if let shot = Showcase.request {
            Showcase.run(path: shot.path, dark: shot.dark) {
                MenuView().environmentObject(Monitor(preview: ()))
            }
        }
        StudioNineUpdate.shared.start(name: "Echolock")
        EcholockApp.main()
    }
}

struct EcholockApp: App {
    @StateObject private var monitor = Monitor()

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(monitor)
        } label: {
            Image(systemName: monitor.menuSymbol)
        }
        .menuBarExtraStyle(.window)

        Window("Calibrate Echolock", id: "calibrate") {
            CalibrationView()
                .environmentObject(monitor)
                .frame(width: 440, height: 360)
        }
        .windowResizability(.contentSize)

        Window("Echolock Settings", id: "settings") {
            SettingsView()
                .environmentObject(monitor)
                .frame(minWidth: 640, minHeight: 460)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 680, height: 500)
    }
}

extension Monitor {
    var menuSymbol: String {
        switch status {
        case .off, .paused, .trusted, .video: return "wave.3.right.circle"
        case .away: return "figure.walk.departure"
        case .problem, .needsCalibration, .cannotHear: return "exclamationmark.circle"
        default: return "wave.3.right.circle.fill"
        }
    }

    var statusText: (title: String, detail: String) {
        switch status {
        case .starting: return ("Starting…", "")
        case .off: return ("Off", "Turn on to lock your Mac when you walk away.")
        case .paused:
            let until = pausedUntil.map { $0.formatted(date: .omitted, time: .shortened) } ?? ""
            return ("Paused", "Back on at \(until).")
        case .needsCalibration: return ("Calibrate to start", "Takes 30 seconds: sit for 10, then walk away.")
        case let .problem(text): return ("Can't listen", text)
        case .inUse: return ("You're using your Mac", "Echolock listens only after \(Int(idleHere)) seconds without a key press or touch.")
        case .warmingUp: return ("Listening…", "Checking whether you're still here.")
        case .present: return ("You're here", "Listening while you're not typing.")
        case .cannotHear: return ("Can't hear the tone", "Turn the volume up. Echolock won't lock until it can hear.")
        case let .away(remaining): return ("You seem to be away", "Locking in \(Int(remaining.rounded(.up))) s. Touch any key to cancel.")
        case .locked: return ("Locked", "Waiting for you to come back.")
        case .calibrating: return ("Calibrating…", "")
        case let .trusted(name): return ("In a trusted place", "It won't lock while you're on “\(name)”.")
        case .video: return ("Something is playing", "It won't lock during a video, a call or a presentation.")
        }
    }
}

struct MenuView: View {
    @EnvironmentObject var monitor: Monitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Echolock").font(.headline)
                Spacer()
                Toggle("", isOn: $monitor.enabled).toggleStyle(.switch).labelsHidden()
            }

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(monitor.statusText.title).font(.subheadline.weight(.semibold))
                    if !monitor.statusText.detail.isEmpty {
                        Text(monitor.statusText.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let score = monitor.score, let cal = monitor.calibration {
                    PresenceMeter(score: score, threshold: cal.threshold, away: cal.awayScore, present: cal.presentScore)
                }

                if monitor.status == .needsCalibration {
                    Button("Calibrate…") { showCalibration() }
                        .prominentButton()
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 14)

            Divider()

            HStack {
                if monitor.pausedUntil == nil {
                    Menu("Pause") {
                        Button("For 30 minutes") { monitor.pause(for: 1800) }
                        Button("For 1 hour") { monitor.pause(for: 3600) }
                        Button("For 4 hours") { monitor.pause(for: 4 * 3600) }
                    }
                    .fixedSize()
                } else {
                    Button("Resume") { monitor.resume() }
                }
                Button("Calibrate…") { showCalibration() }
                Spacer()
                Menu {
                    Button("Settings…") {
                        openWindow(id: "settings")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    Divider()
                    Button("Quit Echolock") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            Text("Listens only while you're not using your Mac. Sound is analysed on your Mac and never recorded or sent.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            StudioNineFooter(app: "Echolock")
        }
        .padding(14)
        .frame(width: 310)
        .glassGroup()
    }

    private func showCalibration() {
        openWindow(id: "calibrate")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Live score on a log scale, with the threshold marked.
struct PresenceMeter: View {
    let score: Double
    let threshold: Double
    let away: Double
    let present: Double

    var body: some View {
        let lo = log(max(away / 3, 1e-6)), hi = log(max(present * 3, away * 10))
        let position = { (v: Double) in min(1, max(0, (log(max(v, 1e-9)) - lo) / (hi - lo))) }
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule()
                        .fill(score >= threshold ? Color.green : Color.orange)
                        .frame(width: max(6, geo.size.width * position(score)))
                    Rectangle()
                        .fill(Color.primary.opacity(0.6))
                        .frame(width: 2)
                        .offset(x: geo.size.width * position(threshold) - 1)
                }
            }
            .frame(height: 8)
            .animation(.easeOut(duration: 0.2), value: score)
            HStack {
                Text("Away").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("Here").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel(score >= threshold ? "Echolock hears you" : "Echolock thinks you're away")
    }
}

/// "Free to use" with a link to the studio nine apps.
struct StudioNineFooter: View {
    let app: String

    var body: some View {
        HStack(spacing: 4) {
            Text("\(app) is free to use.")
                .foregroundStyle(.secondary)
            Link("Get studio nine →", destination: URL(string: "https://getstudionine.com/?ref=\(app.lowercased())")!)
                .help("More small Mac apps from studio nine")
        }
        .font(.caption)
    }
}

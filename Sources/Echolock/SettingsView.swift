import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, detection, calibration, about
    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .detection: "Detection"
        case .calibration: "Calibration"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .detection: "wave.3.right"
        case .calibration: "tuningfork"
        case .about: "info.circle"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .detection: .blue
        case .calibration: .orange
        case .about: .purple
        }
    }
}

/// The settings window, laid out like System Settings: a sidebar of panes and a grouped form.
struct SettingsView: View {
    @EnvironmentObject var monitor: Monitor
    @Environment(\.openWindow) private var openWindow
    @State private var pane: SettingsPane = .general
    @State private var search = ""

    private var panes: [SettingsPane] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return SettingsPane.allCases }
        return SettingsPane.allCases.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<SettingsPane?>(get: { pane }, set: { if let p = $0 { pane = p } })) {
                ForEach(panes) { p in
                    Label {
                        Text(p.title)
                    } icon: {
                        SettingsIcon(symbol: p.symbol, tint: p.tint)
                    }
                    .tag(p)
                }
            }
            .listStyle(.sidebar)
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            Group {
                switch pane {
                case .general: general
                case .detection: detection
                case .calibration: calibration
                case .about: about
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            .navigationTitle(pane.title)
        }
    }

    private var general: some View {
        Form {
            Section {
                Toggle("Lock when I walk away", isOn: $monitor.enabled)
                Toggle("Open at login", isOn: $monitor.launchAtLogin)
            } footer: {
                Text("Echolock plays a tone too high to hear and listens for its echo off you. It listens only while you're not using your Mac.")
                    .foregroundStyle(.secondary)
            }
            Section("Status") {
                LabeledContent(monitor.statusText.title) {
                    if monitor.pausedUntil != nil {
                        Button("Resume") { monitor.resume() }
                    } else {
                        Menu("Pause") {
                            Button("For 30 minutes") { monitor.pause(for: 1800) }
                            Button("For 1 hour") { monitor.pause(for: 3600) }
                            Button("For 4 hours") { monitor.pause(for: 4 * 3600) }
                        }
                        .fixedSize()
                    }
                }
                if !monitor.statusText.detail.isEmpty {
                    Text(monitor.statusText.detail).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var detection: some View {
        Form {
            Section {
                Picker("When you leave", selection: $monitor.leaveAction) {
                    ForEach(LeaveAction.allCases) { Text($0.title).tag($0) }
                }
                Picker("After you've been away", selection: $monitor.awayDuration) {
                    Text("5 seconds").tag(5.0)
                    Text("8 seconds").tag(8.0)
                    Text("15 seconds").tag(15.0)
                    Text("30 seconds").tag(30.0)
                }
                Picker("Listen after idle for", selection: $monitor.idleBeforeListening) {
                    Text("10 seconds").tag(10.0)
                    Text("20 seconds").tag(20.0)
                    Text("1 minute").tag(60.0)
                    Text("2 minutes").tag(120.0)
                }
            }
            Section {
                Picker("Tone", selection: $monitor.frequency) {
                    Text("18 kHz").tag(18_000.0)
                    Text("19 kHz").tag(19_000.0)
                    Text("20 kHz (default)").tag(20_000.0)
                    Text("21 kHz").tag(21_000.0)
                }
            } footer: {
                Text("Pick a lower tone if your speakers can't play 20 kHz. Calibrate again after you change it.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var calibration: some View {
        Form {
            Section {
                LabeledContent("Calibration", value: monitor.calibration == nil ? "Not calibrated" : "Calibrated")
                if let score = monitor.score, let cal = monitor.calibration {
                    PresenceMeter(score: score, threshold: cal.threshold, away: cal.awayScore, present: cal.presentScore)
                        .padding(.vertical, 4)
                }
                LabeledContent("Calibrate again") {
                    Button("Calibrate…") {
                        openWindow(id: "calibrate")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
            } footer: {
                Text("Takes 30 seconds: sit for 10, then walk away. Calibrate again if you move your Mac or change the tone.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var about: some View {
        Form {
            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sound is analysed on your Mac and never recorded or sent. Echolock is free and open source, from studio nine.")
                        .foregroundStyle(.secondary)
                    Link("Get studio nine: more small Mac apps →", destination: URL(string: "https://getstudionine.com/?ref=echolock")!)
                }
            }
        }
    }
}

/// A small coloured rounded square with a white symbol, as in System Settings.
struct SettingsIcon: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

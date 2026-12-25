import AppKit
import CoreLocation
import CoreWLAN

/// The name of the Wi-Fi network the Mac is on. macOS tells it only to apps with Location
/// permission. Echolock reads the name and nothing else: never where the Mac is.
final class WiFi: NSObject, CLLocationManagerDelegate, CWEventDelegate {
    enum Permission { case unknown, allowed, denied }

    /// Runs on the main queue when the network or the permission changes.
    var onChange: () -> Void = {}

    private let location = CLLocationManager()
    private let client = CWWiFiClient.shared()
    private var watching = false

    override init() {
        super.init()
        location.delegate = self
    }

    var permission: Permission {
        switch location.authorizationStatus {
        case .notDetermined: return .unknown
        case .authorizedAlways, .authorized: return .allowed
        default: return .denied
        }
    }

    var network: String? {
        guard permission == .allowed else { return nil }
        return client.interface()?.ssid()
    }

    /// macOS says when the network changes, so nothing polls.
    func watch(_ on: Bool) {
        guard on != watching else { return }
        watching = on
        client.delegate = on ? self : nil
        if on {
            try? client.startMonitoringEvent(with: .ssidDidChange)
            try? client.startMonitoringEvent(with: .linkDidChange)
            try? client.startMonitoringEvent(with: .powerDidChange)
        } else {
            try? client.stopMonitoringAllEvents()
        }
    }

    func askForPermission() {
        switch permission {
        case .unknown:
            NSApp.activate(ignoringOtherApps: true)
            location.requestWhenInUseAuthorization()
        case .denied:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
        case .allowed:
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { changed() }
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { changed() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { changed() }
    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { changed() }

    private func changed() {
        DispatchQueue.main.async { [weak self] in self?.onChange() }
    }
}

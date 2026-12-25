import Foundation

/// Trusted places: no locking on the Wi-Fi networks the user trusts, stricter everywhere else.
public struct TrustedPlaces: Codable, Equatable, Sendable {
    public var enabled: Bool
    public private(set) var networks: [String]
    /// Listen sooner and lock sooner away from the trusted networks.
    public var stricterElsewhere: Bool

    public static let strictAwayDuration = 5.0
    public static let strictIdle = 10.0

    public init(enabled: Bool = false, networks: [String] = [], stricterElsewhere: Bool = true) {
        self.enabled = enabled
        self.networks = networks
        self.stricterElsewhere = stricterElsewhere
    }

    public enum Place: Equatable, Sendable {
        /// The feature is off, or has no networks yet: the usual rules.
        case usual
        /// On a trusted network: never lock.
        case trusted(String)
        /// Anywhere else, and also when the network's name can't be read.
        case elsewhere
    }

    public func place(network: String?) -> Place {
        guard enabled, !networks.isEmpty else { return .usual }
        if let network, networks.contains(network) { return .trusted(network) }
        return .elsewhere
    }

    public mutating func trust(_ network: String) {
        guard !network.isEmpty, !networks.contains(network) else { return }
        networks.append(network)
    }

    public mutating func forget(_ network: String) { networks.removeAll { $0 == network } }

    /// The user's own timing, tightened away from trusted places. Never looser than the user chose.
    public func settings(_ usual: AwayDecider.Settings, at place: Place) -> AwayDecider.Settings {
        guard place == .elsewhere, stricterElsewhere else { return usual }
        var s = usual
        s.awayDuration = min(s.awayDuration, Self.strictAwayDuration)
        s.idleBeforeListening = min(s.idleBeforeListening, Self.strictIdle)
        return s
    }

    public static func decode(_ data: Data?) -> TrustedPlaces {
        guard let data, let places = try? JSONDecoder().decode(TrustedPlaces.self, from: data) else { return TrustedPlaces() }
        return places
    }
}

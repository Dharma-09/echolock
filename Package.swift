// swift-tools-version:5.9
import PackageDescription

// SonarDSP is plain Swift (tone detection, presence scoring, lock decisions), so it
// builds and tests anywhere. The audio engine, app and probe are macOS only.
var targets: [Target] = [
    .target(name: "SonarDSP", path: "Sources/SonarDSP"),
    .testTarget(name: "SonarDSPTests", dependencies: ["SonarDSP"], path: "Tests/SonarDSPTests"),
]

var products: [Product] = [
    .library(name: "SonarDSP", targets: ["SonarDSP"]),
]

#if os(macOS)
targets += [
    .target(
        name: "EcholockAudio",
        dependencies: ["SonarDSP"],
        path: "Sources/EcholockAudio",
        linkerSettings: [.linkedFramework("AVFoundation"), .linkedFramework("CoreAudio")]
    ),
    .executableTarget(
        name: "Echolock",
        dependencies: ["SonarDSP", "EcholockAudio"],
        path: "Sources/Echolock",
        linkerSettings: [.linkedFramework("AppKit"), .linkedFramework("ServiceManagement"),
                         .linkedFramework("CoreWLAN"), .linkedFramework("CoreLocation"), .linkedFramework("IOKit")]
    ),
    .executableTarget(
        name: "sonar-probe",
        dependencies: ["SonarDSP", "EcholockAudio"],
        path: "Sources/sonar-probe"
    ),
]
products += [
    .executable(name: "Echolock", targets: ["Echolock"]),
    .executable(name: "sonar-probe", targets: ["sonar-probe"]),
]
#endif

let package = Package(
    name: "Echolock",
    platforms: [.macOS(.v13)],
    products: products,
    targets: targets
)

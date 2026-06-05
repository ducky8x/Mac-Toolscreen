// swift-tools-version: 6.0
#if canImport(PackageDescription)
import PackageDescription

let package = Package(
    name: "MTS",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MTS", targets: ["MTS"])
    ],
    targets: [
        .executableTarget(
            name: "MTS",
            path: "Sources/MTS"
        )
    ]
)
#else
import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let process = Process()
process.currentDirectoryURL = URL(fileURLWithPath: root)
process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
process.arguments = ["run", "MTS"] + Array(CommandLine.arguments.dropFirst())

do {
    try process.run()
    process.waitUntilExit()
    exit(process.terminationStatus)
} catch {
    fputs("Could not launch MTS: \(error.localizedDescription)\n", stderr)
    exit(1)
}
#endif

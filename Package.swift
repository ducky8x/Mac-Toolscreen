// swift-tools-version: 6.0
#if canImport(PackageDescription)
import PackageDescription

let package = Package(
    name: "BetterPiechart",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "BetterPiechart", targets: ["BetterPiechart"])
    ],
    targets: [
        .executableTarget(
            name: "BetterPiechart",
            path: "Sources/BetterPiechart"
        )
    ]
)
#else
import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let process = Process()
process.currentDirectoryURL = URL(fileURLWithPath: root)
process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
process.arguments = ["run", "BetterPiechart"] + Array(CommandLine.arguments.dropFirst())

do {
    try process.run()
    process.waitUntilExit()
    exit(process.terminationStatus)
} catch {
    fputs("Could not launch Better Piechart: \(error.localizedDescription)\n", stderr)
    exit(1)
}
#endif

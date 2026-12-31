// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "swift-localization",
    // Only for the generator on a Mac. With a lower target the 6.4 toolchain links the
    // back-deployment library of concurrency into it, and does so twice when a consumer
    // cross-compiles with `--static-swift-stdlib`, as an Android build does: the host
    // tool then fails to link with duplicate symbols.
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SwiftLocalization", targets: ["SwiftLocalization"]),
        .library(name: "SwiftLocalizationDiscovery", targets: ["SwiftLocalizationDiscovery"]),
        // `String(localized:)` where Foundation does not have it.
        .library(name: "SwiftLocalizationStrings", targets: ["SwiftLocalizationStrings"]),
        .plugin(name: "SwiftLocalizationPlugin", targets: ["SwiftLocalizationPlugin"]),
    ],
    targets: [
        // Portable runtime: no Foundation, no JavaScriptKit.
        .target(name: "SwiftLocalization"),

        // Finds the tables of the modules of a program in its binary. Separate
        // from the runtime because reading a section needs C and an object
        // format that has sections; the runtime stays standard library only.
        .target(name: "CSwiftLocalizationSections"),
        .target(
            name: "SwiftLocalizationDiscovery",
            dependencies: ["SwiftLocalization", "CSwiftLocalizationSections"]
        ),

        // `String(localized:)` for code without a view, and the languages of
        // the process it is answered in. Separate from the runtime because
        // it finds the tables in the binary and keeps state behind a lock.
        .target(
            name: "SwiftLocalizationStrings",
            dependencies: ["SwiftLocalization", "SwiftLocalizationDiscovery"]
        ),

        // `.xcstrings` catalog frontend. Host-side only; not part of the runtime product.
        .target(name: "SwiftLocalizationXCStrings", dependencies: ["SwiftLocalization"]),

        // Deterministic Swift emitter for the neutral catalog model,
        // and the generator's command logic, kept out of the executable so
        // that it can be unit tested.
        .target(
            name: "SwiftLocalizationGeneratorCore",
            dependencies: ["SwiftLocalization", "SwiftLocalizationXCStrings"]
        ),

        .executableTarget(
            name: "SwiftLocalizationGenerator",
            dependencies: ["SwiftLocalizationGeneratorCore"]
        ),
        .plugin(
            name: "SwiftLocalizationPlugin",
            capability: .buildTool(),
            dependencies: ["SwiftLocalizationGenerator"]
        ),

        .testTarget(name: "SwiftLocalizationTests", dependencies: ["SwiftLocalization"]),
        .testTarget(
            name: "SwiftLocalizationDiscoveryTests",
            dependencies: ["SwiftLocalization", "SwiftLocalizationDiscovery"]
        ),
        .testTarget(
            name: "SwiftLocalizationStringsTests",
            dependencies: ["SwiftLocalization", "SwiftLocalizationStrings"]
        ),
        .testTarget(
            name: "SwiftLocalizationXCStringsTests",
            dependencies: ["SwiftLocalization", "SwiftLocalizationXCStrings", "SwiftLocalizationGeneratorCore"]
        ),
        // Runs the real generator executable and builds the fixture package in
        // Tests/Fixtures with the real plugin. No target of this package applies
        // the plugin itself: that would make every build, including a
        // cross-compiled `--target SwiftLocalization`, build the host generator.
        .testTarget(
            name: "SwiftLocalizationIntegrationTests",
            dependencies: ["SwiftLocalizationGenerator"]
        ),
    ]
)

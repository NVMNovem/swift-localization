import Feature
import SwiftLocalization
import SwiftLocalizationDiscovery

// Both accessors exist only if the plugin generated both catalogs.
// `Localizable.xcstrings` is Tests/Fixtures/Localizable.xcstrings, which the
// integration test copies next to this file.
let fooBar = LocalizationResolver(catalog: .fooBar)
let localizable = LocalizationResolver(catalog: .localizable)

let count = 3
let files = 1
var lines: [String] = [
    fooBar.string(for: "greeting", locale: "en"),
    "\(LocalizationCatalog.localizable.entries.count) keys",
    localizable.string(for: "cart.title", locale: "nl-BE"),
    localizable.string(for: "\(count) items", locale: "pl"),
    localizable.string(for: "\(files) files in \(count) folders", locale: "en"),
]

// The tables of this module, by the names of their files.
let own = LocalizationTables.module
lines.append("\(own.moduleName): \(own.tableNames.joined(separator: ", "))")
lines.append(own.catalog(forTable: "Foo-Bar") == LocalizationCatalog.fooBar ? "same catalog" : "another catalog")
lines.append(own.catalog(forTable: "Missing") == nil ? "no such table" : "unexpected table")

// The modules of the program, found in its binary: nothing registered them.
let registry = LocalizationTableRegistry.discovered
lines.append(registry.moduleNames.joined(separator: ", "))
if let feature = registry.tables(forModule: "Feature") {
    lines.append(feature.tableNames.joined(separator: ", ") == featureTableNames().joined(separator: ", ")
        ? feature.tableNames.joined(separator: ", ") : "tables differ")
    // `Localizable` of Feature, not of this module.
    lines.append(feature.catalog().map { LocalizationResolver(catalog: $0).string(for: "greeting", locale: "en") } ?? "-")
    lines.append(feature.catalog(forTable: "Feature Flags").map { LocalizationResolver(catalog: $0).string(for: "flag", locale: "nl") } ?? "-")
}
print(lines.joined(separator: "\n"))

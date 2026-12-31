import SwiftLocalization
import SwiftLocalizationDiscovery
import Testing

// No target of this package applies the plugin, so this test target writes
// the record of a module by hand, exactly as `SwiftTablesEmitter` does. What
// the plugin generates is covered by the integration tests, which build and
// run the fixture package.

private let tables = LocalizationTables(moduleName: "DiscoveryTests", tableNames: ["Localizable"]) { name in
    name == "Localizable"
        ? LocalizationCatalog(sourceLanguage: "en", entries: [
            "greeting": .init(localizations: ["nl": .init(variation: .string("Hallo"))]),
        ])
        : nil
}

#if objectFormat(MachO) || objectFormat(ELF)
#if objectFormat(MachO)
@section("__DATA,__swloc_tables")
#else
@section("swloc_tables")
#endif
@used
private let localizationTablesRecord: LocalizationTableRegistry.Record = { registry in
    registry.assumingMemoryBound(to: LocalizationTableRegistry.self).pointee.register(tables)
}

@Suite struct DiscoveryTests {
    @Test func theSectionNamesAreThoseOfTheRuntime() {
        #expect(LocalizationTableRegistry.machOSegmentName + "," + LocalizationTableRegistry.machOSectionName
            == "__DATA,__swloc_tables")
        #expect(LocalizationTableRegistry.elfSectionName == "swloc_tables")
    }

    @Test func findsTheRecordOfThisModuleInTheBinary() throws {
        let registry = LocalizationTableRegistry.discovered
        #expect(registry.moduleNames == ["DiscoveryTests"])
        let catalog = try #require(registry.tables(forModule: "DiscoveryTests")?.catalog())
        #expect(LocalizationResolver(catalog: catalog).string(for: "greeting", locale: "nl-BE") == "Hallo")

        var other = LocalizationTableRegistry()
        #expect(other.registerDiscoveredTables() == 1)
        #expect(other.moduleNames == ["DiscoveryTests"])
    }
}
#endif

import Testing
import SwiftLocalization

private final class Counter: @unchecked Sendable {
    var builds: [String] = []
}

@Suite struct LocalizationTablesTests {
    private func catalog(_ value: String) -> LocalizationCatalog {
        LocalizationCatalog(sourceLanguage: "en", entries: [
            "key": .init(localizations: ["en": .init(variation: .string(value))]),
        ])
    }

    private func tables(_ moduleName: String, counter: Counter = Counter()) -> LocalizationTables {
        LocalizationTables(moduleName: moduleName, tableNames: ["Localizable", "Settings"]) { name in
            counter.builds.append(name)
            return switch name {
            case "Localizable": catalog("\(moduleName) default")
            case "Settings": catalog("\(moduleName) settings")
            default: nil
            }
        }
    }

    @Test func findsACatalogByTableName() {
        let counter = Counter()
        let tables = tables("App", counter: counter)
        #expect(tables.moduleName == "App")
        #expect(tables.tableNames == ["Localizable", "Settings"])
        // Nothing is built until a table is asked for, and only that one.
        #expect(counter.builds.isEmpty)
        #expect(tables.catalog(forTable: "Settings") == catalog("App settings"))
        #expect(counter.builds == ["Settings"])
        #expect(tables.catalog() == catalog("App default"))
        #expect(tables.catalog(forTable: "Missing") == nil)
        // Table names are file names: they are matched exactly.
        #expect(tables.catalog(forTable: "settings") == nil)
    }

    @Test func registryKeepsTablesByModule() {
        var registry = LocalizationTableRegistry()
        #expect(registry.moduleNames.isEmpty)
        #expect(registry.tables(forModule: "App") == nil)
        registry.register(tables("Feature"))
        registry.register(tables("App"))
        #expect(registry.moduleNames == ["App", "Feature"])
        #expect(registry.tables(forModule: "Feature")?.catalog() == catalog("Feature default"))
        #expect(registry.tables(forModule: "feature") == nil)
    }

    @Test func registersRecordsAsTheGeneratedCodeWritesThem() {
        let first: LocalizationTableRegistry.Record = { registry in
            registry.assumingMemoryBound(to: LocalizationTableRegistry.self).pointee.register(
                LocalizationTables(moduleName: "First", tableNames: []) { _ in nil }
            )
        }
        let second: LocalizationTableRegistry.Record = { registry in
            registry.assumingMemoryBound(to: LocalizationTableRegistry.self).pointee.register(
                LocalizationTables(moduleName: "Second", tableNames: []) { _ in nil }
            )
        }
        var registry = LocalizationTableRegistry()
        registry.register(record: first)
        #expect(registry.moduleNames == ["First"])

        // A section as a linker lays it out: pointers, here with an empty
        // entry between them and three bytes that are not a whole record.
        let words: [UInt] = [unsafeBitCast(first, to: UInt.self), 0, unsafeBitCast(second, to: UInt.self), 0]
        registry = LocalizationTableRegistry()
        words.withUnsafeBytes { bytes in
            registry.register(records: bytes.baseAddress!, byteCount: 3 * MemoryLayout<UInt>.stride + 3)
        }
        #expect(registry.moduleNames == ["First", "Second"])

        registry = LocalizationTableRegistry()
        words.withUnsafeBytes { registry.register(records: $0.baseAddress!, byteCount: 0) }
        #expect(registry.moduleNames.isEmpty)
    }
}

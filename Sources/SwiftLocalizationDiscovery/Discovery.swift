import CSwiftLocalizationSections
import SwiftLocalization

extension LocalizationTableRegistry {
    /// The tables of every module that was built with
    /// `SwiftLocalizationPlugin` and that left a record in the binary, found
    /// without the application registering anything.
    ///
    /// The binary is walked once, when this is first read.
    ///
    /// - Mach-O: every image that is loaded at that moment.
    /// - ELF (Linux, Android): the image this target is linked into. An
    ///   application that is one shared library or one executable, which is
    ///   what SwiftPM builds from statically linked packages, has all of its
    ///   modules there.
    /// - WebAssembly, Windows: empty. Register the tables in code with
    ///   ``LocalizationTableRegistry/register(_:)``.
    public static let discovered: LocalizationTableRegistry = {
        var registry = LocalizationTableRegistry()
        registry.registerDiscoveredTables()
        return registry
    }()

    /// Adds the tables ``discovered`` would find to this registry. Returns
    /// the number of sections that were read.
    @discardableResult
    public mutating func registerDiscoveredTables() -> Int {
        withUnsafeMutablePointer(to: &self) { registry in
            Int(swloc_enumerate_table_sections(registry) { context, start, byteCount in
                guard let context, let start else { return }
                context.assumingMemoryBound(to: LocalizationTableRegistry.self).pointee
                    .register(records: start, byteCount: byteCount)
            })
        }
    }
}

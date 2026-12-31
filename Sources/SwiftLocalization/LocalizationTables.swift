/// The catalogs of one module, by table name.
///
/// A table is what Apple's APIs call `tableName`: the name of a catalog file
/// without its extension, with `Localizable` as the default. A UI framework
/// uses this to find the catalog for `Text("Hello", tableName: "Settings")`
/// in the module the text belongs to.
///
/// `SwiftLocalizationPlugin` generates one value per target,
/// `LocalizationTables.module`. A table is only built when it is first asked
/// for, so a module with many catalogs pays for the ones it shows.
public struct LocalizationTables: Sendable {
    /// The table that is used when none is named.
    public static let defaultTableName = "Localizable"

    /// The name of the Swift module the tables belong to.
    public let moduleName: String
    /// The names of the tables, in a stable order.
    public let tableNames: [String]
    /// The languages the module is written in: every language one of its
    /// tables has, ordered by identifier. Empty when whoever made the value
    /// did not say; the generated `module` always does.
    public let languages: [LocaleIdentifier]
    // A closure and not a dictionary of catalogs, so that asking for one
    // table does not build the others.
    private let load: @Sendable (String) -> LocalizationCatalog?

    /// - Parameter catalog: Returns the catalog of a table, or `nil` when the
    ///   module has no table of that name. It is called every time a table is
    ///   asked for and is expected to answer from storage that is built once,
    ///   as a `static let` is.
    public init(
        moduleName: String,
        tableNames: [String],
        languages: [LocaleIdentifier] = [],
        catalog: @escaping @Sendable (String) -> LocalizationCatalog?
    ) {
        self.moduleName = moduleName
        self.tableNames = tableNames
        self.languages = languages
        self.load = catalog
    }

    /// The catalog of the table `name`, or `nil` when the module has none.
    public func catalog(forTable name: String = LocalizationTables.defaultTableName) -> LocalizationCatalog? {
        load(name)
    }

    /// The languages of the module to show to a user who prefers
    /// `preferences`, most wanted first: what Apple's platforms call the
    /// preferred localizations of a bundle.
    ///
    /// The first preference the module has a language for decides. The result
    /// is that language and, after it, the less specific ones the module also
    /// has: for a user who prefers `nl-BE`, then `fr`, a module written in
    /// `en`, `fr`, `nl` and `nl-BE` answers `nl-BE`, `nl`. A table is shown in
    /// the first of them it has, see ``LocalizationCatalog/language(for:)``.
    ///
    /// Empty when no preference matches, and then a table is shown in its
    /// source language. When ``languages`` is empty the module's languages
    /// are not known and the preferences are returned as they are.
    public func preferredLanguages(for preferences: [LocaleIdentifier]) -> [LocaleIdentifier] {
        guard !languages.isEmpty else { return preferences }
        for preference in preferences {
            let matches = preference.fallbackChain.filter { languages.contains($0) }
            if !matches.isEmpty { return matches }
        }
        return []
    }
}

/// The tables of the modules of a program, by module name.
///
/// A program can fill a registry itself with ``register(_:)``. Where the
/// object format allows it, the code the plugin generates also leaves a
/// record of every module in a section of the binary, so that a framework
/// can find the tables without the application registering anything; see
/// ``register(records:byteCount:)``.
public struct LocalizationTableRegistry: Sendable {
    /// What the generated code leaves in the binary for a module: a function
    /// that registers the module's tables with the registry it is handed.
    ///
    /// It is a C function pointer because that is a link-time constant, which
    /// a section entry has to be, and because its size is the same wherever a
    /// pointer's is.
    public typealias Record = @convention(c) (_ registry: UnsafeMutableRawPointer) -> Void

    /// The Mach-O segment and section the records of a binary are in.
    public static let machOSegmentName = "__DATA"
    public static let machOSectionName = "__swloc_tables"
    /// The ELF section the records of a binary are in. The linker defines
    /// `__start_swloc_tables` and `__stop_swloc_tables` around it.
    public static let elfSectionName = "swloc_tables"

    private var modules: [String: LocalizationTables] = [:]

    public init() {}

    /// Adds the tables of a module. A module that is registered again
    /// replaces the earlier registration.
    public mutating func register(_ tables: LocalizationTables) {
        modules[tables.moduleName] = tables
    }

    /// The tables of the module `moduleName`, if it registered any.
    public func tables(forModule moduleName: String) -> LocalizationTables? {
        modules[moduleName]
    }

    /// The names of the registered modules, ordered by their UTF-8 bytes.
    public var moduleNames: [String] {
        modules.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    /// Runs one record, which registers the tables of its module here.
    public mutating func register(record: Record) {
        withUnsafeMutablePointer(to: &self) { record(UnsafeMutableRawPointer($0)) }
    }

    /// Runs the records in the contents of a section.
    ///
    /// - Parameters:
    ///   - start: The first byte of the section named by
    ///     ``machOSectionName`` or ``elfSectionName`` in a loaded image.
    ///   - byteCount: The size of the section. A multiple of the size of a
    ///     pointer; bytes after the last whole record are ignored.
    ///
    /// The caller must pass a section that only holds records written by the
    /// generated code. Empty entries, which a linker may leave as padding,
    /// are skipped.
    public mutating func register(records start: UnsafeRawPointer, byteCount: Int) {
        let stride = MemoryLayout<UInt>.stride
        var offset = 0
        while offset + stride <= byteCount {
            let word = start.loadUnaligned(fromByteOffset: offset, as: UInt.self)
            offset += stride
            guard word != 0 else { continue }
            register(record: unsafeBitCast(word, to: Record.self))
        }
    }
}

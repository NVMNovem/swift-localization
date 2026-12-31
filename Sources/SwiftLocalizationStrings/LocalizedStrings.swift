import SwiftLocalization
import SwiftLocalizationDiscovery
#if canImport(Darwin)
import Darwin
#else
import Synchronization
#endif

/// The module a localized string belongs to: what `bundle:` names.
///
/// `String(localized: "Order", bundle: .module)` means the module the line is
/// written in, as `Bundle.module` does on Apple's platforms. The initialiser
/// reads the module from the `#fileID` of the call, so nothing is generated
/// for it.
public struct LocalizationModule: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case main, module }
    let kind: Kind

    /// The module of the program: see ``LocalizedStrings/mainModuleName``.
    public static let main = LocalizationModule(kind: .main)
    /// The module of the file this is written in.
    public static let module = LocalizationModule(kind: .module)

    /// The module a file belongs to, from its `#fileID`, which is
    /// `Module/File.swift`.
    public static func name(ofFileID fileID: StaticString) -> String? {
        fileID.withUTF8Buffer { bytes in
            guard let slash = bytes.firstIndex(of: UInt8(ascii: "/")) else { return nil }
            return String(decoding: bytes[..<slash], as: UTF8.self)
        }
    }
}

/// Localized strings for code that has no view to ask: the state behind
/// `String(localized:)`, for the whole process.
///
/// On Apple's platforms Foundation knows the languages of the user. Elsewhere
/// something has to say them: a UI framework sets ``languages`` when it
/// starts and when the user changes language, and a program without one sets
/// them itself. Until then a string is in the source language of its catalog.
///
/// Everything here may be used from any thread.
public enum LocalizedStrings {
    private struct Table: Hashable {
        var module: String
        var name: String
    }

    private struct Lookup {
        var resolver: LocalizationResolver
        var language: LocaleIdentifier
    }

    private struct State {
        var languages: [LocaleIdentifier] = []
        var mainModuleName: String?
        var numberFormatter: (@Sendable (String, LocaleIdentifier) -> String)?
        // `nil` until a string is asked for, and then what the binary holds.
        var registry: LocalizationTableRegistry?
        // Found for the languages above, and forgotten when they change.
        var preferred: [String: [LocaleIdentifier]] = [:]
        var lookups: [Table: Lookup?] = [:]

        mutating func forget() {
            preferred.removeAll()
            lookups.removeAll()
        }
    }

    #if canImport(Darwin)
    // `Mutex` needs macOS 15, and on Apple's platforms this is only here for
    // the tests of this package.
    private final class Lock: @unchecked Sendable {
        private let lock: UnsafeMutablePointer<os_unfair_lock>
        private var state = State()

        init() {
            lock = .allocate(capacity: 1)
            lock.initialize(to: os_unfair_lock())
        }

        func withLock<Result>(_ body: (inout State) -> Result) -> Result {
            os_unfair_lock_lock(lock)
            defer { os_unfair_lock_unlock(lock) }
            return body(&state)
        }
    }

    private static let state = Lock()
    #else
    private static let state = Mutex(State())
    #endif

    /// The languages of the user, most wanted first. Empty until something
    /// sets them, and then a string is in the source language of its catalog.
    public static var languages: [LocaleIdentifier] {
        get { state.withLock { $0.languages } }
        set {
            state.withLock {
                guard $0.languages != newValue else { return }
                $0.languages = newValue
                $0.forget()
            }
        }
    }

    /// The module whose tables a string without `bundle:` comes from, as
    /// `Bundle.main` is on Apple's platforms: the module of the application.
    /// While it is `nil`, such a string comes from the module that asks.
    public static var mainModuleName: String? {
        get { state.withLock { $0.mainModuleName } }
        set { state.withLock { $0.mainModuleName = newValue } }
    }

    /// Sets how the numbers in a string are written. Without one they are
    /// written as Swift writes them, with a point and without grouping.
    public static func setNumberFormatter(_ formatter: some LocalizedNumberFormatter) {
        state.withLock {
            $0.numberFormatter = { formatter.string(fromDecimal: $0, locale: $1) }
            $0.forget()
        }
    }

    /// The tables strings are looked up in. They are read from the binary the
    /// first time a string is asked for; set this to use other ones.
    public static var registry: LocalizationTableRegistry {
        get { state.withLock { $0.registry } ?? .discovered }
        set {
            state.withLock {
                $0.registry = newValue
                $0.forget()
            }
        }
    }

    /// The string for `resource` in the table `table` of `module`.
    ///
    /// One language is chosen for the module, as on Apple's platforms: the
    /// first of ``languages`` the module has, where `nl-BE` also finds `nl`.
    /// A key without a string in that language, and a key or table that does
    /// not exist, give the default value of the resource with its values
    /// filled in.
    ///
    /// - Parameters:
    ///   - table: The name of the catalog. `Localizable` when `nil`.
    ///   - module: `.module` for the module of `fileID`. ``mainModuleName``
    ///     when `nil` or `.main`, and the module of `fileID` while that is
    ///     not set.
    ///   - fileID: The `#fileID` of the code that asks.
    public static func string(
        for resource: LocalizedResource, table: String? = nil, module: LocalizationModule? = nil,
        fileID: StaticString = #fileID
    ) -> String {
        let tableName = table ?? LocalizationTables.defaultTableName
        let found: (lookup: Lookup?, locale: LocaleIdentifier?) = state.withLock { state in
            let caller = module?.kind == .module ? nil : state.mainModuleName
            guard let moduleName = caller ?? LocalizationModule.name(ofFileID: fileID) else {
                return (nil, state.languages.first)
            }
            let key = Table(module: moduleName, name: tableName)
            if let known = state.lookups[key] { return (known, state.languages.first) }
            if state.registry == nil { state.registry = .discovered }
            var lookup: Lookup?
            if let tables = state.registry?.tables(forModule: moduleName),
               let catalog = tables.catalog(forTable: tableName) {
                let chosen: [LocaleIdentifier]
                if let known = state.preferred[moduleName] {
                    chosen = known
                } else {
                    chosen = tables.preferredLanguages(for: state.languages)
                    state.preferred[moduleName] = chosen
                }
                var resolver = LocalizationResolver(catalog: catalog)
                if let formatter = state.numberFormatter {
                    resolver.setNumberFormatter(ClosureNumberFormatter(format: formatter))
                }
                lookup = Lookup(resolver: resolver, language: catalog.language(for: chosen))
            }
            state.lookups[key] = lookup
            return (lookup, state.languages.first)
        }
        // Resolved outside the lock: only the finding of a table is shared.
        if let lookup = found.lookup {
            return lookup.resolver.string(for: resource, language: lookup.language, locale: found.locale ?? lookup.language)
        }
        var plain = LocalizationResolver(catalog: LocalizationCatalog(sourceLanguage: "en", entries: [:]))
        if let formatter = state.withLock({ $0.numberFormatter }) {
            plain.setNumberFormatter(ClosureNumberFormatter(format: formatter))
        }
        return plain.string(for: resource, language: "en", locale: found.locale ?? "en")
    }
}

private struct ClosureNumberFormatter: LocalizedNumberFormatter {
    let format: @Sendable (String, LocaleIdentifier) -> String

    func string(fromDecimal decimal: String, locale: LocaleIdentifier) -> String {
        format(decimal, locale)
    }
}

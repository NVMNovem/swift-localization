import SwiftLocalization

// Foundation's `String(localized:)` for the platforms whose Foundation does
// not have it: Linux, Android, Windows and WebAssembly. On Apple's platforms
// this file is empty and the same line is Foundation's, with a `Bundle`
// where this has a ``LocalizationModule``:
//
//     String(localized: "Order")
//     String(localized: "\(count) pieces", table: "Stock", bundle: .module, comment: "…")
//
// The declarations are extensions of `Swift.String` in this module, not of
// Foundation's. Should Foundation get the API on those platforms, a file
// that imports both sees two initialisers and this file has to step aside.
#if !canImport(Darwin)
extension String {
    /// A string literal or interpolation that keeps its key and its values:
    /// `"\(count) pieces"` is the key `%lld pieces` and the value `count`.
    public typealias LocalizationValue = SwiftLocalization.LocalizationValue

    /// The localized string for a key, from the String Catalogs compiled into
    /// the program. See ``LocalizedStrings/string(for:table:module:fileID:)``
    /// for the language and for what a missing string gives.
    ///
    /// - Parameters:
    ///   - keyAndValue: The key, which is also the text when nothing is found.
    ///   - table: The name of the catalog, without `.xcstrings`. `Localizable`
    ///     when `nil`.
    ///   - bundle: `.module` for the catalogs of the module this is written
    ///     in. The module of the application when `nil`.
    ///   - comment: For the translator. Not used at run time.
    ///   - fileID: Leave it out. It says in which module the call is written.
    public init(
        localized keyAndValue: String.LocalizationValue, table: String? = nil,
        bundle: LocalizationModule? = nil, comment: StaticString? = nil, fileID: StaticString = #fileID
    ) {
        self = LocalizedStrings.string(for: LocalizedResource(keyAndValue), table: table, module: bundle, fileID: fileID)
    }

    /// The localized string for `key`, and `defaultValue` when nothing is
    /// found.
    public init(
        localized key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil,
        bundle: LocalizationModule? = nil, comment: StaticString? = nil, fileID: StaticString = #fileID
    ) {
        let key = key.withUTF8Buffer { String(decoding: $0, as: UTF8.self) }
        self = LocalizedStrings.string(
            for: LocalizedResource(key, defaultValue: defaultValue), table: table, module: bundle, fileID: fileID
        )
    }
}
#endif

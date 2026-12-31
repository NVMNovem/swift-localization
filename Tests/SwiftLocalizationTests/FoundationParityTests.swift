#if canImport(Darwin)
import Foundation
import SwiftLocalization
import Testing

/// Compares the keys `LocalizedResource` builds from an interpolation with
/// the keys Foundation builds from the same literal. Only Apple's Foundation
/// is the reference, so the suite exists on Darwin only.
@Suite struct FoundationParityTests {
    /// The same literal, once as ours and once as Foundation's.
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    struct Pair: CustomTestStringConvertible, Sendable {
        var name: String
        var ours: String
        var foundation: String
        var testDescription: String { name }

        init(_ name: String, _ ours: LocalizedResource, _ foundation: LocalizedStringResource) {
            self.name = name
            self.ours = ours.key
            self.foundation = foundation.key
        }
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    static var pairs: [Pair] {
        let int = 3, int32: Int32 = 3, int64: Int64 = 3, int16: Int16 = 3, int8: Int8 = 3
        let uint: UInt = 3, uint32: UInt32 = 3, uint64: UInt64 = 3, uint16: UInt16 = 3, uint8: UInt8 = 3
        let double = 0.5, float: Float = 0.5, string = "Ada"
        return [
            Pair("literal", "Hello", "Hello"),
            Pair("literal with %", "100% done", "100% done"),
            Pair("Int", "\(int) pieces", "\(int) pieces"),
            Pair("Int64", "\(int64) pieces", "\(int64) pieces"),
            Pair("Int32", "\(int32) pieces", "\(int32) pieces"),
            Pair("Int16", "\(int16) pieces", "\(int16) pieces"),
            Pair("Int8", "\(int8) pieces", "\(int8) pieces"),
            Pair("UInt", "\(uint) pieces", "\(uint) pieces"),
            Pair("UInt64", "\(uint64) pieces", "\(uint64) pieces"),
            Pair("UInt32", "\(uint32) pieces", "\(uint32) pieces"),
            Pair("UInt16", "\(uint16) pieces", "\(uint16) pieces"),
            Pair("UInt8", "\(uint8) pieces", "\(uint8) pieces"),
            Pair("Double", "\(double) kg", "\(double) kg"),
            Pair("Float", "\(float) kg", "\(float) kg"),
            Pair("String", "Hello, \(string)", "Hello, \(string)"),
            Pair("% literal next to an interpolation", "\(int)% of 100%", "\(int)% of 100%"),
            Pair("Double with specifier", "\(double, specifier: "%.2f") kg", "\(double, specifier: "%.2f") kg"),
            Pair("Int with specifier", "\(int, specifier: "%03d") pieces", "\(int, specifier: "%03d") pieces"),
            Pair("two arguments", "\(int) products, \(int) pieces", "\(int) products, \(int) pieces"),
            Pair("mixed", "\(string): \(int) of \(double)", "\(string): \(int) of \(double)"),
        ]
    }

    @Test func keysMatchLocalizedStringResource() {
        guard #available(macOS 13, iOS 16, tvOS 16, watchOS 9, *) else { return }
        for pair in Self.pairs {
            #expect(pair.ours == pair.foundation, "\(pair.name)")
        }
    }

    /// `String.LocalizationValue` has no public key; what it resolves to when
    /// no catalog has the key shows the format it was built with.
    @Test func keysMatchStringLocalizationValue() {
        guard #available(macOS 13, iOS 16, tvOS 16, watchOS 9, *) else { return }
        let int = 3, double = 0.5, string = "Ada"
        let ours: [LocalizedResource] = ["\(int)% of 100%", "\(string): \(int) of \(double, specifier: "%.1f")"]
        let theirs: [String.LocalizationValue] = ["\(int)% of 100%", "\(string): \(int) of \(double, specifier: "%.1f")"]
        let catalog = LocalizationCatalog(sourceLanguage: "en")
        for (ours, theirs) in zip(ours, theirs) {
            let expected = String(localized: theirs, table: "NoSuchTable", locale: Locale(identifier: "en_US_POSIX"))
            #expect(LocalizationResolver(catalog: catalog).string(for: ours, locale: "en") == expected)
        }
    }
}
#endif

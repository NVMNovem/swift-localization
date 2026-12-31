import Testing
import SwiftLocalization

/// One language for a module, and the key where that language lacks a string:
/// what Apple's platforms show.
@Suite struct LanguageChoiceTests {
    /// English source. `Order` is in every language, `Only Dutch` is not in
    /// French, and `%lld pieces` has no localization for its source language.
    private let catalog = LocalizationCatalog(sourceLanguage: "en", entries: [
        "Order": .init(localizations: [
            "en": .init(variation: .string("Order")),
            "nl": .init(variation: .string("Bestelling")),
            "nl-BE": .init(variation: .string("Bestelling (BE)")),
            "fr": .init(variation: .string("Commande")),
        ]),
        "Only Dutch": .init(localizations: [
            "en": .init(variation: .string("Only Dutch (en)")),
            "nl": .init(variation: .string("Alleen Nederlands")),
        ]),
        "%lld pieces": .init(localizations: [
            "nl": .init(variation: .plural(.cardinal, [
                .one: .string("%lld stuk"), .other: .string("%lld stuks"),
            ])),
        ]),
    ])

    private struct Dots: LocalizedNumberFormatter {
        func string(fromDecimal decimal: String, locale: LocaleIdentifier) -> String {
            decimal == "1234567" ? "1.234.567" : decimal
        }
    }

    @Test func aCatalogKnowsItsLanguages() {
        #expect(catalog.languages == ["en", "fr", "nl", "nl-BE"])
        // The source language counts, also when no key is written out in it.
        let bare = LocalizationCatalog(sourceLanguage: "de", entries: [
            "Hallo": .init(localizations: ["nl": .init(variation: .string("Hallo"))]),
        ])
        #expect(bare.languages == ["de", "nl"])
    }

    @Test func theFirstPreferenceTheCatalogHasDecides() {
        #expect(catalog.language(for: ["nl-BE", "fr"]) == "nl-BE")
        // What is left of a preference by truncation counts for that preference.
        #expect(catalog.language(for: ["nl-NL", "fr"]) == "nl")
        #expect(catalog.language(for: ["fr-BE", "nl"]) == "fr")
        #expect(catalog.language(for: ["de", "fr-CA", "nl"]) == "fr")
        // A less specific preference does not find a more specific language.
        let regional = LocalizationCatalog(sourceLanguage: "en", entries: [
            "a": .init(localizations: ["pt-BR": .init(variation: .string("a"))]),
        ])
        #expect(regional.language(for: ["pt"]) == "en")
        // Nothing matches: the source language.
        #expect(catalog.language(for: ["de", "es"]) == "en")
        #expect(catalog.language(for: []) == "en")
    }

    @Test func aModuleAnswersItsPreferredLanguages() {
        let tables = LocalizationTables(
            moduleName: "App", tableNames: ["Localizable"], languages: ["en", "fr", "nl", "nl-BE"]
        ) { _ in nil }
        #expect(tables.languages == ["en", "fr", "nl", "nl-BE"])
        #expect(tables.preferredLanguages(for: ["nl-BE", "fr"]) == ["nl-BE", "nl"])
        #expect(tables.preferredLanguages(for: ["fr-BE", "nl"]) == ["fr"])
        #expect(tables.preferredLanguages(for: ["de", "nl-NL"]) == ["nl"])
        #expect(tables.preferredLanguages(for: ["de"]) == [])
        // Languages that are not known leave the choice to each table.
        let unknown = LocalizationTables(moduleName: "App", tableNames: []) { _ in nil }
        #expect(unknown.languages.isEmpty)
        #expect(unknown.preferredLanguages(for: ["de", "nl"]) == ["de", "nl"])
    }

    @Test func aTableIsShownInTheFirstPreferredLanguageItHas() {
        // The module has nl-BE, this table only nl: as a `.strings` file that
        // exists in nl.lproj and not in nl-BE.lproj.
        let table = LocalizationCatalog(sourceLanguage: "en", entries: [
            "Delivery": .init(localizations: ["nl": .init(variation: .string("Levering"))]),
        ])
        #expect(table.language(for: ["nl-BE", "nl"]) == "nl")
    }

    @Test func aStringIsLookedUpInThatLanguageAlone() throws {
        let resolver = LocalizationResolver(catalog: catalog)
        #expect(resolver.string(for: "Order", language: "nl-BE", locale: "nl-BE") == "Bestelling (BE)")
        #expect(resolver.string(for: "Order", language: "fr", locale: "fr") == "Commande")
        // French lacks it: the key, not the Dutch or the English string.
        #expect(resolver.string(for: "Only Dutch", language: "fr", locale: "fr") == "Only Dutch")
        // nl-BE lacks it, and nl is not tried for a string: the language was chosen already.
        #expect(resolver.string(for: "Only Dutch", language: "nl-BE", locale: "nl-BE") == "Only Dutch")
        #expect(resolver.string(for: "Only Dutch", language: "nl", locale: "nl-BE") == "Alleen Nederlands")
        // With fallbacks, the other lookup still finds a string.
        #expect(resolver.string(for: "Only Dutch", locale: "fr") == "Only Dutch (en)")
        #expect(resolver.string(for: "Only Dutch", locale: "nl-BE") == "Alleen Nederlands")
    }

    @Test func aMissingStringShowsItsKeyWithItsArguments() {
        var resolver = LocalizationResolver(catalog: catalog)
        resolver.setNumberFormatter(Dots())
        let pieces = 1_234_567
        #expect(resolver.string(for: "\(pieces) pieces", language: "nl", locale: "nl") == "1.234.567 stuks")
        #expect(resolver.string(for: "\(1) pieces", language: "nl", locale: "nl") == "1 stuk")
        // No French, and none for the source language either: the key, with the
        // number written for the locale and no plural.
        #expect(resolver.string(for: "\(pieces) pieces", language: "fr", locale: "fr") == "1.234.567 pieces")
        #expect(resolver.string(for: "\(1) pieces", language: "en", locale: "en") == "1 pieces")
        // A key the catalog does not have at all.
        #expect(resolver.string(for: "Missing key \(5)", language: "nl", locale: "nl") == "Missing key 5")
        #expect(resolver.string(for: "missing.key", language: "nl", locale: "nl") == "missing.key")
    }

    @Test func theErrorSaysWhatIsMissing() {
        let resolver = LocalizationResolver(catalog: catalog)
        #expect(throws: LocalizationError(key: "Only Dutch", locale: "fr", reason: .missingLocale)) {
            try resolver.resolve("Only Dutch", language: "fr", locale: "fr-BE")
        }
        #expect(throws: LocalizationError(key: "nope", locale: "fr", reason: .missingKey)) {
            try resolver.resolve("nope", language: "fr", locale: "fr-BE")
        }
    }
}

import SwiftLocalization
import SwiftLocalizationStrings
import Testing

// `String(localized:)` itself is only declared where Foundation lacks it, so
// on a Mac these tests ask `LocalizedStrings` directly, which is all the
// initialiser does. The initialiser is compiled and run by the Linux and
// Android builds.

private func plural(_ one: String, _ other: String) -> LocalizationCatalog.Localization {
    .init(variation: .plural(.cardinal, [.one: .string(one), .other: .string(other)]))
}

private let shop = LocalizationTables(
    moduleName: "Shop", tableNames: ["Localizable", "Stock"], languages: ["en", "fr", "nl", "nl-BE"]
) { name in
    switch name {
    case "Localizable":
        LocalizationCatalog(sourceLanguage: "en", entries: [
            "Order": .init(localizations: [
                "nl": .init(variation: .string("Bestelling")), "nl-BE": .init(variation: .string("Bestelling (BE)")),
                "fr": .init(variation: .string("Commande")),
            ]),
            "Thanks": .init(localizations: [
                "nl": .init(variation: .string("Bedankt")), "nl-BE": .init(variation: .string("Merci")),
            ]),
            "%lld pieces": .init(localizations: [
                "en": plural("%lld piece", "%lld pieces"), "nl": plural("%lld stuk", "%lld stuks"),
                "nl-BE": plural("%lld stuk", "%lld stuks"), "fr": plural("%lld pièce", "%lld pièces"),
            ]),
            "order.title": .init(localizations: ["fr": .init(variation: .string("Votre commande"))]),
        ])
    case "Stock":
        LocalizationCatalog(sourceLanguage: "en", entries: [
            "In stock: %lld": .init(localizations: ["nl": .init(variation: .string("Op voorraad: %lld"))]),
        ])
    default: nil
    }
}

private let feature = LocalizationTables(
    moduleName: "SwiftLocalizationStringsTests", tableNames: ["Localizable"], languages: ["en", "nl"]
) { name in
    name == "Localizable"
        ? LocalizationCatalog(sourceLanguage: "en", entries: [
            "Order": .init(localizations: ["nl": .init(variation: .string("Bestelling van de module"))]),
        ])
        : nil
}

private struct Dutch: LocalizedNumberFormatter {
    func string(fromDecimal decimal: String, locale: LocaleIdentifier) -> String {
        // Enough for a test: a point after every three digits of a whole number.
        var out = ""
        for (index, digit) in decimal.reversed().enumerated() {
            if index > 0, index % 3 == 0 { out.append(".") }
            out.append(digit)
        }
        return String(out.reversed()) + " (\(locale.identifier))"
    }
}

/// Runs `body` with the state of the process set, and puts it back.
private func with<Result>(
    languages: [LocaleIdentifier], main: String? = "Shop", _ body: () -> Result
) -> Result {
    var registry = LocalizationTableRegistry()
    registry.register(shop)
    registry.register(feature)
    LocalizedStrings.registry = registry
    LocalizedStrings.languages = languages
    LocalizedStrings.mainModuleName = main
    LocalizedStrings.setNumberFormatter(VerbatimNumberFormatter())
    defer {
        LocalizedStrings.languages = []
        LocalizedStrings.mainModuleName = nil
    }
    return body()
}

// One suite, run in order: the state is that of the process.
@Suite(.serialized) struct LocalizedStringsTests {
    @Test func aStringIsInTheFirstLanguageOfTheUserTheModuleHas() {
        with(languages: ["nl-BE", "fr"]) {
            #expect(LocalizedStrings.string(for: "Order") == "Bestelling (BE)")
            #expect(LocalizedStrings.string(for: "\(1) pieces") == "1 stuk")
            #expect(LocalizedStrings.string(for: "\(5) pieces") == "5 stuks")
        }
        with(languages: ["de", "fr-CA"]) {
            #expect(LocalizedStrings.string(for: "Order") == "Commande")
            #expect(LocalizedStrings.string(for: "\(1) pieces") == "1 pièce")
        }
    }

    @Test func withoutLanguagesAStringIsInTheSourceLanguage() {
        with(languages: []) {
            #expect(LocalizedStrings.string(for: "Order") == "Order")
            #expect(LocalizedStrings.string(for: "\(1) pieces") == "1 piece")
        }
        // A user whose languages the module does not have reads the source language too.
        with(languages: ["de"]) {
            #expect(LocalizedStrings.string(for: "\(2) pieces") == "2 pieces")
        }
    }

    @Test func aKeyWithoutAStringInThatLanguageGivesItsDefaultValue() {
        with(languages: ["fr", "nl"]) {
            // As on Apple's platforms: French is the language, and Dutch is not tried.
            #expect(LocalizedStrings.string(for: "Thanks") == "Thanks")
            #expect(LocalizedStrings.string(for: "No such key \(3)") == "No such key 3")
            #expect(LocalizedStrings.string(for: "Order", table: "No such table") == "Order")
        }
    }

    @Test func aKeyMayDifferFromItsDefaultValue() {
        let resource = LocalizedResource("order.title", defaultValue: "Your order")
        with(languages: ["fr"]) { #expect(LocalizedStrings.string(for: resource) == "Votre commande") }
        with(languages: ["nl"]) { #expect(LocalizedStrings.string(for: resource) == "Your order") }
    }

    @Test func aTableIsShownInTheLanguageItHas() {
        with(languages: ["nl-BE"]) {
            // The module has nl-BE, this table only nl.
            #expect(LocalizedStrings.string(for: "In stock: \(12)", table: "Stock") == "Op voorraad: 12")
        }
    }

    @Test func moduleIsTheModuleOfTheCaller() {
        with(languages: ["nl"]) {
            #expect(LocalizedStrings.string(for: "Order") == "Bestelling")
            #expect(LocalizedStrings.string(for: "Order", module: .main) == "Bestelling")
            #expect(LocalizedStrings.string(for: "Order", module: .module) == "Bestelling van de module")
        }
        // Without a main module, the module that asks.
        with(languages: ["nl"], main: nil) {
            #expect(LocalizedStrings.string(for: "Order") == "Bestelling van de module")
        }
        #expect(LocalizationModule.name(ofFileID: "Shop/Order.swift") == "Shop")
        #expect(LocalizationModule.name(ofFileID: "Order.swift") == nil)
    }

    @Test func aChangeOfLanguageChangesTheNextString() {
        with(languages: ["nl"]) {
            #expect(LocalizedStrings.string(for: "Order") == "Bestelling")
            LocalizedStrings.languages = ["fr"]
            #expect(LocalizedStrings.string(for: "Order") == "Commande")
            #expect(LocalizedStrings.languages == ["fr"])
        }
    }

    @Test func numbersAreWrittenByTheFormatterThatWasSet() {
        with(languages: ["nl-BE"]) {
            #expect(LocalizedStrings.string(for: "In stock: \(1234567)", table: "Stock") == "Op voorraad: 1234567")
            LocalizedStrings.setNumberFormatter(Dutch())
            #expect(LocalizedStrings.string(for: "In stock: \(1234567)", table: "Stock") == "Op voorraad: 1.234.567 (nl-BE)")
            // Also where no catalog has the key.
            #expect(LocalizedStrings.string(for: "Count \(1000)") == "Count 1.000 (nl-BE)")
        }
    }

    @Test func manyThreadsMayAskAtOnce() async {
        var registry = LocalizationTableRegistry()
        registry.register(shop)
        LocalizedStrings.registry = registry
        LocalizedStrings.languages = ["nl"]
        LocalizedStrings.mainModuleName = "Shop"
        let all = await withTaskGroup(of: Bool.self) { group in
            for index in 0..<64 {
                group.addTask {
                    if index % 8 == 0 { LocalizedStrings.languages = ["nl"] }
                    return (0..<200).allSatisfy { _ in LocalizedStrings.string(for: "Order") == "Bestelling" }
                }
            }
            var all = true
            for await result in group { all = all && result }
            return all
        }
        #expect(all)
        LocalizedStrings.languages = []
        LocalizedStrings.mainModuleName = nil
    }
}

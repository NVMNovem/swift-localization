# SwiftLocalization

A portable localization system for Swift that works through Swift Package
Manager without Xcode. The runtime uses only the Swift standard library, so it
builds for Apple platforms, Linux, Windows, and WebAssembly, including
Embedded Swift.

This is an independent project. It is not an official Swift package.

## What is implemented

| Area | Status |
| --- | --- |
| `LocalizationValue` / `LocalizedResource` with typed interpolation | Implemented |
| BCP 47 normalization and truncation fallback (`LocaleIdentifier`) | Implemented |
| CLDR 48 cardinal and ordinal plural rules, decimal operands | Implemented |
| Catalog model, resolver, substitutions, device variations | Implemented |
| Embedded Swift compatibility of the runtime | Implemented (compile-checked for `wasm32` Embedded) |
| `.xcstrings` reader with non-destructive round trip | Implemented (host-side target) |
| `SwiftLocalizationGenerator` and `SwiftLocalizationPlugin` | Implemented |
| Tables of a module by name (`LocalizationTables.module`), built on first use | Implemented |
| One language for a module, the key where it lacks a string, as on Apple's platforms | Implemented |
| Finding a module's tables in the binary (`SwiftLocalizationDiscovery`) | Implemented for Mach-O and ELF |
| `String(localized:)` where Foundation lacks it (`SwiftLocalizationStrings`) | Implemented; compiled and run for Android only. Windows and WebAssembly must set `LocalizedStrings.registry` in code |
| Foundation and JavaScript `Intl` adapters (localized digits, grouping) | Planned |
| `SwiftLocalizationCommandPlugin` (source discovery, catalog updates) | Planned |
| Loading catalogs at run time instead of compiling them in | Planned |

## Using the runtime

```swift
// Package.swift
.target(
    name: "App",
    dependencies: [.product(name: "SwiftLocalization", package: "swift-localization")],
    plugins: [.plugin(name: "SwiftLocalizationPlugin", package: "swift-localization")]
)
```

Put `Localizable.xcstrings` in the target. The plugin generates
`LocalizationCatalog.localizable` (the property is named after the file) in
its work directory; the checked-in catalog is never rewritten by a build.

The accessor is the file name without its extension in lower camel case, with
every character that cannot be in an identifier treated as a word break:
`In-App Purchases.xcstrings` becomes `inAppPurchases`. Two catalogs of one
target that would get the same accessor, such as `Foo-Bar.xcstrings` and
`Foo Bar.xcstrings`, fail the build with a diagnostic naming both.

```swift
import SwiftLocalization

let resolver = LocalizationResolver(catalog: .localizable)

let count = 3
resolver.string(for: "cart.title", locale: "nl")           // "Winkelwagen"
resolver.string(for: "\(count) items", locale: "pl")       // "3 elementy"
resolver.string(for: LocalizedResource("cart.count", defaultValue: "\(count) items"), locale: "en")
```

String literals and interpolations become `LocalizedResource` values through
`ExpressibleByStringInterpolation`; no macro or wrapper is needed. As with
`String.LocalizationValue`, `"\(count) items"` has the key `%lld items`
(`%@` for strings, `%lf` for `Double`), and a literal `%` next to an
interpolation is written `%%`. Integer specifiers depend on the type only,
never on the target: `Int` and `Int64` are `%lld`, `UInt` and `UInt64` are
`%llu`, the 8-, 16-, and 32-bit types are `%d` or `%u`, and any other
`BinaryInteger` is `%lld` or `%llu` with its value clamped to 64 bits.

`string(for:locale:)` never fails: when the catalog cannot answer, the default
value is formatted instead. `resolve(_:locale:)` throws a `LocalizationError`
whose reason is one of `missingKey`, `missingLocale`, `malformedVariation`,
`missingPluralArgument`, `missingArgument`, `incompatibleArgument`, or
`unsupportedFormat`.

A UI framework can build on this in its own repository, for example with a
`Text(_ resource: LocalizedResource)` initializer. No UI integration lives
here.

### Tables

Apple's APIs choose a catalog with `tableName:`, the name of a catalog file
without its extension, and `Localizable` when none is given. For every target
the plugin also generates `LocalizationTables.module`, which finds a catalog
of that target by its table name:

```swift
let tables = LocalizationTables.module          // internal; every module has its own
tables.moduleName                               // "App"
tables.tableNames                               // ["In-App Purchases", "Localizable"]
tables.catalog()                                // Localizable, or nil
tables.catalog(forTable: "In-App Purchases")    // LocalizationCatalog.inAppPurchases
```

A catalog is built when it is first asked for, so a module with many catalogs
only pays for the ones it uses.

### One language for a module

Apple's platforms choose one language for a bundle and show the key where that
language lacks a string. They do not look for that one string in another
language of the user, and not in the source language either. A forgotten
translation then shows wherever it is used. The same is here, in three steps
that are each a pure function of their arguments:

```swift
let preferences: [LocaleIdentifier] = ["nl-BE", "fr"]   // from the platform, most wanted first

tables.languages                                         // ["en", "fr", "nl", "nl-BE"]
let preferred = tables.preferredLanguages(for: preferences)   // ["nl-BE", "nl"]

let catalog = tables.catalog()!
let language = catalog.language(for: preferred)          // "nl-BE", or "nl" for a table without nl-BE

let resolver = LocalizationResolver(catalog: catalog)
resolver.string(for: "Order", language: language, locale: "nl-BE")
```

- The first preference the module has a language for decides, where `nl-BE`
  also stands for `nl`. Nothing in the user's list after it is used.
- A table is shown in the first of those languages it has, as a `.strings`
  file that exists in `nl.lproj` and not in `nl-BE.lproj` is. When it has
  none of them, and when no preference matched the module, it is shown in its
  source language.
- `string(for:language:locale:)` looks at the localization for `language`
  alone. A key without one is shown as its default value, formatted with its
  arguments: `Text("\(5) new items")` without a French string shows
  `5 new items` in French. `locale` is only what numbers are written for.

The generated `LocalizationTables.module` lists the languages of the module,
so choosing one builds no catalog. Keep the language you chose for a table;
`catalog.language(for:)` walks the catalog.

`string(for:locale:)` is the other way to look a string up, with a fallback
for each string on its own, see below. Use it where a string in another
language is better than a key.

A framework that shows `Text("Hello")` has no value of the application to ask.
For that the generated code leaves a record of each module in a section of the
binary (`@section` and `@used`, SE-0492), and the product
`SwiftLocalizationDiscovery` reads them:

```swift
import SwiftLocalizationDiscovery

let registry = LocalizationTableRegistry.discovered
registry.moduleNames                            // ["App", "Feature"]
registry.tables(forModule: "App")?.catalog()    // Localizable of App
```

The application registers nothing. Which module is the application's, and so
answers a lookup without a table or module, is for the framework to say; the
registry is keyed by module name. Discovery is a product of its own because
reading a section needs C: the runtime stays standard library only. Records
exist for Mach-O and ELF. On Mach-O every loaded image is read; on ELF the
image the product is linked into, which for an application built from
statically linked packages is all of it. Elsewhere, and for a second shared
library on ELF, register tables in code:

```swift
var registry = LocalizationTableRegistry()
registry.register(.module)
```

### `String(localized:)` outside a view

Foundation has `String(localized:)` on Apple's platforms only. The product
`SwiftLocalizationStrings` declares it for the others, so that one line
compiles everywhere, in a module that has no UI:

```swift
#if canImport(Darwin)
import Foundation
#else
import SwiftLocalizationStrings
#endif

let title = String(localized: "Order")
let stock = String(localized: "\(count) pieces", table: "Stock", bundle: .module, comment: "Pieces in stock")
let named = String(localized: "order.title", defaultValue: "Your order")
```

A file may also import both on every platform: on Apple's the module adds
nothing, and Foundation for Linux and Android does not have the API, so
there is no ambiguity. The target needs the plugin for its catalogs, as any
target with catalogs does.

- **The module.** `bundle: .module` is the module the line is written in. The
  initialiser reads it from a hidden `#fileID` parameter, so the type of
  `bundle:` is a `LocalizationModule` and not a `Bundle`. Without `bundle:`
  the string comes from `LocalizedStrings.mainModuleName`, the module of the
  application, and from the calling module while nobody set that.
- **The language.** `Locale.current` knows nothing useful on Android, so the
  languages of the user are a value of the process:
  `LocalizedStrings.languages`. A UI framework sets it when it starts and
  when the user changes language; a program without one sets it itself.
  Until then a string is in the source language of its catalog. One language
  is chosen for a module, as described above.
- **A missing string** gives the key, or the `defaultValue`, with its values.
- **Numbers** are written with a point and without grouping until
  `LocalizedStrings.setNumberFormatter` is given a formatter.
- **When it is read.** The string is made when the line runs. A value kept in
  a property stays in the language it was made in, on Apple's platforms too.
- The state may be read and set from any thread; a lookup takes one lock to
  find its table.

On a Mac the initialiser is not compiled, so the tests of this package ask
`LocalizedStrings.string(for:table:module:)`, which is all it calls.

### Resolution rules

- **Fallback**, for `string(for:locale:)` and `resolve(_:locale:)`, is by
  truncation only and is the same on every host:
  `zh-Hant-TW`, `zh-Hant`, `zh-TW`, `zh`; then each of the resolver's
  `fallbackLocales`; then the catalog's source language. The process locale is
  never consulted.
- **Plural categories** come from the rules of the locale whose localization
  matched. Operands follow Unicode TR35, so `1`, `1.0`, and `1.00` are
  different: a `Double` is classified by the digits its format specifier
  displays (`%.1f` of `1.0` is `other` in English).
- **Format strings** support `%%`, `%@`, `%d %i %u` with any length modifier,
  `%f` with an optional precision, positional arguments (`%2$@`), and
  `%#@name@` substitutions with `%arg`. Flags, widths, and other conversions
  are reported as `unsupportedFormat`, not approximated.
- A localization is treated as a format string only when the resource has
  arguments or the localization has substitutions.

## Implementing a backend

Two services are injected into the resolver, and both have portable defaults:

```swift
struct IntlNumbers: LocalizedNumberFormatter {
    // `decimal` is locale-neutral: optional "-", ASCII digits, optional "." and digits.
    func string(fromDecimal decimal: String, locale: LocaleIdentifier) -> String { … }
}

var resolver = LocalizationResolver(catalog: .localizable)
resolver.setNumberFormatter(IntlNumbers())      // default: VerbatimNumberFormatter
resolver.setPluralRules(CLDRPluralRules())      // default; or any PluralRuleProvider
resolver.deviceCategory = "mac"                 // for device variations
```

Both can also be passed to the initializer.

Another catalog format only has to produce a `LocalizationCatalog`.

## Embedded Swift

The `SwiftLocalization` runtime target compiles for Embedded Swift, so a
framework with an Embedded-compatible core can depend on it. To keep that
true the runtime uses no protocol existentials (`any P`), no key paths, no
`Mirror`, and no `String(describing:)`:

- `PluralRuleProvider` and `LocalizedNumberFormatter` conformances are passed
  to `LocalizationResolver` as concrete types (`some P`) and stored as
  closures. That is why they are set with `setPluralRules(_:)` and
  `setNumberFormatter(_:)` instead of being assignable properties.
- Errors are thrown with typed `throws(LocalizationError)`.

What is verified is that the runtime target builds with the
`swift-6.3.3-RELEASE_wasm-embedded` and `swift-6.4.4-RELEASE_wasm-embedded`
SDKs. Linking and running an Embedded
binary has not been tested here; an Embedded application that uses `String`
keys also has to link the Unicode data tables, as any Embedded code that
hashes or compares strings does.

The `.xcstrings` frontend, the generator, and the plugin are host-side tools
and are not Embedded targets. Generated catalogs only use the runtime's
public API, so they are subject to the same rules.

## The `.xcstrings` frontend

Supported schema: format version `1.x` with `sourceLanguage`, `strings`, and
per-localization `stringUnit`, plural and device `variations` (including
nesting), and `substitutions` (`argNum`, `formatSpecifier`, `variations`).
Every string unit with a value is used, whatever its `state`.

Unknown-field policy: the reader keeps the whole JSON tree, including member
order and the spelling of numbers, so fields it does not interpret survive a
read-modify-write unchanged. A catalog in Xcode's layout that is not edited
serializes to the bytes it was read from; a catalog in another layout is
rewritten in Xcode's. Unknown variation kinds, unknown plural categories,
invalid language tags, and an unsupported major version are errors that name
the offending path, never silently dropped.

The frontend is the internal target `SwiftLocalizationXCStrings`. It is used
by the generator and is not part of the runtime product.

## Known limitations

- Locale normalization is syntactic. Deprecated aliases (`iw` for `he`),
  likely subtags (`zh-TW` implying `zh-Hant`), and CLDR parent locales
  (`es-MX` to `es-419`) are not applied; use `fallbackLocales` where needed.
- The default number formatter does not localize digits, grouping, or decimal
  separators. That is the job of a platform adapter.
- `%f` rounds the shortest round-trip decimal form of a `Double` half-to-even,
  which can differ from C `printf` in the last digit for values that are not
  exactly representable.
- A top-level plural variation is driven by the first numeric argument.
- `.xcstrings` has no ordinal variations; `Variation.plural(.ordinal, …)` is
  available to catalogs built in code.
- Source discovery is not implemented. When it is, it will be
  convention-based: Swift exposes no public compiler hook for third-party
  localization types, so a scanner can only recognize documented patterns, and
  runtime correctness must not depend on it.
- A resolver holds one catalog. `LocalizationTables` finds the catalog of a
  table; keeping a resolver per table is up to the caller.
- On a Mac the package asks for macOS 13, so a package that depends on it must declare
  `platforms: [.macOS(.v13)]` or later. The runtime does not need it; the generator does,
  to link in a build that cross-compiles with `--static-swift-stdlib`.
- WebAssembly and Windows binaries get no table records, so
  `LocalizationTableRegistry.discovered` is empty there.
- Embedded Swift support is checked by compiling the runtime only; no
  Embedded binary is linked or run by the test suite.

## Not supported yet

- `LocalizedStringResource`: there is no type of that name.
  `LocalizedResource` makes the same keys.
- Of `String(localized:)`: the `locale:` and `options:` parameters, a
  Foundation `Bundle` for `bundle:`, and a date, a `format:` or an
  `AttributedString` inside an interpolation.
- Markdown in a string is not read; `*` and `_` are returned as written.
- Tables of several shared libraries of one ELF program are not all found:
  discovery reads the library it is linked into. Register the others in code.
- WebAssembly and Windows binaries get no table records at all.
- Numbers are not written for a locale without a platform adapter; a UI
  framework brings its own `LocalizedNumberFormatter`.
- Choosing a language applies truncation only: a user who prefers `pt` is not
  shown `pt-BR`, and `zh-TW` does not find `zh-Hant`, as Apple's matching does.

## Migration

From Apple-only code: keep your `.xcstrings` files. Keys produced by
`LocalizedResource` interpolation are the keys Foundation builds for
`String(localized:)` and `LocalizedStringResource` (a Darwin-only test
compares them for every integer width, `Double`, `Float`, `String`, a literal
`%`, and `specifier:`), so
`String(localized: "\(count) items")` becomes
`resolver.string(for: "\(count) items", locale: locale)`.

The resolved text differs in one way until a platform adapter exists:
Foundation formats an interpolated number for the locale (`1,234,567 pieces`,
`1.234.567 stuks`), and the default `VerbatimNumberFormatter` does not
(`1234567 pieces`). Pass a `LocalizedNumberFormatter` to get the same.

Toward a future official cross-platform API: `LocalizedResource` mirrors
`LocalizedStringResource` (key, default value) and `LocalizationValue` mirrors
`String.LocalizationValue`. Keep these types at your module boundaries so they
can be swapped for the official ones.

## Plural data

Plural rules are generated from Unicode CLDR 48 (`unicode-org/cldr-json`
48.2.3) and checked in. Consumer builds never download or regenerate them. See
[Tools/CLDRPluralGenerator](Tools/CLDRPluralGenerator/README.md). The data is
Copyright © Unicode, Inc. and used under the
[Unicode License V3](Tools/CLDRPluralGenerator/Data/LICENSE).

## Development

The package requires SwiftPM 6.3 or later.

```console
swift package describe
swift build
swift test
```

`swift test` includes integration tests that run the real generator
executable and build `Tests/Fixtures/PluginConsumer` with the real plugin.
The fixture is copied to a temporary directory and built there by a nested
`swift build` of the toolchain running the tests, offline, in about fifteen
seconds. No target of this package applies the plugin to itself, so building
the runtime alone, including a cross-compiled
`swift build --swift-sdk <sdk> --target SwiftLocalization`, never builds the
host generator.

The runtime target must also keep compiling for Embedded Swift (see
"Embedded Swift" above). This is not part of `swift test`, so run it after
any change to `Sources/SwiftLocalization`:

```console
swiftly run swift build --swift-sdk swift-6.3.3-RELEASE_wasm-embedded --target SwiftLocalization +6.3.3
```

A Swift SDK must be used with the compiler it was built for. With swiftly, a
toolchain is selected per command:

```console
swiftly run swift build --swift-sdk swift-6.3.3-RELEASE_wasm --target SwiftLocalization +6.3.3
```

On macOS, an open-source toolchain older than the installed Xcode may not be
able to import that Xcode's Foundation. Host builds and tests then need an
SDK the toolchain understands, selected with `SDKROOT`; the WebAssembly build
of the runtime does not, because it imports nothing from the host.

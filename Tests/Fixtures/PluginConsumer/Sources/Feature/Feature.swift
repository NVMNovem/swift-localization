import SwiftLocalization

/// A module with tables of its own, including a `Localizable` that is not
/// the one of the program that uses it.
public func featureTableNames() -> [String] {
    LocalizationTables.module.tableNames
}

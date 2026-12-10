//
//  Localization.swift
//  Taskomatic-iOS
//
//  Lightweight helper for EN/ES localized strings.
//

import Foundation

/// Returns the localized string for a given key from `Localizable.strings`.
nonisolated func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Returns a formatted localized string using arguments.
nonisolated func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}

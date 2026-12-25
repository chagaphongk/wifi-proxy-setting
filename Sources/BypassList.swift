import Foundation

enum BypassList {
    private static let separators = CharacterSet(charactersIn: ", ").union(.whitespacesAndNewlines)
    private static let allowedEntry = "^[A-Za-z0-9.*:][A-Za-z0-9.*:/_-]*$"

    static func entries(in text: String) -> [String] {
        text.components(separatedBy: separators).filter { !$0.isEmpty }
    }

    static func text(for entries: [String]) -> String {
        entries.joined(separator: ", ")
    }

    static func validated(_ entries: [String]) throws -> [String] {
        let invalidEntry = entries.first { entry in
            let hasAllowedCharacters = entry.range(of: allowedEntry, options: .regularExpression) != nil
            return !hasAllowedCharacters || entry.contains("://")
        }
        if let invalidEntry = invalidEntry {
            throw ProxySettingsError.invalidBypassEntry(invalidEntry)
        }

        return entries
    }
}

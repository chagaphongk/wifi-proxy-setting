import Foundation

struct ProxyProfile: Codable, Equatable {
    var id = UUID()
    var name: String
    var settings: ProxySettings
}

struct ProxyProfiles: Codable, Equatable {
    private(set) var all: [ProxyProfile]
    private var selectedID: UUID

    var selected: ProxyProfile {
        all.first { $0.id == selectedID } ?? all[0]
    }

    init(first profile: ProxyProfile) {
        all = [profile]
        selectedID = profile.id
    }

    func profile(withID id: UUID) -> ProxyProfile? {
        all.first { $0.id == id }
    }

    mutating func select(_ id: UUID) {
        if profile(withID: id) != nil {
            selectedID = id
        }
    }

    mutating func add(_ profile: ProxyProfile) {
        all.append(profile)
    }

    mutating func update(_ profile: ProxyProfile) {
        all = all.map { $0.id == profile.id ? profile : $0 }
    }

    mutating func remove(_ id: UUID) {
        let remainingProfiles = all.filter { $0.id != id }
        if remainingProfiles.isEmpty {
            return
        }

        all = remainingProfiles
        selectedID = selected.id
    }

    mutating func keepSeparateBypassLists(systemEntries: [String]) {
        if all.count < 2 {
            return
        }

        for index in all.indices where all[index].settings.bypassEntries == nil {
            all[index].settings.bypassEntries = systemEntries
        }
    }

    func validatedName(_ text: String, forProfile id: UUID) throws -> String {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            throw ProxySettingsError.missingProfileName
        }

        let isNameTaken = all.contains { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }
        if isNameTaken {
            throw ProxySettingsError.duplicateProfileName(name)
        }

        return name
    }
}

enum ProxyProfileStore {
    private static let profilesKey = "proxyProfiles"
    private static let singleSettingsKey = "proxySettings"

    static func load(from defaults: UserDefaults = .standard) -> ProxyProfiles {
        let savedProfiles: ProxyProfiles? = decode(profilesKey, from: defaults)
        if let savedProfiles = savedProfiles, !savedProfiles.all.isEmpty {
            return savedProfiles
        }

        let settingsBeforeProfiles: ProxySettings? = decode(singleSettingsKey, from: defaults)
        return ProxyProfiles(first: ProxyProfile(name: "Default", settings: settingsBeforeProfiles ?? .unconfigured))
    }

    static func save(_ profiles: ProxyProfiles, to defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(profiles), forKey: profilesKey)
    }

    private static func decode<Value: Decodable>(_ key: String, from defaults: UserDefaults) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}

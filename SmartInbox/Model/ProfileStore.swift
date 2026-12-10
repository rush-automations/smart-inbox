import Foundation
import Observation

/// User customisations of source profiles and global actions, persisted in UserDefaults.
@Observable
@MainActor
final class ProfileStore {
    static let shared = ProfileStore()

    private let defaults = UserDefaults.standard
    private enum Key {
        static let overrides = "profiles.overrides.v1"
        static let globalActions = "profiles.globalActions.v1"
        static let markDoneAfterReply = "settings.markDoneAfterReply"
    }

    private(set) var overrides: [String: SourceProfile] {
        didSet { persist(overrides, Key.overrides) }
    }

    var globalActions: [ActionBinding] {
        didSet { persist(globalActions, Key.globalActions) }
    }

    var markDoneAfterReply: Bool {
        didSet { defaults.set(markDoneAfterReply, forKey: Key.markDoneAfterReply) }
    }

    private init() {
        overrides = Self.load([String: SourceProfile].self, Key.overrides) ?? [:]
        globalActions = Self.load([ActionBinding].self, Key.globalActions) ?? SourceCatalog.defaultGlobalActions
        markDoneAfterReply = defaults.object(forKey: Key.markDoneAfterReply) as? Bool ?? true
    }

    func profile(for id: String) -> SourceProfile {
        overrides[id] ?? SourceCatalog.builtin(id) ?? SourceCatalog.generic(id)
    }

    /// Built-ins first, then any custom sources the user has configured.
    var allProfiles: [SourceProfile] {
        let builtinIDs = Set(SourceCatalog.builtins.map(\.id))
        let custom = overrides.values.filter { !builtinIDs.contains($0.id) }.sorted { $0.name < $1.name }
        return SourceCatalog.builtins.map { profile(for: $0.id) } + custom
    }

    func save(_ profile: SourceProfile) {
        overrides[profile.id] = profile
    }

    func reset(_ id: String) {
        overrides[id] = nil
    }

    func isCustomized(_ id: String) -> Bool { overrides[id] != nil && SourceCatalog.builtin(id) != nil }

    /// Every action available on an item: source actions, then per-item, then global.
    func actions(for item: InboxItem) -> [ActionBinding] {
        var seen = Set<String>()
        return (profile(for: item.sourceID).actions + item.extraActions + globalActions).filter {
            seen.insert($0.shortcut).inserted
        }
    }

    func replyShortcut(for item: InboxItem) -> String? {
        item.replyShortcutOverride?.nilIfBlank ?? profile(for: item.sourceID).replyShortcut?.nilIfBlank
    }

    private func persist<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

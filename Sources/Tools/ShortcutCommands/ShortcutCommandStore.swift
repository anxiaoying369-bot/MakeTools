import Foundation

struct ShortcutCommand: Codable, Equatable {
    let id: UUID
    let name: String
    let command: String

    init?(id: UUID = UUID(), name: String, command: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !command.utf8.contains(0) else { return nil }
        self.id = id
        self.name = name
        self.command = command
    }
}

struct ShortcutCommandStore {
    static let didChange = Notification.Name("MakeTools.ShortcutCommandsDidChange")
    var defaults: UserDefaults = .standard
    private static let key = "MakeTools.shortcutCommands"

    func load() throws -> [ShortcutCommand] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return try JSONDecoder().decode([ShortcutCommand].self, from: data)
    }

    func save(_ shortcut: ShortcutCommand) throws -> [ShortcutCommand] {
        var shortcuts = try load()
        if let index = shortcuts.firstIndex(where: { $0.id == shortcut.id }) {
            shortcuts[index] = shortcut
        } else {
            shortcuts.insert(shortcut, at: 0)
        }
        return try write(shortcuts)
    }

    func remove(_ id: UUID) throws -> [ShortcutCommand] {
        try write(load().filter { $0.id != id })
    }

    private func write(_ shortcuts: [ShortcutCommand]) throws -> [ShortcutCommand] {
        defaults.set(try JSONEncoder().encode(shortcuts), forKey: Self.key)
        NotificationCenter.default.post(name: Self.didChange, object: defaults)
        return shortcuts
    }
}

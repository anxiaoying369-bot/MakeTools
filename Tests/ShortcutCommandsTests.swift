import CoreServices
import Foundation

@main
enum ShortcutCommandsTests {
    static func main() throws {
        let suite = "MakeTools.ShortcutCommandsTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ShortcutCommandStore(defaults: defaults)
        let original = #"""
            printf '%s\n' "hello 世界" '$HOME' \
              'two spaces  ' "$(pwd)"
            printf '%s\n' "done"
            """#
        precondition(ShortcutCommand(name: "  ", command: original) == nil)
        precondition(ShortcutCommand(name: "Example", command: " \n\t") == nil)
        precondition(ShortcutCommand(name: "Example", command: "echo\0more") == nil)
        let shortcut = ShortcutCommand(name: "  Example \n", command: original)!
        let saved = try store.save(shortcut)
        precondition(saved == [shortcut] && shortcut.name == "Example")
        let reloaded = try ShortcutCommandStore(defaults: defaults).load()
        precondition(reloaded == [shortcut] && reloaded.first?.command == original)

        let another = ShortcutCommand(name: "Example", command: "pwd")!
        let stack = try store.save(another)
        precondition(stack == [another, shortcut])
        let updated = ShortcutCommand(id: shortcut.id, name: "Updated", command: "printf 'new'\n")!
        let edited = try store.save(updated)
        precondition(edited == [another, updated])
        let removed = try store.remove(another.id)
        precondition(removed == [updated])

        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Terminal")
        let event = TerminalCommandRunner.makeEvent(for: original, target: target)
        precondition(event.eventClass == AEEventClass(kAECoreSuite) && event.eventID == AEEventID(kAEDoScript))
        precondition(event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue == original)
        precondition(event.paramDescriptor(forKeyword: 0x6b66696c) == nil) // Terminal's 'in' parameter.
        print("ShortcutCommandsTests: validation, persistence, editing, deletion, and Apple event payload passed.")
    }
}

import Foundation

@main
enum KnownHostsTests {
    static func main() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? manager.removeItem(at: directory) }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("known_hosts")
        let store = KnownHostsStore(fileURL: url)
        let missing = try store.load()
        precondition(missing.records.isEmpty && !manager.fileExists(atPath: url.path))

        let hashedHost = "|1|AAECAwQFBgcICQoLDA0ODxAREhM=|1Nx9Qolsv6jLjhLe3VX7WHrwT+8="
        let comment = Data("# legacy comment ".utf8) + Data([0xFF, 0x0D, 0x0A, 0x0A])
        let first = Data("one.example,192.0.2.1 ssh-ed25519 AQID\r\n".utf8)
        let hashed = Data("\(hashedHost) ssh-ed25519 BAUG\n".utf8)
        let policy = Data("@cert-authority *.example ssh-ed25519 BwgJ\n".utf8)
        let last = Data("[two.example]:2222\tssh-rsa CgsM".utf8)
        try (comment + first + hashed + policy + last).write(to: url)
        try manager.setAttributes([.posixPermissions: 0o640], ofItemAtPath: url.path)

        let initial = try store.load()
        precondition(initial.records.map(\.hosts) == ["one.example,192.0.2.1", hashedHost, "*.example", "[two.example]:2222"])
        precondition(initial.records[0].matches("ONE.EXAMPLE"))
        precondition(initial.records[1].matches("[Hidden.Example]:2222"))
        precondition(!initial.records[1].matches("hidden.example"))
        precondition(initial.records[2].keyDescription == "@cert-authority ssh-ed25519")
        precondition(initial.records[1].fingerprint?.hasPrefix("SHA256:") == true)

        let afterDeletion = try store.remove(initial.records[1], from: initial)
        let afterDeletionData = try Data(contentsOf: url)
        let attributes = try manager.attributesOfItem(atPath: url.path)
        precondition(afterDeletionData == comment + first + policy + last)
        precondition(attributes[.posixPermissions] as? Int == 0o640)

        let withExternalChange = afterDeletionData + Data("\n# appended by another program\n".utf8)
        try withExternalChange.write(to: url)
        do {
            _ = try store.remove(afterDeletion.records[0], from: afterDeletion)
            preconditionFailure("A stale selection must not write to the file")
        } catch KnownHostsStore.Failure.fileChanged {}
        let unchanged = try Data(contentsOf: url)
        precondition(unchanged == withExternalChange)

        let current = try store.load()
        _ = try store.remove(current.records[2], from: current)
        let remaining = try Data(contentsOf: url)
        precondition(remaining == comment + first + policy + Data("# appended by another program\n".utf8))

        let connectionEntries = """
            ONE.example,192.0.2.1 ssh-ed25519 AQID
            one.example ssh-rsa AQID
            [192.0.2.1]:2222,[2001:DB8::1]:2200,fe80::1%en0 ssh-ed25519 AQID
            \(hashedHost) ssh-ed25519 AQID
            @cert-authority authority.example ssh-ed25519 AQID
            @revoked revoked.example ssh-ed25519 AQID
            *.example,!ignore.example,qu?ry.example,[bad.example]:0,[bad.example]:65536 ssh-ed25519 AQID
            -flag,root@host,ssh://example,[host]:+22,host'quote,$(danger),host;command,test%scope ssh-ed25519 AQID
            """
        try Data(connectionEntries.utf8).write(to: url)
        let destinations = try store.load().destinations
        precondition(destinations.map(\.title) == ["one.example", "192.0.2.1", "[192.0.2.1]:2222", "[2001:db8::1]:2200", "fe80::1%en0"])
        precondition(destinations[0].command == "/usr/bin/ssh -- 'one.example'")
        precondition(destinations[3].command == "/usr/bin/ssh -p 2200 -- '2001:db8::1'")
        let suite = "MakeTools.SSHHostNoteTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let noteStore = SSHHostNoteStore(defaults: defaults)
        noteStore.save("  数据库\n主机  ", for: destinations[1])
        noteStore.save("备用端口", for: destinations[2])
        let savedNotes = SSHHostNoteStore(defaults: defaults).load()
        precondition(savedNotes == ["192.0.2.1": "数据库 主机", "[192.0.2.1]:2222": "备用端口"])
        let updatedNotes = noteStore.save("  ", for: destinations[1])
        precondition(updatedNotes == ["[192.0.2.1]:2222": "备用端口"])
        let preserved = try Data(contentsOf: url)
        precondition(preserved == Data(connectionEntries.utf8))
        print("KnownHostsTests: lookup, targeted deletion, file preservation, stale selection, SSH destinations, and notes passed.")
    }
}

import CryptoKit
import Darwin
import Foundation

struct KnownHostsStore {
    static let didChange = Notification.Name("MakeTools.KnownHostsDidChange")

    enum Failure: Error {
        case fileChanged
        case notRegularFile
    }

    struct Destination: Hashable {
        let host: String
        let port: UInt16?

        var title: String {
            port.map { "[\(host)]:\($0)" } ?? host
        }

        var command: String {
            let portOption = port.map { " -p \($0)" } ?? ""
            // Only validated host characters can reach the shell.
            return "/usr/bin/ssh\(portOption) -- '\(host)'"
        }

        fileprivate init?(_ entry: Substring) {
            let address: Substring
            if entry.hasPrefix("[") {
                guard let bracket = entry.firstIndex(of: "]") else { return nil }
                let suffix = entry[entry.index(after: bracket)...]
                guard suffix.hasPrefix(":"), let port = UInt16(suffix.dropFirst()), port > 0,
                      suffix.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
                self.port = port
                address = entry[entry.index(after: entry.startIndex)..<bracket]
            } else {
                port = nil
                address = entry
            }
            if address.contains(":") {
                let parts = address.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)
                var ipv6 = in6_addr()
                guard inet_pton(AF_INET6, String(parts[0]), &ipv6) == 1 else { return nil }
                if parts.count == 2 {
                    guard Self.isHostName(parts[1]) else { return nil }
                    host = parts[0].lowercased() + "%" + parts[1]
                } else {
                    host = parts[0].lowercased()
                }
            } else {
                guard Self.isHostName(address) else { return nil }
                host = address.lowercased()
            }
        }

        private static func isHostName(_ value: Substring) -> Bool {
            guard let first = value.utf8.first, first != 45, first != 46 else { return false }
            return value.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
                    || $0 == 45 || $0 == 46 || $0 == 95
            }
        }
    }

    struct Record: Equatable {
        let hosts: String
        let keyType: String
        let marker: String?
        fileprivate let key: String
        fileprivate let lineRange: Range<Int>

        var destinations: [Destination] {
            guard marker == nil else { return [] }
            var seen = Set<Destination>()
            return hosts.split(separator: ",").compactMap(Destination.init).filter { seen.insert($0).inserted }
        }

        var keyDescription: String {
            marker.map { "\($0) \(keyType)" } ?? keyType
        }

        var fingerprint: String? {
            guard let bytes = Data(base64Encoded: key) else { return nil }
            let digest = Data(SHA256.hash(data: bytes)).base64EncodedString()
            return "SHA256:" + digest.trimmingCharacters(in: CharacterSet(charactersIn: "="))
        }

        func matches(_ query: String) -> Bool {
            guard hosts.hasPrefix("|") else { return hosts.localizedCaseInsensitiveContains(query) }
            if hosts == query { return true }
            let hash = hosts.split(separator: "|", omittingEmptySubsequences: false)
            guard hash.count == 4, hash[1] == "1",
                  let salt = Data(base64Encoded: String(hash[2])), salt.count == Insecure.SHA1.Digest.byteCount,
                  let digest = Data(base64Encoded: String(hash[3])) else { return false }
            return HMAC<Insecure.SHA1>.isValidAuthenticationCode(
                digest, authenticating: Data(query.lowercased().utf8), using: SymmetricKey(data: salt)
            )
        }
    }

    struct Snapshot {
        let records: [Record]
        fileprivate let url: URL
        fileprivate let data: Data?

        var destinations: [Destination] {
            var seen = Set<Destination>()
            return records.flatMap(\.destinations)
                .filter { seen.insert($0).inserted }
        }

        fileprivate init(url: URL, data: Data?) {
            self.url = url
            self.data = data
            records = data.map { KnownHostsStore.parse($0) } ?? []
        }
    }

    let fileURL: URL

    init(fileURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".ssh/known_hosts")) {
        self.fileURL = fileURL
    }

    func load() throws -> Snapshot {
        let url = fileURL.resolvingSymlinksInPath()
        return Snapshot(url: url, data: try read(url))
    }

    func remove(_ record: Record, from snapshot: Snapshot) throws -> Snapshot {
        let url = fileURL.resolvingSymlinksInPath()
        guard url == snapshot.url, var data = snapshot.data, snapshot.records.contains(record),
              try read(url) == data else {
            throw Failure.fileChanged
        }
        data.removeSubrange(record.lineRange)
        try data.write(to: url, options: .atomic)
        NotificationCenter.default.post(name: Self.didChange, object: fileURL)
        return Snapshot(url: url, data: data)
    }

    private func read(_ url: URL) throws -> Data? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw Failure.notRegularFile
            }
            return try Data(contentsOf: url)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
            return nil
        }
    }

    private static func parse(_ data: Data) -> [Record] {
        var records: [Record] = []
        var start = 0
        for line in data.split(separator: 0x0A, omittingEmptySubsequences: false) {
            let end = min(start + line.count + 1, data.count)
            defer { start = end }
            let fields = String(decoding: line, as: UTF8.self).split(maxSplits: 4) {
                $0 == " " || $0 == "\t" || $0 == "\r"
            }
            guard let first = fields.first, !first.hasPrefix("#") else { continue }
            let marker = first.hasPrefix("@") ? String(first) : nil
            guard marker == nil || marker == "@cert-authority" || marker == "@revoked" else { continue }
            let hostIndex = marker == nil ? 0 : 1
            guard fields.count >= hostIndex + 3 else { continue }
            records.append(Record(hosts: String(fields[hostIndex]), keyType: String(fields[hostIndex + 1]),
                                  marker: marker, key: String(fields[hostIndex + 2]), lineRange: start..<end))
        }
        return records
    }
}

struct SSHHostNoteStore {
    static let didChange = Notification.Name("MakeTools.SSHHostNotesDidChange")
    var defaults: UserDefaults = .standard
    private static let key = "MakeTools.sshHostNotes"

    func load() -> [String: String] {
        defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }

    @discardableResult
    func save(_ text: String, for destination: KnownHostsStore.Destination) -> [String: String] {
        let note = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var notes = load()
        let newValue = note.isEmpty ? nil : note
        guard notes[destination.title] != newValue else { return notes }
        notes[destination.title] = newValue
        defaults.set(notes, forKey: Self.key)
        NotificationCenter.default.post(name: Self.didChange, object: defaults)
        return notes
    }
}

import Foundation

public struct SidecarLoadResult: Sendable {
    public let edits: [String: PhotoEdit]
    public let corruptBackupURL: URL?

    public init(edits: [String: PhotoEdit], corruptBackupURL: URL? = nil) {
        self.edits = edits
        self.corruptBackupURL = corruptBackupURL
    }
}

public struct SidecarStore: Sendable {
    private struct Payload: Codable {
        var version: Int = 1
        var edits: [String: PhotoEdit]
    }

    public static func sidecarURL(for folderURL: URL) -> URL {
        folderURL
            .appendingPathComponent(".filmbox", isDirectory: true)
            .appendingPathComponent("edits.json")
    }

    public static func load(from folderURL: URL) -> [String: PhotoEdit] {
        loadWithStatus(from: folderURL).edits
    }

    public static func loadWithStatus(from folderURL: URL) -> SidecarLoadResult {
        let url = sidecarURL(for: folderURL)
        guard FileManager.default.fileExists(atPath: url.path), let data = try? Data(contentsOf: url) else {
            return SidecarLoadResult(edits: [:])
        }
        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(Payload.self, from: data) {
            return SidecarLoadResult(edits: payload.edits)
        }
        // Back up corrupt sidecar so future saves never destroy it
        let stamp = Int(Date().timeIntervalSince1970)
        let backupURL = url.deletingLastPathComponent()
            .appendingPathComponent("edits.corrupt-\(stamp).json")
        try? data.write(to: backupURL, options: .atomic)
        return SidecarLoadResult(edits: [:], corruptBackupURL: backupURL)
    }

    public static func save(_ edits: [String: PhotoEdit], to folderURL: URL) throws {
        let url = sidecarURL(for: folderURL)
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let nonDefault = edits.filter { _, edit in
            edit != .default
        }
        let payload = Payload(version: 1, edits: nonDefault)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payload)
        try data.write(to: url, options: .atomic)
    }
}

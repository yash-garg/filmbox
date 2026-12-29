@testable import FilmboxCore
import Foundation
import Testing

@Test func sidecarRoundTripPreservesEdits() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    var edit = PhotoEdit.default
    edit.look = .builtIn(.classicChrome)
    edit.lookStrength = 0.85
    edit.grain = .fine
    edit.light.exposure = 0.6
    edit.light.warmth = 18
    edit.crop.straightenDegrees = -1.5
    edit.kept = true

    try SidecarStore.save(["DSC01234": edit], to: dir)
    let loaded = SidecarStore.load(from: dir)
    #expect(loaded["DSC01234"] == edit)
}

@Test func sidecarLoadReturnsEmptyOnCorruptJSON() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let sidecarDir = dir.appendingPathComponent(".filmbox")
    try FileManager.default.createDirectory(at: sidecarDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let corruptBytes = Data("{ not valid json".utf8)
    try corruptBytes.write(to: SidecarStore.sidecarURL(for: dir))
    let result = SidecarStore.loadWithStatus(from: dir)
    #expect(result.edits.isEmpty)
    #expect(result.corruptBackupURL != nil)
    if let backupURL = result.corruptBackupURL {
        #expect((try? Data(contentsOf: backupURL)) == corruptBytes)
    }
}

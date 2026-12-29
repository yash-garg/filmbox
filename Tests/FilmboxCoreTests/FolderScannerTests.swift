@testable import FilmboxCore
import Foundation
import Testing

@Test func scannerPairsSameStemRAWAndJPEGCaseInsensitively() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    try Data().write(to: dir.appendingPathComponent("DSC0001.arw"))
    try Data().write(to: dir.appendingPathComponent("DSC0001.JPG"))
    try Data().write(to: dir.appendingPathComponent("DSC0002.jpeg"))
    try Data().write(to: dir.appendingPathComponent("notes.txt"))

    let exports = dir.appendingPathComponent("Exports")
    try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
    try Data().write(to: exports.appendingPathComponent("DSC0001.jpg"))

    let result = try FolderScanner.scan(folderURL: dir)
    #expect(result.items.count == 2)
    #expect(result.items[0].stem == "DSC0001")
    #expect(result.items[0].isRAW == true)
    #expect(result.items[0].pairedJPEGURL?.lastPathComponent == "DSC0001.JPG")
    #expect(result.items[1].stem == "DSC0002")
    #expect(result.items[1].isRAW == false)
}

@Test func resolveDropTargetOpensParentFolderForImageFile() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let file = dir.appendingPathComponent("DSC0042.ARW")
    try Data().write(to: file)

    let target = FolderScanner.resolveDropTarget(urls: [file])
    #expect(target?.folderURL.standardizedFileURL == dir.standardizedFileURL)
    #expect(target?.targetStem == "DSC0042")
}

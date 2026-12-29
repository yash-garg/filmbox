@testable import FilmboxCore
import Foundation
import Testing

private func makeItem(_ stem: String) -> PhotoItem {
    PhotoItem(
        id: stem,
        stem: stem,
        sourceURL: URL(fileURLWithPath: "/tmp/\(stem).arw"),
        pairedJPEGURL: nil,
        isRAW: true,
        captureDate: nil,
        pixelWidth: 6000,
        pixelHeight: 4000
    )
}

@Test func undoRedoIsPerPhotoAndCopyPasteExcludesCrop() {
    var session = PhotoSessionState(items: [makeItem("A"), makeItem("B")], edits: [:], selectedID: "A")

    session.updateEdit(for: "A", recordUndo: true) {
        $0.look = .builtIn(.classicNeg)
        $0.light.exposure = 0.8
        $0.crop.straightenDegrees = 3.5
    }
    session.copyLookFromSelected()

    session.selectedID = "B"
    session.updateEdit(for: "B", recordUndo: true) { $0.crop.straightenDegrees = -2.0 }
    session.pasteLookToSelected()

    #expect(session.edit(for: "B").look == .builtIn(.classicNeg))
    #expect(session.edit(for: "B").light.exposure == 0.8)
    #expect(session.edit(for: "B").crop.straightenDegrees == -2.0)

    #expect(session.undo() == true)
    #expect(session.edit(for: "B").look == .builtIn(.original))
    #expect(session.edit(for: "A").look == .builtIn(.classicNeg))

    #expect(session.redo() == true)
    #expect(session.edit(for: "B").look == .builtIn(.classicNeg))
}

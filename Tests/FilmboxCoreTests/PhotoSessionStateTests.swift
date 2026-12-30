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

@Test func applyCurrentSpotsToAllCopiesLensDustSpotsAcrossFolder() {
	var session = PhotoSessionState(items: [makeItem("A"), makeItem("B"), makeItem("C")], edits: [:], selectedID: "A")
	let spot = SpotHeal(x: 0.25, y: 0.3, radius: 0.02)
	session.updateEdit(for: "A", recordUndo: true) { $0.spots = [spot] }

	let updatedCount = session.applyCurrentSpotsToAll()
	#expect(updatedCount == 2)
	#expect(session.edit(for: "B").spots.count == 1)
	#expect(session.edit(for: "C").spots.count == 1)
	#expect(session.edit(for: "B").spots[0].x == 0.25)

	// Undo works on photo B after batch apply
	session.selectedID = "B"
	#expect(session.undo() == true)
	#expect(session.edit(for: "B").spots.isEmpty)
}

@Test func resetAllPhotosClearsEditsPreservesKeptAndSupportsUndo() {
	var session = PhotoSessionState(items: [makeItem("A"), makeItem("B")], edits: [:], selectedID: "A")
	session.updateEdit(for: "A", recordUndo: true) {
		$0.look = .builtIn(.classicChrome)
		$0.kept = true
	}
	session.updateEdit(for: "B", recordUndo: true) {
		$0.light.exposure = 1.0
	}

	let resetCount = session.resetAllPhotos()
	#expect(resetCount == 2)
	#expect(session.edit(for: "A").hasEdits == false)
	#expect(session.edit(for: "A").kept == true)
	#expect(session.edit(for: "B").hasEdits == false)

	// Per-photo undo still restores photo A
	#expect(session.undo() == true)
	#expect(session.edit(for: "A").look == .builtIn(.classicChrome))
}

@Test func photoFilterReturnsExpectedSubsets() {
	let rawA = makeItem("A")
	let jpgB = PhotoItem(
		id: "B", stem: "B", sourceURL: URL(fileURLWithPath: "/tmp/B.jpg"),
		pairedJPEGURL: nil, isRAW: false, captureDate: nil, pixelWidth: 4000, pixelHeight: 3000
	)
	var session = PhotoSessionState(items: [rawA, jpgB], edits: [:], selectedID: "A")
	session.updateEdit(for: "A", recordUndo: true) {
		$0.kept = true
		$0.look = .builtIn(.classicChrome)
	}

	#expect(session.count(for: .all) == 2)
	#expect(session.count(for: .kept) == 1)
	#expect(session.count(for: .unkept) == 1)
	#expect(session.count(for: .edited) == 1)
	#expect(session.count(for: .unedited) == 1)
	#expect(session.count(for: .rawOnly) == 1)

	session.filter = .unkept
	#expect(session.visibleItems.map(\.id) == ["B"])
	session.filter = .unedited
	#expect(session.visibleItems.map(\.id) == ["B"])
	session.filter = .rawOnly
	#expect(session.visibleItems.map(\.id) == ["A"])
}

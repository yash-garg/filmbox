@testable import FilmboxCore
import Foundation
import Testing

private func makeHistoryItem(_ stem: String) -> PhotoItem {
	PhotoItem(
		id: stem, stem: stem, sourceURL: URL(fileURLWithPath: "/tmp/\(stem).arw"),
		pairedJPEGURL: nil, isRAW: true, captureDate: nil, pixelWidth: 6000, pixelHeight: 4000
	)
}

@Test func editHistoryTracksLabelsJumpsAndNamedVersions() {
	var session = PhotoSessionState(items: [makeHistoryItem("A")], edits: [:], selectedID: "A")

	session.updateEdit(for: "A", recordUndo: true) { $0.look = .builtIn(.vision3_250D) }
	session.updateEdit(for: "A", recordUndo: true) { $0.light.exposure = 0.5 }
	session.saveVersion(name: "Warm cinema")
	session.updateEdit(for: "A", recordUndo: true) { $0.look = .builtIn(.acros) }

	let hist = session.history(for: "A")
	#expect(hist.entries.count == 4) // Original + 3 edits
	#expect(hist.entries[1].label == "Look → Vision3 250D")
	#expect(hist.entries[2].label == "Exposure +0.50 EV")
	#expect(hist.currentIndex == 3)
	#expect(hist.versions.count == 1)

	// Jump back to step 1 (Vision3 250D before exposure change)
	session.jumpToHistory(index: 1)
	#expect(session.edit(for: "A").look == .builtIn(.vision3_250D))
	#expect(session.edit(for: "A").light.exposure == 0)

	// Apply saved version
	let versionID = hist.versions[0].id
	session.applyVersion(id: versionID)
	#expect(session.edit(for: "A").look == .builtIn(.vision3_250D))
	#expect(session.edit(for: "A").light.exposure == 0.5)
}

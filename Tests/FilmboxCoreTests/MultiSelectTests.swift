import FilmboxCore
import Foundation
import Testing

private func makePhoto(_ stem: String) -> PhotoItem {
	let url = URL(fileURLWithPath: "/tmp/\(stem).JPG")
	return PhotoItem(
		id: stem,
		stem: stem,
		sourceURL: url,
		pairedJPEGURL: nil,
		isRAW: false,
		captureDate: nil,
		pixelWidth: 1000,
		pixelHeight: 800
	)
}

@Test func multiSelectToggleRangeAndExportScopeWorkInOrder() {
	let photos = ["DSC001", "DSC002", "DSC003", "DSC004"].map(makePhoto)
	var session = PhotoSessionState(items: photos)

	#expect(session.selectedID == "DSC001")
	#expect(session.selectedCount == 1)

	// Cmd-click DSC003 adds it and makes it active
	session.toggleSelection(id: "DSC003")
	#expect(session.selectedID == "DSC003")
	#expect(session.items(for: .current).map(\.id) == ["DSC001", "DSC003"])

	// Cmd-click DSC003 again removes it and falls back active to remaining selection
	session.toggleSelection(id: "DSC003")
	#expect(session.selectedID == "DSC001")
	#expect(session.items(for: .current).map(\.id) == ["DSC001"])

	// Cannot deselect the last remaining item
	session.toggleSelection(id: "DSC001")
	#expect(session.selectedCount == 1)

	// Shift-click DSC004 selects range DSC001...DSC004
	session.selectRange(to: "DSC004")
	#expect(session.selectedID == "DSC004")
	#expect(session.items(for: .current).map(\.id) == ["DSC001", "DSC002", "DSC003", "DSC004"])

	// Shift-click back to DSC002 shrinks range around original anchor DSC001
	session.selectRange(to: "DSC002")
	#expect(session.selectedID == "DSC002")
	#expect(session.items(for: .current).map(\.id) == ["DSC001", "DSC002"])

	// Plain click resets to single selection
	session.selectSingle(id: "DSC002")
	#expect(session.selectedCount == 1)
	#expect(session.selectedID == "DSC002")

	// Select all visible
	session.selectAllVisible()
	#expect(session.selectedCount == 4)

	// Filtering + reconcileSelection excludes hidden photos from export
	session.updateEdit(for: "DSC002", recordUndo: false) { $0.kept = true }
	session.filter = .kept
	#expect(session.items(for: .current).map(\.id) == ["DSC002"])
	let activeChanged = session.reconcileSelection()
	#expect(!activeChanged)
	#expect(session.selectedIDs == ["DSC002"])
}

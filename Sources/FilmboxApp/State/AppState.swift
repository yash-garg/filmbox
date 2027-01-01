@preconcurrency import CoreImage
import FilmboxCore
import Foundation
import Observation

enum InspectorTab: String, CaseIterable, Hashable {
	case look = "Look"
	case light = "Light"
	case crop = "Crop"
	case clean = "Clean"
	case info = "Info"
}

enum ExportPhase: Equatable {
	case configuring
	case exporting(completed: Int, total: Int, currentName: String)
	case finished(count: Int, totalBytes: Int64, destinationURL: URL, firstFileURL: URL?)
	case failed(String)
}

@MainActor
@Observable
final class AppState {
	// Core services
	let pipeline: ImagePipeline
	let cache: ThumbnailCache
	let updater = AppUpdater()

	// Workspace & session state
	var folderURL: URL?
	var session = PhotoSessionState()
	var recentFolders: [URL] = []
	var customLooks: [LookID] = []

	// UI state
	var activeTab: InspectorTab = .look
	var showFilmstrip: Bool = true
	var scrollToSelectionToken: Int = 0
	var spotBrushRadius: Double = 0.022
	var showOriginal: Bool = false
	var isPickingWhiteBalance: Bool = false
	var compositionGrid: CompositionGrid = .off
	var zoomScale: CGFloat = 1.0

	var isGridActive: Bool {
		compositionGrid != .off
	}

	func cycleCompositionGrid() {
		compositionGrid = compositionGrid.next
		if compositionGrid != .off {
			showTransientBanner("Grid · \(compositionGrid.displayName)")
		}
	}

	var isLoadingWorkingImage: Bool = false
	var showExportSheet: Bool = false
	var showPhotosPicker: Bool = false
	var showHistoryPopover: Bool = false
	var showResetAllConfirmation: Bool = false
	var errorBanner: String?

	// Preview & analysis state
	var currentBaseImage: CIImage?
	var currentSubjectMask: CIImage?
	var currentSubjectMaskPhotoID: String?
	var isGeneratingSubjectMask: Bool = false
	var currentDecodedAsRAW: Bool = false
	var currentOriginalBaseImage: CIImage?
	var currentBaseRAWLight: (exposure: Double, warmth: Double, tint: Double)?
	var currentRenderedImage: CIImage?
	var currentHistogram: HistogramData?
	var isDetectingHorizon: Bool = false
	var isAutoGrading: Bool = false
	var autoGradeStatus: String?
	var lookThumbnails: [LookID: CGImage] = [:]
	var lookThumbnailsPhotoID: String?

	// Export state
	var exportSettings = ExportSettings()
	var exportDestinationURL: URL?
	var formatEstimates: [ExportFormat: Int] = [:]
	var exportPhase: ExportPhase = .configuring

	// Managed background tasks (internal for domain extensions)
	var openTask: Task<Void, Never>?
	var refreshTask: Task<Void, Never>?
	var folderWatcher: FolderWatcher?
	var saveTask: Task<Void, Never>?
	var loadTask: Task<Void, Never>?
	var prefetchTask: Task<Void, Never>?
	var histogramTask: Task<Void, Never>?
	var autoGradeTask: Task<Void, Never>?
	var subjectMaskTask: Task<Void, Never>?
	var estimateTask: Task<Void, Never>?
	var lookThumbTask: Task<Void, Never>?
	var exportTask: Task<Void, Never>?

	// Interactive edit coalescing
	var dragUndoSnapshot: PhotoEdit?
	var pendingRAWReloadAfterDrag = false
	var hasUnsavedSidecarChanges = false

	static let recentFoldersKey = "Filmbox.recentFolders"

	init() {
		let pipeline = ImagePipeline()
		self.pipeline = pipeline
		cache = ThumbnailCache(pipeline: pipeline)
		recentFolders = Self.loadRecentFolders()
		customLooks = CustomLUTStore.listCustomLooks()
	}

	var allLooks: [LookID] {
		BuiltInLook.allCases.map { .builtIn($0) } + customLooks
	}

	var isZoomed: Bool {
		zoomScale > 1.01
	}

	var uneditedCount: Int {
		session.items.reduce(0) { $0 + (session.edit(for: $1.id).hasEdits ? 0 : 1) }
	}

	var currentEstimatedBytes: Int? {
		formatEstimates[exportSettings.format]
	}

	var defaultExportDirectory: URL? {
		folderURL?.appendingPathComponent("Exports", isDirectory: true)
	}

	var resolvedExportDirectory: URL? {
		exportDestinationURL ?? defaultExportDirectory
	}

	// MARK: - Zoom

	func zoomIn() {
		guard activeTab != .crop, activeTab != .clean else { return }
		zoomScale = min(5.0, (zoomScale * 1.35 * 100).rounded() / 100)
	}

	func zoomOut() {
		let next = (zoomScale / 1.35 * 100).rounded() / 100
		zoomScale = next <= 1.08 ? 1.0 : next
	}

	func resetZoom() {
		zoomScale = 1.0
	}

	func toggleZoom() {
		guard activeTab != .crop, activeTab != .clean else { return }
		zoomScale = isZoomed ? 1.0 : 2.2
	}

	// MARK: - Transient Feedback

	func checkForUpdates(userInitiated: Bool) {
		updater.checkForUpdates(userInitiated: userInitiated) { [weak self] in
			self?.showTransientBanner("Filmbox is up to date")
		}
	}

	func installAvailableUpdate() {
		updater.installAvailableUpdate { [weak self] in
			self?.flushPendingSidecarSave()
		}
	}

	func showTransientBanner(_ message: String) {
		errorBanner = message
		Task { [weak self] in
			try? await Task.sleep(for: .seconds(2))
			if self?.errorBanner == message {
				self?.errorBanner = nil
			}
		}
	}

	// MARK: - Edits, History & Versions

	func beginInteractiveEdit() {
		dragUndoSnapshot = session.currentEdit
		pendingRAWReloadAfterDrag = false
	}

	func endInteractiveEdit() {
		guard let id = session.selectedID, let snapshot = dragUndoSnapshot else { return }
		dragUndoSnapshot = nil
		session.commitUndoSnapshot(for: id, previous: snapshot)
		if pendingRAWReloadAfterDrag {
			pendingRAWReloadAfterDrag = false
			loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
		}
		scheduleSidecarSave()
		scheduleEstimateRefresh()
	}

	func updateCurrentEdit(recordUndo: Bool = true, reloadRAWIfNeeded: Bool = false, _ mutate: (inout PhotoEdit) -> Void) {
		guard let id = session.selectedID else { return }
		let before = session.edit(for: id)
		session.updateEdit(for: id, recordUndo: recordUndo, mutate)
		let after = session.edit(for: id)
		guard after != before else { return }

		let needsBaseReload = (before.hdrEnabled != after.hdrEnabled)
			|| (reloadRAWIfNeeded
				&& (session.selectedItem?.isRAW == true)
				&& (before.rawFlat != after.rawFlat
					|| before.light.exposure != after.light.exposure
					|| before.light.warmth != after.light.warmth
					|| before.light.tint != after.light.tint))

		if needsBaseReload {
			if dragUndoSnapshot != nil {
				pendingRAWReloadAfterDrag = true
				rerenderCurrentFromBase()
			} else {
				loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
			}
		} else {
			rerenderCurrentFromBase()
		}

		if recordUndo {
			scheduleSidecarSave()
			scheduleEstimateRefresh()
		}
	}

	func toggleKeep() {
		updateCurrentEdit(recordUndo: true) { $0.kept.toggle() }
	}

	func undo() {
		if session.undo() {
			loadSelectedPhoto(refreshLookThumbnails: false)
			scheduleSidecarSave()
			scheduleEstimateRefresh()
		}
	}

	func redo() {
		if session.redo() {
			loadSelectedPhoto(refreshLookThumbnails: false)
			scheduleSidecarSave()
			scheduleEstimateRefresh()
		}
	}

	func jumpToHistory(index: Int) {
		if session.jumpToHistory(index: index) {
			loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
			scheduleSidecarSave()
			scheduleEstimateRefresh()
		}
	}

	func saveVersion(name: String) {
		session.saveVersion(name: name)
		scheduleSidecarSave()
		showTransientBanner("Saved version")
	}

	func applyVersion(id: UUID) {
		if session.applyVersion(id: id) {
			loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
			scheduleSidecarSave()
			scheduleEstimateRefresh()
		}
	}

	func deleteVersion(id: UUID) {
		session.deleteVersion(id: id)
		scheduleSidecarSave()
	}

	func copyLook() {
		session.copyLookFromSelected()
	}

	func pasteLook() {
		session.pasteLookToSelected()
		loadSelectedPhoto(refreshLookThumbnails: false)
		scheduleSidecarSave()
		scheduleEstimateRefresh()
	}

	func resetLight() {
		updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { $0.light = .identity }
	}

	func resetCrop() {
		updateCurrentEdit(recordUndo: true) { $0.crop = .identity }
	}

	func resetAllEdits() {
		updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
			let kept = edit.kept
			let space = edit.colorSpace
			edit = .default
			edit.kept = kept
			edit.colorSpace = space
		}
		showTransientBanner("Reset all edits")
	}

	func resetAllPhotosInFolder() {
		let count = session.resetAllPhotos()
		guard count > 0 else { return }
		loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
		scheduleSidecarSave()
		scheduleEstimateRefresh()
		showTransientBanner("Reset edits on \(count) \(count == 1 ? "photo" : "photos")")
	}

	func rotateCCW() {
		updateCurrentEdit(recordUndo: true) { edit in
			edit.crop.quarterTurnsCCW = (edit.crop.quarterTurnsCCW + 1) % 4
			if edit.crop.aspect != .free {
				edit.crop.rect = .full
			}
		}
	}

	func flipHorizontal() {
		updateCurrentEdit(recordUndo: true) { $0.crop.flippedHorizontal.toggle() }
	}

	func addSpot(x: Double, y: Double) {
		let spot = SpotHeal(x: x, y: y, radius: spotBrushRadius)
		updateCurrentEdit(recordUndo: true) { $0.spots.append(spot) }
	}

	func removeSpot(id: UUID) {
		updateCurrentEdit(recordUndo: true) { $0.spots.removeAll { $0.id == id } }
	}

	func clearSpots() {
		updateCurrentEdit(recordUndo: true) { $0.spots.removeAll() }
	}

	func applySpotsToAllPhotos() {
		let count = session.applyCurrentSpotsToAll()
		if count > 0 {
			scheduleSidecarSave()
			errorBanner = "Applied \(session.currentEdit.spots.count) dust spot(s) to \(count) other photo(s)."
		}
	}
}

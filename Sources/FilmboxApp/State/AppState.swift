import AppKit
@preconcurrency import CoreImage
import Darwin
import FilmboxCore
import Foundation
import Observation
import UniformTypeIdentifiers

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

	// Folder & session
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
	var showGrid: Bool = false
	var zoomScale: CGFloat = 1.0
	var isLoadingWorkingImage: Bool = false
	var showExportSheet: Bool = false
	var showHistoryPopover: Bool = false
	var showResetAllConfirmation: Bool = false
	var errorBanner: String?

	var isZoomed: Bool {
		zoomScale > 1.01
	}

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

	// Rendered preview state
	var currentBaseImage: CIImage?
	var currentDecodedAsRAW: Bool = false
	var currentOriginalBaseImage: CIImage?
	var currentBaseRAWLight: (exposure: Double, warmth: Double, tint: Double)?
	var currentRenderedImage: CIImage?
	var currentHistogram: HistogramData?
	var isDetectingHorizon: Bool = false
	var isAutoGrading: Bool = false
	var autoGradeStatus: String?
	var lookThumbnails: [LookID: CGImage] = [:]

	// Export state
	var exportSettings = ExportSettings()
	var exportDestinationURL: URL?
	var formatEstimates: [ExportFormat: Int] = [:]
	var exportPhase: ExportPhase = .configuring

	// Private tasks
	private var openTask: Task<Void, Never>?
	private var refreshTask: Task<Void, Never>?
	private var folderWatcher: FolderWatcher?
	private var saveTask: Task<Void, Never>?
	private var loadTask: Task<Void, Never>?
	private var prefetchTask: Task<Void, Never>?
	private var histogramTask: Task<Void, Never>?
	private var autoGradeTask: Task<Void, Never>?
	private var estimateTask: Task<Void, Never>?
	private var lookThumbTask: Task<Void, Never>?
	private var exportTask: Task<Void, Never>?
	private var dragUndoSnapshot: PhotoEdit?
	private var pendingRAWReloadAfterDrag = false
	private var hasUnsavedSidecarChanges = false

	private static let recentFoldersKey = "Filmbox.recentFolders"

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

	var currentEstimatedBytes: Int? {
		formatEstimates[exportSettings.format]
	}

	var defaultExportDirectory: URL? {
		folderURL?.appendingPathComponent("Exports", isDirectory: true)
	}

	var resolvedExportDirectory: URL? {
		exportDestinationURL ?? defaultExportDirectory
	}

	// MARK: - Opening Folders & Drops

	func presentOpenFolderPanel() {
		let panel = NSOpenPanel()
		panel.canChooseFiles = true
		panel.canChooseDirectories = true
		panel.allowsMultipleSelection = true
		var types: [UTType] = [.folder, .jpeg, .heic]
		if let arw = UTType("com.sony.arw-raw-image") {
			types.append(arw)
		}
		panel.allowedContentTypes = types
		panel.prompt = "Open"
		panel.message = "Choose a Sony ARW/JPEG photo or a folder of photos"
		if panel.runModal() == .OK, !panel.urls.isEmpty {
			handleDroppedURLs(panel.urls)
		}
	}

	func handleDroppedURLs(_ urls: [URL]) {
		guard let target = FolderScanner.resolveDropTarget(urls: urls) else { return }
		openFolder(target.folderURL, selectStem: target.targetStem)
	}

	func openFolder(_ url: URL, selectStem: String? = nil) {
		flushPendingSidecarSave()
		openTask?.cancel()
		refreshTask?.cancel()
		autoGradeTask?.cancel()
		isAutoGrading = false
		autoGradeStatus = nil
		folderWatcher?.stop()
		folderWatcher = nil
		loadTask?.cancel()
		prefetchTask?.cancel()
		errorBanner = nil

		openTask = Task { [weak self] in
			guard let self else { return }
			do {
				let (result, loadStatus) = try await Task.detached(priority: .userInitiated) {
					let scanned = try FolderScanner.scan(folderURL: url, initialSelectionStem: selectStem)
					let status = SidecarStore.loadWithStatus(from: scanned.folderURL)
					return (scanned, status)
				}.value
				guard !Task.isCancelled else { return }

				folderURL = result.folderURL
				exportDestinationURL = result.folderURL.appendingPathComponent("Exports", isDirectory: true)
				session = PhotoSessionState(
					items: result.items,
					edits: loadStatus.edits,
					histories: loadStatus.histories,
					selectedID: result.initialSelectionID
				)
				showOriginal = false
				zoomScale = 1.0
				currentBaseImage = nil
				currentOriginalBaseImage = nil
				currentBaseRAWLight = nil

				if let backup = loadStatus.corruptBackupURL {
					errorBanner = "Previous edits file was unreadable and backed up to \(backup.lastPathComponent)."
				} else if result.items.isEmpty {
					errorBanner = "No Sony ARW, JPEG, or HEIC photos found in \(result.folderURL.lastPathComponent)."
				}

				recordRecentFolder(result.folderURL)
				startWatchingFolder(result.folderURL)
				scrollToSelectionToken += 1
				await cache.clear()
				loadSelectedPhoto()
			} catch {
				guard !Task.isCancelled else { return }
				errorBanner = "Could not open folder: \(error.localizedDescription)"
			}
		}
	}

	private func startWatchingFolder(_ url: URL) {
		folderWatcher?.stop()
		folderWatcher = FolderWatcher(url: url) { [weak self] in
			Task { @MainActor in
				self?.scheduleFolderRefresh()
			}
		}
	}

	private func scheduleFolderRefresh() {
		refreshTask?.cancel()
		guard let folder = folderURL else { return }
		refreshTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(450))
			guard !Task.isCancelled, let self, folderURL == folder, let scanned = try? await Task.detached(priority: .utility, operation: {
				try FolderScanner.scan(folderURL: folder)
			}).value, !Task.isCancelled, folderURL == folder else { return }

			let oldIDs = Set(session.items.map(\.id))
			let newIDs = Set(scanned.items.map(\.id))
			guard scanned.items != session.items else { return }

			let addedCount = newIDs.subtracting(oldIDs).count
			let previousSelection = session.selectedID
			session.items = scanned.items

			if let prev = previousSelection, newIDs.contains(prev) {
				session.selectedID = prev
			} else {
				session.selectedID = scanned.items.first?.id
				loadSelectedPhoto()
			}

			if addedCount > 0 {
				errorBanner = "\(addedCount) new \(addedCount == 1 ? "photo" : "photos") added to folder."
			}
		}
	}

	// MARK: - Selection & Navigation

	func selectPhoto(id: String) {
		guard session.selectedID != id else { return }
		session.selectedID = id
		showOriginal = false
		loadSelectedPhoto()
	}

	func selectNext() {
		session.selectNext()
		scrollToSelectionToken += 1
		showOriginal = false
		loadSelectedPhoto()
	}

	func selectPrevious() {
		session.selectPrevious()
		scrollToSelectionToken += 1
		showOriginal = false
		loadSelectedPhoto()
	}

	func setFilterKeptOnly(_ keptOnly: Bool) {
		session.filterKeptOnly = keptOnly
		if let selectedID = session.selectedID,
		   !session.visibleItems.contains(where: { $0.id == selectedID })
		{
			session.selectedID = session.visibleItems.first?.id
			loadSelectedPhoto()
		}
	}

	// MARK: - Editing & Undo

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
				// During active drag: fast GPU delta preview on existing base, full CIRAWFilter decode on drag end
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

	var uneditedCount: Int {
		session.items.reduce(0) { $0 + (session.edit(for: $1.id).hasEdits ? 0 : 1) }
	}

	func autoGradeCurrentPhoto() {
		guard !isAutoGrading, let item = session.selectedItem else { return }
		let cache = cache
		let pipeline = pipeline
		isAutoGrading = true
		autoGradeStatus = "Analyzing…"

		autoGradeTask?.cancel()
		autoGradeTask = Task { [weak self] in
			let result: AutoGradeResult? = await Task.detached(priority: .userInitiated) {
				guard let thumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 512) else {
					return nil
				}
				return AutoGrader.analyze(cgImage: thumb, context: pipeline.context)
			}.value
			guard !Task.isCancelled, let self else { return }
			isAutoGrading = false
			autoGradeStatus = nil
			guard let result else {
				showTransientBanner("Could not analyze photo.")
				return
			}
			updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
				edit.look = .builtIn(result.look)
				edit.lookStrength = result.lookStrength
				edit.grain = result.grain
				edit.light = result.light
			}
			showTransientBanner("\(result.sceneLabel) · Applied \(result.look.displayName)")
		}
	}

	func autoGradeUneditedFolder() {
		guard !isAutoGrading else { return }
		let targets = session.items.filter { !session.edit(for: $0.id).hasEdits }
		guard !targets.isEmpty else {
			showTransientBanner("All photos already have edits.")
			return
		}
		let cache = cache
		let pipeline = pipeline
		isAutoGrading = true
		autoGradeStatus = "Auto-grading 0 / \(targets.count)…"

		autoGradeTask?.cancel()
		autoGradeTask = Task { [weak self] in
			var graded = 0
			for (idx, item) in targets.enumerated() {
				if Task.isCancelled { break }
				self?.autoGradeStatus = "Auto-grading \(idx + 1) / \(targets.count)…"
				let result: AutoGradeResult? = await Task.detached(priority: .userInitiated) {
					guard let thumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 512) else {
						return nil
					}
					return AutoGrader.analyze(cgImage: thumb, context: pipeline.context)
				}.value
				guard !Task.isCancelled, let self else { return }
				if let result {
					session.updateEdit(for: item.id, recordUndo: true) { edit in
						edit.look = .builtIn(result.look)
						edit.lookStrength = result.lookStrength
						edit.grain = result.grain
						edit.light = result.light
					}
					graded += 1
					if session.selectedID == item.id {
						loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
					}
				}
			}
			guard let self else { return }
			isAutoGrading = false
			autoGradeStatus = nil
			if graded > 0 {
				scheduleSidecarSave()
				scheduleEstimateRefresh()
				showTransientBanner("Auto-graded \(graded) \(graded == 1 ? "photo" : "photos")")
			}
		}
	}

	func copyLook() {
		session.copyLookFromSelected()
	}

	func copyEditedPhotoToClipboard() {
		guard let item = session.selectedItem else { return }
		let edit = session.edit(for: item.id)
		let pipeline = pipeline

		Task { [weak self] in
			let jpegData = await Task.detached(priority: .userInitiated) {
				pipeline.renderClipboardJPEGData(for: item, edit: edit, maxLongEdge: 2400)
			}.value
			guard let self else { return }
			guard let jpegData, let nsImage = NSImage(data: jpegData) else {
				errorBanner = "Could not copy photo to clipboard."
				return
			}
			let pb = NSPasteboard.general
			pb.clearContents()
			pb.writeObjects([nsImage])
			pb.setData(jpegData, forType: NSPasteboard.PasteboardType(UTType.jpeg.identifier))
			showTransientBanner("Copied \(item.stem) to clipboard")
		}
	}

	private func showTransientBanner(_ message: String) {
		errorBanner = message
		Task { [weak self] in
			try? await Task.sleep(for: .seconds(2))
			if self?.errorBanner == message {
				self?.errorBanner = nil
			}
		}
	}

	func pasteLook() {
		session.pasteLookToSelected()
		loadSelectedPhoto(refreshLookThumbnails: false)
		scheduleSidecarSave()
		scheduleEstimateRefresh()
	}

	func resetLight() {
		updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) {
			$0.light = .identity
		}
	}

	func resetCrop() {
		updateCurrentEdit(recordUndo: true) {
			$0.crop = .identity
		}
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

	func autoStraightenHorizon() {
		guard !isDetectingHorizon, let base = currentBaseImage, let item = session.selectedItem else { return }
		// Render without straighten so Vision measures the true un-straightened horizon
		var editNoStraighten = session.edit(for: item.id)
		editNoStraighten.crop.straightenDegrees = 0
		let imageForVision = pipeline.render(baseImage: base, isRAW: currentDecodedAsRAW, edit: editNoStraighten, applyCrop: false)
		let box = WorkingImageResult(image: imageForVision, decodedAsRAW: false)
		let pipeline = pipeline
		isDetectingHorizon = true

		Task { [weak self] in
			let detected = await Task.detached(priority: .userInitiated) {
				ImageAnalyzer.detectHorizonAngleDegrees(from: box.image, context: pipeline.context)
			}.value
			guard let self else { return }
			isDetectingHorizon = false
			if let angle = detected {
				updateCurrentEdit(recordUndo: true) { $0.crop.straightenDegrees = angle }
			} else {
				errorBanner = "No clear horizon detected on this photo."
			}
		}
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
		updateCurrentEdit(recordUndo: true) {
			$0.crop.flippedHorizontal.toggle()
		}
	}

	func addSpot(x: Double, y: Double) {
		let spot = SpotHeal(x: x, y: y, radius: spotBrushRadius)
		updateCurrentEdit(recordUndo: true) {
			$0.spots.append(spot)
		}
	}

	func removeSpot(id: UUID) {
		updateCurrentEdit(recordUndo: true) {
			$0.spots.removeAll { $0.id == id }
		}
	}

	func clearSpots() {
		updateCurrentEdit(recordUndo: true) {
			$0.spots.removeAll()
		}
	}

	func applySpotsToAllPhotos() {
		let count = session.applyCurrentSpotsToAll()
		if count > 0 {
			scheduleSidecarSave()
			errorBanner = "Applied \(session.currentEdit.spots.count) dust spot(s) to \(count) other photo(s)."
		}
	}

	// MARK: - Custom LUT Import

	func presentImportCubePanel() {
		let panel = NSOpenPanel()
		panel.canChooseFiles = true
		panel.canChooseDirectories = false
		panel.allowsMultipleSelection = false
		panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
		panel.prompt = "Import LUT"
		if panel.runModal() == .OK, let url = panel.url {
			do {
				let imported = try CustomLUTStore.importCube(from: url)
				if case let .custom(_, fileName) = imported {
					pipeline.invalidateCustomCubeCache(fileName: fileName)
				}
				customLooks = CustomLUTStore.listCustomLooks()
				updateCurrentEdit(recordUndo: true) { $0.look = imported }
				refreshLookThumbnails()
			} catch {
				errorBanner = "Could not import LUT: \(error.localizedDescription)"
			}
		}
	}

	func presentExportCubePanel() {
		let currentLook = session.currentEdit.look
		let cube: ColorCube? = switch currentLook {
		case let .builtIn(builtIn):
			FujifilmLUTs.cube(for: builtIn)
		case let .custom(_, fileName):
			try? CustomLUTStore.loadCube(fileName: fileName)
		}
		guard let cube else { return }

		let panel = NSSavePanel()
		panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
		let safeName = currentLook.displayName
			.replacingOccurrences(of: " ", with: "_")
			.replacingOccurrences(of: "+", with: "Plus")
		panel.nameFieldStringValue = "\(safeName).cube"
		panel.prompt = "Export LUT"
		if panel.runModal() == .OK, let url = panel.url {
			do {
				try CubeExporter.write(cube, to: url)
				showTransientBanner("Exported \(url.lastPathComponent)")
			} catch {
				errorBanner = "Could not export LUT: \(error.localizedDescription)"
			}
		}
	}

	// MARK: - Rendering & Prefetch

	func setShowOriginal(_ showing: Bool) {
		guard showOriginal != showing else { return }
		showOriginal = showing
		if showOriginal,
		   let item = session.selectedItem,
		   item.isRAW,
		   currentOriginalBaseImage == nil
		{
			let cache = cache
			Task { [weak self] in
				guard let self else { return }
				let orig = await cache.workingImageWithStatus(for: item, edit: .default, maxLongEdge: 2048)?.image
				guard session.selectedID == item.id else { return }
				currentOriginalBaseImage = orig
				rerenderCurrentFromBase()
			}
		} else {
			rerenderCurrentFromBase()
		}
	}

	func toggleShowOriginal() {
		setShowOriginal(!showOriginal)
	}

	func loadSelectedPhoto(refreshLookThumbnails shouldRefreshThumbs: Bool = true, prefetch shouldPrefetch: Bool = true) {
		loadTask?.cancel()
		guard let item = session.selectedItem else {
			currentBaseImage = nil
			currentOriginalBaseImage = nil
			currentBaseRAWLight = nil
			currentRenderedImage = nil
			isLoadingWorkingImage = false
			return
		}
		let edit = session.edit(for: item.id)
		isLoadingWorkingImage = true

		loadTask = Task { [weak self] in
			guard let self else { return }
			let loaded = await cache.workingImageWithStatus(for: item, edit: edit, maxLongEdge: 2048)
			guard !Task.isCancelled else { return }
			currentBaseImage = loaded?.image
			currentDecodedAsRAW = loaded?.decodedAsRAW ?? false
			if currentDecodedAsRAW {
				currentBaseRAWLight = (edit.light.exposure, edit.light.warmth, edit.light.tint)
				if !edit.rawFlat, edit.light.exposure == 0, edit.light.warmth == 0, edit.light.tint == 0 {
					currentOriginalBaseImage = loaded?.image
				} else {
					currentOriginalBaseImage = nil
				}
			} else {
				currentBaseRAWLight = nil
				currentOriginalBaseImage = loaded?.image
			}
			isLoadingWorkingImage = false
			rerenderCurrentFromBase()
			if shouldRefreshThumbs {
				refreshLookThumbnails()
			}
			scheduleEstimateRefresh()
			if shouldPrefetch {
				prefetchNeighbors(around: item.id)
			}
		}
	}

	func rerenderCurrentFromBase() {
		guard let base = currentBaseImage, let item = session.selectedItem else {
			currentRenderedImage = nil
			return
		}
		let applyCrop = activeTab != .crop && activeTab != .clean
		if showOriginal {
			let origBase = currentOriginalBaseImage ?? base
			currentRenderedImage = pipeline.render(baseImage: origBase, isRAW: false, edit: .default, applyCrop: applyCrop)
		} else {
			var edit = session.edit(for: item.id)
			if item.isRAW, let baked = currentBaseRAWLight {
				// Apply any interactive delta on top of the baked CIRAWFilter base
				let dExp = edit.light.exposure - baked.exposure
				let dWarmth = edit.light.warmth - baked.warmth
				let dTint = edit.light.tint - baked.tint
				if abs(dExp) > 0.001 || abs(dWarmth) > 0.01 || abs(dTint) > 0.01 {
					edit.light.exposure = dExp
					edit.light.warmth = dWarmth
					edit.light.tint = dTint
					currentRenderedImage = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: applyCrop)
				} else {
					currentRenderedImage = pipeline.render(baseImage: base, isRAW: true, edit: edit, applyCrop: applyCrop)
				}
			} else {
				currentRenderedImage = pipeline.render(baseImage: base, isRAW: item.isRAW, edit: edit, applyCrop: applyCrop)
			}
		}
		if activeTab == .look {
			scheduleHistogramRefresh()
		}
	}

	func scheduleHistogramRefresh() {
		histogramTask?.cancel()
		guard let rendered = currentRenderedImage else {
			currentHistogram = nil
			return
		}
		let box = WorkingImageResult(image: rendered, decodedAsRAW: false)
		let pipeline = pipeline
		histogramTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(60))
			guard !Task.isCancelled else { return }
			let hist = await Task.detached(priority: .utility) {
				ImageAnalyzer.computeHistogram(from: box.image, context: pipeline.context)
			}.value
			guard !Task.isCancelled, let self else { return }
			currentHistogram = hist
		}
	}

	private func prefetchNeighbors(around id: String) {
		prefetchTask?.cancel()
		let list = session.visibleItems
		guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
		let neighborIndices = [idx + 1, idx - 1, idx + 2].filter { $0 >= 0 && $0 < list.count }
		let neighbors = neighborIndices.map { (list[$0], session.edit(for: list[$0].id)) }
		let cache = cache
		prefetchTask = Task.detached(priority: .utility) {
			for (item, edit) in neighbors {
				if Task.isCancelled { return }
				await cache.prefetchWorkingImage(for: item, edit: edit, maxLongEdge: 2048)
			}
		}
	}

	func refreshLookThumbnails() {
		lookThumbTask?.cancel()
		guard let item = session.selectedItem else {
			lookThumbnails = [:]
			return
		}
		let looks = allLooks
		let pipeline = pipeline
		let cache = cache

		lookThumbTask = Task { [weak self] in
			let finalMap = await Task.detached(priority: .userInitiated) {
				guard let cgThumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 220) else {
					return [LookID: CGImage]()
				}
				let baseCI = CIImage(cgImage: cgThumb)
				var result: [LookID: CGImage] = [:]
				for look in looks {
					if Task.isCancelled { return result }
					if let rendered = pipeline.renderThumbnailCGImage(baseImage: baseCI, look: look) {
						result[look] = rendered
					}
				}
				return result
			}.value
			guard !Task.isCancelled, let self else { return }
			lookThumbnails = finalMap
		}
	}

	func scheduleEstimateRefresh() {
		estimateTask?.cancel()
		guard let item = session.selectedItem else {
			formatEstimates = [:]
			return
		}
		let edit = session.edit(for: item.id)
		let settings = exportSettings
		let pipeline = pipeline

		estimateTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(160))
			guard !Task.isCancelled else { return }
			let finalMap = await Task.detached(priority: .utility) {
				pipeline.estimateExportBytesByFormat(for: item, edit: edit, settings: settings)
			}.value
			guard !Task.isCancelled, let self else { return }
			formatEstimates = finalMap
		}
	}

	// MARK: - Export

	func openExportSheet() {
		exportPhase = .configuring
		showExportSheet = true
		scheduleEstimateRefresh()
	}

	func chooseExportDirectory() {
		let panel = NSOpenPanel()
		panel.canChooseFiles = false
		panel.canChooseDirectories = true
		panel.canCreateDirectories = true
		panel.allowsMultipleSelection = false
		panel.prompt = "Save Here"
		if let current = resolvedExportDirectory {
			panel.directoryURL = current
		}
		if panel.runModal() == .OK, let url = panel.url {
			exportDestinationURL = url
		}
	}

	func startExport() {
		guard let destination = resolvedExportDirectory else { return }
		let itemsToExport = session.items(for: exportSettings.scope)
		guard !itemsToExport.isEmpty else { return }

		let pairs = itemsToExport.map { ($0, session.edit(for: $0.id)) }
		let settings = exportSettings
		let pipeline = pipeline

		exportPhase = .exporting(completed: 0, total: pairs.count, currentName: pairs[0].0.stem)

		exportTask?.cancel()
		exportTask = Task { [weak self] in
			var totalBytes: Int64 = 0
			var firstFile: URL?
			var completed = 0

			for (item, edit) in pairs {
				if Task.isCancelled {
					self?.exportPhase = .configuring
					return
				}
				self?.exportPhase = .exporting(completed: completed, total: pairs.count, currentName: item.stem)
				do {
					let outURL = try await Task.detached(priority: .userInitiated) {
						try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: destination)
					}.value
					if firstFile == nil { firstFile = outURL }
					if let attrs = try? FileManager.default.attributesOfItem(atPath: outURL.path),
					   let size = attrs[.size] as? Int64
					{
						totalBytes += size
					}
					completed += 1
				} catch {
					self?.exportPhase = .failed("Export failed on \(item.stem): \(error.localizedDescription)")
					return
				}
			}

			self?.exportPhase = .finished(count: completed, totalBytes: totalBytes, destinationURL: destination, firstFileURL: firstFile)
		}
	}

	func cancelExport() {
		exportTask?.cancel()
		exportTask = nil
		exportPhase = .configuring
	}

	func revealExportedInFinder(url: URL) {
		NSWorkspace.shared.activateFileViewerSelecting([url])
	}

	// MARK: - Persistence

	func flushPendingSidecarSave() {
		saveTask?.cancel()
		saveTask = nil
		guard hasUnsavedSidecarChanges, let folder = folderURL else { return }
		hasUnsavedSidecarChanges = false
		try? SidecarStore.save(session.edits, histories: session.histories, to: folder)
	}

	private func scheduleSidecarSave() {
		saveTask?.cancel()
		guard let folder = folderURL else { return }
		hasUnsavedSidecarChanges = true
		let editsSnapshot = session.edits
		let historiesSnapshot = session.histories
		saveTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(300))
			guard !Task.isCancelled else { return }
			await Task.detached(priority: .utility) {
				try? SidecarStore.save(editsSnapshot, histories: historiesSnapshot, to: folder)
			}.value
			guard !Task.isCancelled else { return }
			self?.hasUnsavedSidecarChanges = false
		}
	}

	private func recordRecentFolder(_ url: URL) {
		var list = recentFolders.filter { $0.standardizedFileURL != url.standardizedFileURL }
		list.insert(url.standardizedFileURL, at: 0)
		if list.count > 6 { list = Array(list.prefix(6)) }
		recentFolders = list
		UserDefaults.standard.set(list.map(\.path), forKey: Self.recentFoldersKey)
	}

	private static func loadRecentFolders() -> [URL] {
		let paths = UserDefaults.standard.stringArray(forKey: recentFoldersKey) ?? []
		return paths.compactMap { path -> URL? in
			var isDir: ObjCBool = false
			guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
				return nil
			}
			return URL(fileURLWithPath: path)
		}
	}
}

private final class FolderWatcher: @unchecked Sendable {
	private var source: DispatchSourceFileSystemObject?
	private var fileDescriptor: Int32 = -1

	init?(url: URL, onChange: @escaping @Sendable () -> Void) {
		let fd = open(url.path, O_EVTONLY)
		guard fd >= 0 else { return nil }
		fileDescriptor = fd

		let src = DispatchSource.makeFileSystemObjectSource(
			fileDescriptor: fd,
			eventMask: [.write, .rename, .delete],
			queue: DispatchQueue.global(qos: .utility)
		)
		src.setEventHandler(handler: onChange)
		src.setCancelHandler {
			close(fd)
		}
		source = src
		src.resume()
	}

	func stop() {
		source?.cancel()
		source = nil
		fileDescriptor = -1
	}

	deinit {
		stop()
	}
}

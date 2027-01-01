import FilmboxCore
import Foundation
import PhotosUI
import SwiftUI

extension AppState {
	// MARK: - Opening Folders, Photos Library & Drops

	func presentOpenFolderPanel() {
		if let urls = SystemPanels.pickPhotosOrFolder() {
			handleDroppedURLs(urls)
		}
	}

	func presentPhotosPicker() {
		showPhotosPicker = true
	}

	func importFromPhotosLibrary(_ items: [PhotosPickerItem]) {
		guard !items.isEmpty else { return }
		showTransientBanner("Importing \(items.count) \(items.count == 1 ? "photo" : "photos") from Photos…")
		Task { [weak self] in
			do {
				guard let folder = try await PhotosLibraryImporter.importSelection(items) else {
					self?.errorBanner = "Could not import selected photos from Photos library."
					return
				}
				self?.openFolder(folder)
			} catch {
				FilmboxLog.workspace.error("Photos import failed: \(error.localizedDescription, privacy: .public)")
				self?.errorBanner = "Photos import failed: \(error.localizedDescription)"
			}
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
					FilmboxLog.workspace.warning("Backed up corrupt sidecar to \(backup.lastPathComponent, privacy: .public)")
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
				FilmboxLog.workspace.error("Failed to open folder: \(error.localizedDescription, privacy: .public)")
				errorBanner = "Could not open folder: \(error.localizedDescription)"
			}
		}
	}

	// MARK: - Selection & Filtering

	func selectPhoto(id: String) {
		let activeChanged = session.selectedID != id
		session.selectSingle(id: id)
		if activeChanged {
			showOriginal = false
			loadSelectedPhoto()
		}
	}

	func togglePhotoSelection(id: String) {
		let previousActive = session.selectedID
		session.toggleSelection(id: id)
		if session.selectedID != previousActive {
			showOriginal = false
			loadSelectedPhoto()
		}
	}

	func selectPhotoRange(to id: String) {
		let previousActive = session.selectedID
		session.selectRange(to: id)
		if session.selectedID != previousActive {
			showOriginal = false
			loadSelectedPhoto()
		}
	}

	func selectAllVisiblePhotos() {
		session.selectAllVisible()
	}

	func clearMultiSelection() {
		session.clearMultiSelection()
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

	func setFilter(_ filter: PhotoFilter) {
		session.filter = filter
		let visibleSet = Set(session.visibleItems.map(\.id))
		session.selectedIDs = session.selectedIDs.intersection(visibleSet)
		if let selectedID = session.selectedID,
		   !visibleSet.contains(selectedID)
		{
			if let firstID = session.visibleItems.first?.id {
				session.selectSingle(id: firstID)
			} else {
				session.selectedID = nil
				session.selectedIDs = []
			}
			loadSelectedPhoto()
		} else if let selectedID = session.selectedID, session.selectedIDs.isEmpty {
			session.selectedIDs = [selectedID]
		}
	}

	// MARK: - Folder Watcher

	func startWatchingFolder(_ url: URL) {
		folderWatcher?.stop()
		folderWatcher = FolderWatcher(url: url) { [weak self] in
			Task { @MainActor in
				self?.scheduleFolderRefresh()
			}
		}
	}

	func scheduleFolderRefresh() {
		refreshTask?.cancel()
		guard let folder = folderURL else { return }
		refreshTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(450))
			guard !Task.isCancelled, let self, folderURL == folder else { return }

			do {
				let scanned = try await Task.detached(priority: .utility) {
					try FolderScanner.scan(folderURL: folder)
				}.value
				guard !Task.isCancelled, folderURL == folder else { return }

				let oldIDs = Set(session.items.map(\.id))
				let newIDs = Set(scanned.items.map(\.id))
				guard scanned.items != session.items else { return }

				let addedCount = newIDs.subtracting(oldIDs).count
				let previousSelection = session.selectedID
				session.items = scanned.items
				session.selectedIDs = session.selectedIDs.intersection(newIDs)

				if let prev = previousSelection, newIDs.contains(prev) {
					session.selectedID = prev
					if session.selectedIDs.isEmpty {
						session.selectedIDs = [prev]
					}
				} else {
					if let firstID = scanned.items.first?.id {
						session.selectSingle(id: firstID)
					} else {
						session.selectedID = nil
						session.selectedIDs = []
					}
					loadSelectedPhoto()
				}

				if addedCount > 0 {
					showTransientBanner("\(addedCount) new \(addedCount == 1 ? "photo" : "photos") added to folder.")
				}
			} catch {
				FilmboxLog.workspace.error("Folder refresh failed: \(error.localizedDescription, privacy: .public)")
			}
		}
	}

	// MARK: - Sidecar & Recent Folders Persistence

	func flushPendingSidecarSave() {
		saveTask?.cancel()
		saveTask = nil
		guard hasUnsavedSidecarChanges, let folder = folderURL else { return }
		hasUnsavedSidecarChanges = false
		do {
			try SidecarStore.save(session.edits, histories: session.histories, to: folder)
		} catch {
			FilmboxLog.workspace.error("Sidecar flush failed: \(error.localizedDescription, privacy: .public)")
		}
	}

	func scheduleSidecarSave() {
		saveTask?.cancel()
		guard let folder = folderURL else { return }
		hasUnsavedSidecarChanges = true
		let editsSnapshot = session.edits
		let historiesSnapshot = session.histories
		saveTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(300))
			guard !Task.isCancelled else { return }
			await Task.detached(priority: .utility) {
				do {
					try SidecarStore.save(editsSnapshot, histories: historiesSnapshot, to: folder)
				} catch {
					FilmboxLog.workspace.error("Sidecar save failed: \(error.localizedDescription, privacy: .public)")
				}
			}.value
			guard !Task.isCancelled else { return }
			self?.hasUnsavedSidecarChanges = false
		}
	}

	func recordRecentFolder(_ url: URL) {
		var list = recentFolders.filter { $0.standardizedFileURL != url.standardizedFileURL }
		list.insert(url.standardizedFileURL, at: 0)
		if list.count > 6 { list = Array(list.prefix(6)) }
		recentFolders = list
		UserDefaults.standard.set(list.map(\.path), forKey: Self.recentFoldersKey)
	}

	static func loadRecentFolders() -> [URL] {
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

@preconcurrency import CoreImage
import FilmboxCore
import Foundation

extension AppState {
	// MARK: - Before / After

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

	// MARK: - Working Image Load & Render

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

	// MARK: - Histogram, Prefetch & Look Thumbnails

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

	func prefetchNeighbors(around id: String) {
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
}

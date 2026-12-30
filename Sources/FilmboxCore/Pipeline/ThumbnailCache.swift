import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import ImageIO

public struct WorkingImageResult: @unchecked Sendable {
	public let image: CIImage
	public let decodedAsRAW: Bool

	public init(image: CIImage, decodedAsRAW: Bool) {
		self.image = image
		self.decodedAsRAW = decodedAsRAW
	}
}

public actor ThumbnailCache {
	private struct WorkingKey: Hashable {
		let itemID: String
		let maxLongEdge: Int
		let rawFlat: Bool
		let hdrEnabled: Bool
		let rawExposureBucket: Int
		let rawWarmthBucket: Int
		let rawTintBucket: Int
	}

	private var filmstripCache: [String: CGImage] = [:]
	private var filmstripOrder: [String] = []
	private let maxFilmstripEntries = 400

	private var workingCache: [WorkingKey: WorkingImageResult] = [:]
	private var workingOrder: [WorkingKey] = []
	private let maxWorkingEntries = 6

	private nonisolated let pipeline: ImagePipeline

	public init(pipeline: ImagePipeline) {
		self.pipeline = pipeline
	}

	// MARK: - Non-blocking Public API (decode runs off-actor concurrently)

	public nonisolated func filmstripThumbnail(for item: PhotoItem, maxPixelSize: Int = 200) async -> CGImage? {
		let cacheKey = "\(item.sourceURL.path)#\(maxPixelSize)"
		if let cached = await cachedFilmstrip(forKey: cacheKey) {
			return cached
		}
		let thumbURL = item.pairedJPEGURL ?? item.sourceURL
		let image = await Task.detached(priority: .userInitiated) {
			Self.extractFastThumbnail(from: thumbURL, maxPixelSize: maxPixelSize)
		}.value
		if let image {
			await storeFilmstrip(image, forKey: cacheKey)
		}
		return image
	}

	/// Fast (~4 ms) embedded JPEG preview for instant first-paint on Sony .ARW files
	/// before full 16-bit CIRAWFilter demosaicing completes.
	public nonisolated func fastPreviewImage(for item: PhotoItem, maxPixelSize: Int = 1600) async -> WorkingImageResult? {
		let thumbURL = item.pairedJPEGURL ?? item.sourceURL
		let cgImage = await Task.detached(priority: .userInitiated) {
			Self.extractFastThumbnail(from: thumbURL, maxPixelSize: maxPixelSize)
		}.value
		guard let cgImage else { return nil }
		return WorkingImageResult(image: CIImage(cgImage: cgImage), decodedAsRAW: false)
	}

	public nonisolated func cachedWorkingImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2048) async -> WorkingImageResult? {
		let key = Self.makeWorkingKey(for: item, edit: edit, maxLongEdge: maxLongEdge)
		return await lookupWorking(forKey: key)
	}

	public nonisolated func workingImageWithStatus(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2048) async -> WorkingImageResult? {
		let key = Self.makeWorkingKey(for: item, edit: edit, maxLongEdge: maxLongEdge)
		if let cached = await lookupWorking(forKey: key) {
			return cached
		}

		let pipeline = pipeline
		let loaded: WorkingImageResult? = await Task.detached(priority: .userInitiated) {
			pipeline.loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)
				.map { WorkingImageResult(image: $0.image, decodedAsRAW: $0.decodedAsRAW) }
		}.value

		if let loaded {
			await storeWorking(loaded, forKey: key)
		}
		return loaded
	}

	public nonisolated func prefetchWorkingImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2048) async {
		_ = await workingImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)
	}

	public func clear() {
		filmstripCache.removeAll()
		filmstripOrder.removeAll()
		workingCache.removeAll()
		workingOrder.removeAll()
	}

	// MARK: - Actor-Isolated Fast LRU Storage (<0.01 ms)

	private func cachedFilmstrip(forKey key: String) -> CGImage? {
		filmstripCache[key]
	}

	private func storeFilmstrip(_ image: CGImage, forKey key: String) {
		filmstripCache[key] = image
		filmstripOrder.removeAll { $0 == key }
		filmstripOrder.append(key)
		if filmstripOrder.count > maxFilmstripEntries {
			let oldest = filmstripOrder.removeFirst()
			filmstripCache.removeValue(forKey: oldest)
		}
	}

	private func lookupWorking(forKey key: WorkingKey) -> WorkingImageResult? {
		workingCache[key]
	}

	private func storeWorking(_ result: WorkingImageResult, forKey key: WorkingKey) {
		workingCache[key] = result
		workingOrder.removeAll { $0 == key }
		workingOrder.append(key)
		if workingOrder.count > maxWorkingEntries {
			let oldest = workingOrder.removeFirst()
			workingCache.removeValue(forKey: oldest)
		}
	}

	private static func makeWorkingKey(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int) -> WorkingKey {
		WorkingKey(
			itemID: item.id,
			maxLongEdge: maxLongEdge,
			rawFlat: item.isRAW ? edit.rawFlat : false,
			hdrEnabled: edit.hdrEnabled,
			rawExposureBucket: item.isRAW ? Int((edit.light.exposure * 100).rounded()) : 0,
			rawWarmthBucket: item.isRAW ? Int((edit.light.warmth * 10).rounded()) : 0,
			rawTintBucket: item.isRAW ? Int((edit.light.tint * 10).rounded()) : 0
		)
	}

	private static func extractFastThumbnail(from url: URL, maxPixelSize: Int) -> CGImage? {
		guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
			return nil
		}
		let options: [CFString: Any] = [
			kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
			kCGImageSourceCreateThumbnailWithTransform: true,
			kCGImageSourceShouldCacheImmediately: true,
			kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
		]
		return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
	}
}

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

	private let pipeline: ImagePipeline

	public init(pipeline: ImagePipeline) {
		self.pipeline = pipeline
	}

	public func filmstripThumbnail(for item: PhotoItem, maxPixelSize: Int = 200) async -> CGImage? {
		if let cached = filmstripCache[item.id] {
			return cached
		}
		// Prefer paired JPEG for instant thumbnail decoding when available
		let thumbURL = item.pairedJPEGURL ?? item.sourceURL
		let image = Self.extractFastThumbnail(from: thumbURL, maxPixelSize: maxPixelSize)
		if let image {
			filmstripCache[item.id] = image
			filmstripOrder.append(item.id)
			if filmstripOrder.count > maxFilmstripEntries {
				let oldest = filmstripOrder.removeFirst()
				filmstripCache.removeValue(forKey: oldest)
			}
		}
		return image
	}

	public func workingImageWithStatus(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2048) async -> WorkingImageResult? {
		let key = WorkingKey(
			itemID: item.id,
			maxLongEdge: maxLongEdge,
			rawFlat: item.isRAW ? edit.rawFlat : false,
			hdrEnabled: edit.hdrEnabled,
			rawExposureBucket: item.isRAW ? Int((edit.light.exposure * 100).rounded()) : 0,
			rawWarmthBucket: item.isRAW ? Int((edit.light.warmth * 10).rounded()) : 0,
			rawTintBucket: item.isRAW ? Int((edit.light.tint * 10).rounded()) : 0
		)

		if let cached = workingCache[key] {
			return cached
		}

		let loaded = pipeline.loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)
			.map { WorkingImageResult(image: $0.image, decodedAsRAW: $0.decodedAsRAW) }
		if let loaded {
			workingCache[key] = loaded
			workingOrder.removeAll { $0 == key }
			workingOrder.append(key)
			if workingOrder.count > maxWorkingEntries {
				let oldest = workingOrder.removeFirst()
				workingCache.removeValue(forKey: oldest)
			}
		}
		return loaded
	}

	public func prefetchWorkingImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2048) async {
		_ = await workingImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)
	}

	public func clear() {
		filmstripCache.removeAll()
		filmstripOrder.removeAll()
		workingCache.removeAll()
		workingOrder.removeAll()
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

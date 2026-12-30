import CoreGraphics
@preconcurrency import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

public extension ImagePipeline {
	func loadBaseImageWithStatus(
		for item: PhotoItem,
		edit: PhotoEdit,
		maxLongEdge: Int?
	) -> (image: CIImage, decodedAsRAW: Bool)? {
		if item.isRAW {
			if let rawFilter = CIRAWFilter(imageURL: item.sourceURL) {
				if let maxLongEdge, item.pixelWidth > 0, item.pixelHeight > 0 {
					let longEdge = max(item.pixelWidth, item.pixelHeight)
					if longEdge > maxLongEdge {
						rawFilter.scaleFactor = Float(maxLongEdge) / Float(longEdge)
					}
				}
				rawFilter.exposure = Float(edit.light.exposure)
				if edit.rawFlat {
					rawFilter.boostAmount = 0.0
					rawFilter.boostShadowAmount = 0.0
				}
				if edit.hdrEnabled {
					rawFilter.extendedDynamicRangeAmount = 1.0
				}
				if abs(edit.light.warmth) > 0.01 {
					let baseTemp = rawFilter.neutralTemperature
					rawFilter.neutralTemperature = max(2000, min(50000, baseTemp + Float(edit.light.warmth * 28.0)))
				}
				if abs(edit.light.tint) > 0.01 {
					let baseTint = rawFilter.neutralTint
					rawFilter.neutralTint = max(-150, min(150, baseTint + Float(edit.light.tint * 1.2)))
				}
				if let output = rawFilter.outputImage {
					return (output, true)
				}
			}
			guard let fallback = loadRasterImage(url: item.sourceURL, maxLongEdge: maxLongEdge, hdrEnabled: edit.hdrEnabled) else {
				return nil
			}
			return (fallback, false)
		} else {
			guard let raster = loadRasterImage(url: item.sourceURL, maxLongEdge: maxLongEdge, hdrEnabled: edit.hdrEnabled) else {
				return nil
			}
			return (raster, false)
		}
	}

	func loadBaseImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int?) -> CIImage? {
		loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)?.image
	}
}

extension ImagePipeline {
	func scaleToFitLongEdge(_ image: CIImage, maxLongEdge: Int) -> CIImage {
		let extent = image.extent
		let longEdge = max(extent.width, extent.height)
		guard longEdge > CGFloat(maxLongEdge), longEdge > 0 else {
			return ensureOpaqueIntegerExtent(image)
		}
		let normalized = extent.origin == .zero
			? image
			: image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
		let scale = CGFloat(maxLongEdge) / longEdge
		let targetW = max(1, floor(extent.width * scale))
		let targetH = max(1, floor(extent.height * scale))
		let lanczos = CIFilter.lanczosScaleTransform()
		lanczos.inputImage = normalized.clampedToExtent()
		lanczos.scale = Float(scale)
		lanczos.aspectRatio = 1.0
		guard let scaled = lanczos.outputImage else {
			return ensureOpaqueIntegerExtent(normalized)
		}
		return scaled.cropped(to: CGRect(x: 0, y: 0, width: targetW, height: targetH))
	}

	func ensureOpaqueIntegerExtent(_ image: CIImage) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty else { return image }
		let normalized = extent.origin == .zero
			? image
			: image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
		let w = max(1, floor(extent.width))
		let h = max(1, floor(extent.height))
		return normalized.clampedToExtent().cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
	}

	private func loadRasterImage(url: URL, maxLongEdge: Int?, hdrEnabled: Bool = false) -> CIImage? {
		var opts: [CIImageOption: Any] = [.applyOrientationProperty: true]
		if hdrEnabled {
			opts[.expandToHDR] = true
		}
		guard var image = CIImage(contentsOf: url, options: opts) else {
			return nil
		}
		if let maxLongEdge {
			image = scaleToFitLongEdge(image, maxLongEdge: maxLongEdge)
		}
		return image
	}
}

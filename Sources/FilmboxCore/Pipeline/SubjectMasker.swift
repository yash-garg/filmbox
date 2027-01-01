import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import Vision

public enum SubjectMasker {
	private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

	/// Generates a soft foreground subject mask (white = subject, black = background)
	/// using Apple Vision's on-device `VNGenerateForegroundInstanceMaskRequest`.
	public static func generateMask(from image: CIImage, context: CIContext) -> CIImage? {
		let extent = image.extent
		guard !extent.isEmpty else { return nil }

		// Downscale to <= 1024 px for fast (~35 ms) Neural Engine segmentation
		let longEdge = max(extent.width, extent.height)
		let scale = min(1.0, 1024.0 / max(1, longEdge))
		let scaled = image.transformed(
			by: CGAffineTransform(scaleX: scale, y: scale)
				.translatedBy(x: -extent.origin.x, y: -extent.origin.y)
		)
		guard let cgImage = context.createCGImage(scaled, from: scaled.extent, format: .RGBA8, colorSpace: srgb) else {
			return nil
		}

		let request = VNGenerateForegroundInstanceMaskRequest()
		let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
		do {
			try handler.perform([request])
		} catch {
			return nil
		}

		guard let result = request.results?.first, !result.allInstances.isEmpty else {
			return nil
		}

		do {
			let pixelBuffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
			return CIImage(cvPixelBuffer: pixelBuffer)
		} catch {
			return nil
		}
	}
}

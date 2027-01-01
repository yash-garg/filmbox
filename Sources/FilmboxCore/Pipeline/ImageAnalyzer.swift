import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import Vision

public struct HistogramData: Equatable, Sendable {
	public let red: [Float]
	public let green: [Float]
	public let blue: [Float]
	public let luma: [Float]
	public let shadowClipped: Bool
	public let highlightClipped: Bool

	public init(
		red: [Float],
		green: [Float],
		blue: [Float],
		luma: [Float],
		shadowClipped: Bool,
		highlightClipped: Bool
	) {
		self.red = red
		self.green = green
		self.blue = blue
		self.luma = luma
		self.shadowClipped = shadowClipped
		self.highlightClipped = highlightClipped
	}
}

public enum ImageAnalyzer {
	private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

	public static func computeHistogram(from image: CIImage, context: CIContext, bins: Int = 64) -> HistogramData? {
		let extent = image.extent
		guard !extent.isEmpty, bins >= 8 else { return nil }

		let longEdge = max(extent.width, extent.height)
		let targetEdge: CGFloat = 160
		let scale = min(1.0, targetEdge / max(1, longEdge))
		let sampleW = max(1, Int((extent.width * scale).rounded()))
		let sampleH = max(1, Int((extent.height * scale).rounded()))

		let normalized = image.transformed(
			by: CGAffineTransform(scaleX: scale, y: scale)
				.translatedBy(x: -extent.origin.x, y: -extent.origin.y)
		)

		let bytesPerRow = sampleW * 4
		var buffer = [UInt8](repeating: 0, count: bytesPerRow * sampleH)
		context.render(
			normalized,
			toBitmap: &buffer,
			rowBytes: bytesPerRow,
			bounds: CGRect(x: 0, y: 0, width: sampleW, height: sampleH),
			format: .RGBA8,
			colorSpace: srgb
		)

		var rCounts = [Int](repeating: 0, count: bins)
		var gCounts = [Int](repeating: 0, count: bins)
		var bCounts = [Int](repeating: 0, count: bins)
		var lCounts = [Int](repeating: 0, count: bins)

		let totalPixels = sampleW * sampleH
		let maxBin = bins - 1
		let inv255 = Double(maxBin) / 255.0

		for idx in stride(from: 0, to: buffer.count, by: 4) {
			let r = Double(buffer[idx])
			let g = Double(buffer[idx + 1])
			let b = Double(buffer[idx + 2])
			let l = 0.2126 * r + 0.7152 * g + 0.0722 * b

			rCounts[min(maxBin, Int((r * inv255).rounded()))] += 1
			gCounts[min(maxBin, Int((g * inv255).rounded()))] += 1
			bCounts[min(maxBin, Int((b * inv255).rounded()))] += 1
			lCounts[min(maxBin, Int((l * inv255).rounded()))] += 1
		}

		let clipThreshold = max(1, Int(Double(totalPixels) * 0.005))
		let shadowClipped = lCounts[0] >= clipThreshold
		let highlightClipped = lCounts[maxBin] >= clipThreshold

		// Normalize against peak interior bin (bins 1..<maxBin) so clipping spikes don't crush midtones
		let interiorMax = max(
			1,
			rCounts[1 ..< maxBin].max() ?? 1,
			gCounts[1 ..< maxBin].max() ?? 1,
			bCounts[1 ..< maxBin].max() ?? 1,
			lCounts[1 ..< maxBin].max() ?? 1
		)
		let norm = Float(interiorMax)

		func normalize(_ counts: [Int]) -> [Float] {
			counts.map { min(1.0, Float($0) / norm) }
		}

		return HistogramData(
			red: normalize(rCounts),
			green: normalize(gCounts),
			blue: normalize(bCounts),
			luma: normalize(lCounts),
			shadowClipped: shadowClipped,
			highlightClipped: highlightClipped
		)
	}

	public static func whiteBalanceOffsetForNeutralSample(
		from image: CIImage,
		context: CIContext,
		normalizedX: Double,
		normalizedY: Double
	) -> (warmth: Double, tint: Double)? {
		let extent = image.extent
		guard !extent.isEmpty else { return nil }

		let nx = min(max(normalizedX, 0.0), 1.0)
		let ny = min(max(normalizedY, 0.0), 1.0)
		let cx = extent.minX + nx * extent.width
		let cy = extent.minY + (1.0 - ny) * extent.height
		let sampleSize = 9
		let half = CGFloat(sampleSize / 2)
		let sampleRect = CGRect(
			x: max(extent.minX, min(extent.maxX - CGFloat(sampleSize), cx - half)),
			y: max(extent.minY, min(extent.maxY - CGFloat(sampleSize), cy - half)),
			width: min(CGFloat(sampleSize), extent.width),
			height: min(CGFloat(sampleSize), extent.height)
		).integral
		guard sampleRect.width >= 1, sampleRect.height >= 1 else { return nil }

		let w = Int(sampleRect.width)
		let h = Int(sampleRect.height)
		var buf = [UInt8](repeating: 0, count: w * h * 4)
		context.render(
			image,
			toBitmap: &buf,
			rowBytes: w * 4,
			bounds: sampleRect,
			format: .RGBA8,
			colorSpace: srgb
		)

		var sumR = 0.0
		var sumG = 0.0
		var sumB = 0.0
		let count = Double(w * h)
		for i in stride(from: 0, to: buf.count, by: 4) {
			sumR += Double(buf[i]) / 255.0
			sumG += Double(buf[i + 1]) / 255.0
			sumB += Double(buf[i + 2]) / 255.0
		}
		let r = sumR / count
		let g = sumG / count
		let b = sumB / count
		let luma = max(0.08, 0.2126 * r + 0.7152 * g + 0.0722 * b)

		// If sampled neutral is too warm (r > b), pull warmth negative; if too cool (b > r), pull warmth positive.
		let warmth = max(-100.0, min(100.0, ((b - r) / luma) * 145.0))
		// If sampled neutral has green cast (g > avg(r,b)), push tint positive (magenta); if magenta, push negative.
		let avgRB = (r + b) * 0.5
		let tint = max(-100.0, min(100.0, ((g - avgRB) / luma) * 160.0))

		return ((warmth * 10).rounded() / 10, (tint * 10).rounded() / 10)
	}

	public static func detectHorizonAngleDegrees(from image: CIImage, context: CIContext) -> Double? {
		let extent = image.extent
		guard !extent.isEmpty else { return nil }

		let longEdge = max(extent.width, extent.height)
		let scale = min(1.0, 1024.0 / max(1, longEdge))
		let scaled = image.transformed(
			by: CGAffineTransform(scaleX: scale, y: scale)
				.translatedBy(x: -extent.origin.x, y: -extent.origin.y)
		)

		guard let cgImage = context.createCGImage(scaled, from: scaled.extent, format: .RGBA8, colorSpace: srgb) else {
			return nil
		}

		let request = VNDetectHorizonRequest()
		let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
		do {
			try handler.perform([request])
		} catch {
			return nil
		}

		guard let obs = request.results?.first, obs.confidence >= 0.25 else {
			return nil
		}

		// VNDetectHorizonRequest angle is in radians; convert to degrees for our straighten slider (-45...45)
		var degrees = Double(obs.angle) * 180.0 / .pi
		while degrees > 45 {
			degrees -= 90
		}
		while degrees < -45 {
			degrees += 90
		}
		let rounded = (degrees * 10.0).rounded() / 10.0
		return max(-45.0, min(45.0, rounded))
	}
}

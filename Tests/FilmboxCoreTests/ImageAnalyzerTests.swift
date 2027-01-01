import CoreGraphics
import CoreImage
@testable import FilmboxCore
import Foundation
import Testing

@Test func histogramDetectsHighlightClippingAndPopulates64Bins() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let ctx = try #require(CGContext(
		data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	// Half mid-gray, half blown-out pure white
	ctx.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
	ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
	ctx.fill(CGRect(x: 32, y: 0, width: 32, height: 64))

	let image = try CIImage(cgImage: #require(ctx.makeImage()))
	let pipeline = ImagePipeline()
	let hist = ImageAnalyzer.computeHistogram(from: image, context: pipeline.context)

	#expect(hist != nil)
	guard let hist else { return }
	#expect(hist.red.count == 64)
	#expect(hist.luma.count == 64)
	#expect(hist.highlightClipped == true)
	#expect(hist.shadowClipped == false)
	#expect(hist.luma[63] > 0.5)
}

@Test func whiteBalanceEyedropperCoolsWarmSampleAndWarmsCoolSample() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let pipeline = ImagePipeline()

	// Warm orange-tinted gray
	let warmCI = CIImage(color: CIColor(red: 0.65, green: 0.50, blue: 0.35, alpha: 1.0))
		.cropped(to: CGRect(x: 0, y: 0, width: 40, height: 40))
	let warmOffset = try #require(
		ImageAnalyzer.whiteBalanceOffsetForNeutralSample(from: warmCI, context: pipeline.context, normalizedX: 0.5, normalizedY: 0.5)
	)
	#expect(warmOffset.warmth < -20)

	// Cool blue-tinted gray
	let coolCI = CIImage(color: CIColor(red: 0.35, green: 0.50, blue: 0.65, alpha: 1.0))
		.cropped(to: CGRect(x: 0, y: 0, width: 40, height: 40))
	let coolOffset = try #require(
		ImageAnalyzer.whiteBalanceOffsetForNeutralSample(from: coolCI, context: pipeline.context, normalizedX: 0.5, normalizedY: 0.5)
	)
	#expect(coolOffset.warmth > 20)
}

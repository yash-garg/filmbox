import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import Vision

public struct AutoGradeResult: Equatable, Sendable {
	public let sceneLabel: String
	public let look: BuiltInLook
	public let lookStrength: Double
	public let grain: GrainLevel
	public let light: LightSettings

	public init(
		sceneLabel: String,
		look: BuiltInLook,
		lookStrength: Double,
		grain: GrainLevel,
		light: LightSettings
	) {
		self.sceneLabel = sceneLabel
		self.look = look
		self.lookStrength = lookStrength
		self.grain = grain
		self.light = light
	}
}

public enum AutoGrader {
	public static func analyze(cgImage: CGImage, context: CIContext) -> AutoGradeResult {
		let classifyRequest = VNClassifyImageRequest()
		let faceRequest = VNDetectFaceRectanglesRequest()
		let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
		try? handler.perform([classifyRequest, faceRequest])

		let observations: [(identifier: String, confidence: Float)] = (classifyRequest.results ?? [])
			.filter { $0.confidence >= 0.18 }
			.prefix(25)
			.map { ($0.identifier.lowercased(), $0.confidence) }

		let hasFaces = !(faceRequest.results ?? []).isEmpty

		let ci = CIImage(cgImage: cgImage)
		let histogram = ImageAnalyzer.computeHistogram(from: ci, context: context)
			?? HistogramData(
				red: [Float](repeating: 0.2, count: 64),
				green: [Float](repeating: 0.2, count: 64),
				blue: [Float](repeating: 0.2, count: 64),
				luma: [Float](repeating: 0.2, count: 64),
				shadowClipped: false,
				highlightClipped: false
			)

		return recommend(observations: observations, hasFaces: hasFaces, histogram: histogram)
	}

	public static func recommend(
		observations: [(identifier: String, confidence: Float)],
		hasFaces: Bool,
		histogram: HistogramData
	) -> AutoGradeResult {
		let tags = observations
		let meanLuma = estimateMeanLuma(from: histogram.luma)

		func score(_ keywords: [String]) -> Float {
			var best: Float = 0
			for (id, conf) in tags {
				for kw in keywords where id.contains(kw) {
					best = max(best, conf)
				}
			}
			return best
		}

		let nightScore = score(["night", "neon", "firework", "dark", "starry", "moon", "concert", "stage"])
		let sunsetScore = score(["sunset", "sunrise", "dusk", "dawn", "twilight", "afterglow"])
		let coastScore = score(["ocean", "sea", "beach", "coast", "shore", "surf", "lagoon", "pool", "harbor", "marina"])
		let natureScore = score(["forest", "mountain", "valley", "waterfall", "jungle", "tree", "woods", "glacier", "canyon", "park", "trail", "flower", "garden", "meadow"])
		let streetScore = score(["street", "city", "urban", "architecture", "building", "alley", "bridge", "car", "vehicle", "train", "subway", "sign", "downtown"])
		let foodScore = score(["food", "coffee", "cafe", "restaurant", "meal", "dessert", "drink", "dish", "bakery", "tableware"])

		var sceneLabel = "Documentary"
		var look: BuiltInLook = .classicChrome
		var strength = 0.85
		var grain: GrainLevel = .fine
		var light = LightSettings.identity

		if hasFaces {
			if meanLuma > 0.58 {
				sceneLabel = "Portrait"
				look = .astia
				strength = 0.85
				grain = .off
			} else {
				sceneLabel = "Portrait"
				look = .portra400
				strength = 0.85
				grain = .fine
			}
		} else if nightScore >= 0.35 || (meanLuma < 0.20 && streetScore >= 0.25) {
			sceneLabel = "Night"
			look = .cinestill800T
			strength = 0.90
			grain = .fine
			light.shadows = 18
		} else if sunsetScore >= 0.35 {
			sceneLabel = "Golden Hour"
			look = .kodakGold200
			strength = 0.85
			grain = .fine
			light.highlights = -20
		} else if coastScore >= 0.35 {
			sceneLabel = "Coast"
			look = .pacificBlues
			strength = 0.85
			grain = .off
		} else if foodScore >= 0.35 {
			sceneLabel = "Food & Cafe"
			look = .nostalgicNeg
			strength = 0.80
			grain = .off
			light.warmth = 6
		} else if natureScore >= 0.35, natureScore >= streetScore {
			sceneLabel = "Nature"
			look = meanLuma > 0.48 ? .velvia : .kodachrome64
			strength = look == .velvia ? 0.75 : 0.85
			grain = .off
			light.clarity = 8
		} else if streetScore >= 0.30 {
			sceneLabel = "Street"
			look = meanLuma > 0.45 ? .classicChrome : .classicNeg
			strength = 0.85
			grain = .fine
			light.clarity = 10
		} else {
			sceneLabel = "Travel"
			look = .realaAce
			strength = 0.85
			grain = .off
		}

		// Automatic highlight protection & gentle exposure balance from histogram
		if histogram.highlightClipped {
			light.highlights = min(light.highlights, -32)
		}
		if sceneLabel != "Night", meanLuma < 0.30 {
			light.exposure = min(0.55, ((0.36 - meanLuma) * 1.8 * 10).rounded() / 10)
			light.shadows = max(light.shadows, 14)
		} else if meanLuma > 0.74 {
			light.exposure = max(-0.45, ((0.68 - meanLuma) * 1.5 * 10).rounded() / 10)
		}

		return AutoGradeResult(
			sceneLabel: sceneLabel,
			look: look,
			lookStrength: strength,
			grain: grain,
			light: light
		)
	}

	private static func estimateMeanLuma(from lumaBins: [Float]) -> Double {
		guard !lumaBins.isEmpty else { return 0.5 }
		var weightedSum = 0.0
		var totalWeight = 0.0
		let denom = Double(max(1, lumaBins.count - 1))
		for (i, w) in lumaBins.enumerated() {
			let weight = Double(max(0, w))
			weightedSum += (Double(i) / denom) * weight
			totalWeight += weight
		}
		guard totalWeight > 0 else { return 0.5 }
		return weightedSum / totalWeight
	}
}

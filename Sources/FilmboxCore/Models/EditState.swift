import Foundation

public enum LookCategory: String, Sendable {
	case cinematic
	case cinema
	case fuji
	case recipe
}

public enum BuiltInLook: String, Codable, CaseIterable, Sendable, Identifiable {
	case original

	// Stylized Cinematic Grades (Rec.709 33³ .cube)
	case desertApocalypse
	case goldenHour
	case grittyWarFilm
	case neonNoir
	case pastelVintage

	// Real Spectral Cinema & Analog .cube LUTs (MIT, ComfyUI-Darkroom)
	case vision3_250D
	case vision3_500T
	case vision3_500T_2393
	case vision3_50D
	case doubleX5222
	case fujiPro400H
	case fujiNatura1600
	case fujiC200
	case ektar100
	case ektachrome100D
	case portra800
	case trix400

	// Fuji Film Simulations
	case classicChrome
	case classicNeg
	case eterna
	case bleachBypass
	case velvia
	case astia
	case provia
	case realaAce
	case nostalgicNeg
	case proNegHi
	case acros
	case acrosRed

	// Iconic Travel Film Recipes
	case portra400
	case kodakGold200
	case cinestill800T
	case kodachrome64
	case superia400
	case pacificBlues

	public var id: String { rawValue }

	public var category: LookCategory {
		switch self {
		case .original, .desertApocalypse, .goldenHour, .grittyWarFilm, .neonNoir, .pastelVintage:
			.cinematic
		case .vision3_250D, .vision3_500T, .vision3_500T_2393, .vision3_50D,
		     .doubleX5222, .fujiPro400H, .fujiNatura1600, .fujiC200,
		     .ektar100, .ektachrome100D, .portra800, .trix400:
			.cinema
		case .classicChrome, .classicNeg, .eterna, .bleachBypass,
		     .velvia, .astia, .provia, .realaAce, .nostalgicNeg, .proNegHi,
		     .acros, .acrosRed:
			.fuji
		case .portra400, .kodakGold200, .cinestill800T, .kodachrome64,
		     .superia400, .pacificBlues:
			.recipe
		}
	}

	public var bundledCubeResourceName: String? {
		switch self {
		case .desertApocalypse: "sony_desert_apocalypse"
		case .goldenHour: "sony_golden_hour"
		case .grittyWarFilm: "sony_gritty_war_film"
		case .neonNoir: "sony_neon_noir"
		case .pastelVintage: "sony_pastel_vintage"
		case .vision3_250D: "vision3_250d_2383"
		case .vision3_500T: "vision3_500t_2383"
		case .vision3_500T_2393: "vision3_500t_2393"
		case .vision3_50D: "vision3_50d_2383"
		case .doubleX5222: "kodak_5222_2302_dev_5"
		case .fujiPro400H: "fuji_pro_400h_ca_maxima"
		case .fujiNatura1600: "fuji_natura_1600_ca_dpii"
		case .fujiC200: "fuji_c200_ca_dpii"
		case .ektar100: "ektar_100_endura_premier"
		case .ektachrome100D: "ektachrome_100d_radiance_iii"
		case .portra800: "portra_800_endura_premier"
		case .trix400: "trix_400_polymax_grade_3"
		default: nil
		}
	}

	public var displayName: String {
		switch self {
		case .original: "Original"
		case .desertApocalypse: "Desert Apocalypse"
		case .goldenHour: "Golden Hour"
		case .grittyWarFilm: "Gritty War Film"
		case .neonNoir: "Neon Noir"
		case .pastelVintage: "Pastel Vintage"
		case .vision3_250D: "Vision3 250D"
		case .vision3_500T: "Vision3 500T"
		case .vision3_500T_2393: "Vision3 2393"
		case .vision3_50D: "Vision3 50D"
		case .doubleX5222: "Double-X 5222"
		case .fujiPro400H: "Fuji Pro 400H"
		case .fujiNatura1600: "Natura 1600"
		case .fujiC200: "Fuji C200"
		case .ektar100: "Ektar 100"
		case .ektachrome100D: "Ektachrome 100D"
		case .portra800: "Portra 800"
		case .trix400: "Tri-X 400"
		case .classicChrome: "Classic Chrome"
		case .classicNeg: "Classic Neg"
		case .eterna: "Eterna Cinema"
		case .bleachBypass: "Bleach Bypass"
		case .velvia: "Velvia 50"
		case .astia: "Astia Soft"
		case .provia: "Provia"
		case .realaAce: "Reala Ace"
		case .nostalgicNeg: "Nostalgic Neg"
		case .proNegHi: "Pro Neg Hi"
		case .acros: "Acros"
		case .acrosRed: "Acros + Red"
		case .portra400: "Portra 400"
		case .kodakGold200: "Kodak Gold 200"
		case .cinestill800T: "CineStill 800T"
		case .kodachrome64: "Kodachrome 64"
		case .superia400: "Superia 400"
		case .pacificBlues: "Pacific Blues"
		}
	}

	public static var cinematicGrades: [BuiltInLook] {
		allCases.filter { $0.category == .cinematic }
	}

	public static var cinemaLooks: [BuiltInLook] {
		allCases.filter { $0.category == .cinema }
	}

	public static var fujiSimulations: [BuiltInLook] {
		allCases.filter { $0.category == .fuji }
	}

	public static var filmRecipes: [BuiltInLook] {
		allCases.filter { $0.category == .recipe }
	}
}

public enum LookID: Hashable, Codable, Sendable, Identifiable {
	case builtIn(BuiltInLook)
	case custom(name: String, fileName: String)

	public static func == (lhs: LookID, rhs: LookID) -> Bool {
		switch (lhs, rhs) {
		case let (.builtIn(a), .builtIn(b)):
			a == b
		case let (.custom(_, fileA), .custom(_, fileB)):
			fileA == fileB
		default:
			false
		}
	}

	public func hash(into hasher: inout Hasher) {
		switch self {
		case let .builtIn(look):
			hasher.combine(0)
			hasher.combine(look)
		case let .custom(_, fileName):
			hasher.combine(1)
			hasher.combine(fileName)
		}
	}

	public var id: String {
		switch self {
		case let .builtIn(look): "builtin:\(look.rawValue)"
		case let .custom(_, fileName): "custom:\(fileName)"
		}
	}

	public var displayName: String {
		switch self {
		case let .builtIn(look): look.displayName
		case let .custom(name, _): name
		}
	}
}

public enum GrainLevel: String, Codable, CaseIterable, Sendable, Identifiable {
	case off
	case fine
	case medium
	case heavy

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .off: "Off"
		case .fine: "Fine"
		case .medium: "Medium"
		case .heavy: "Heavy"
		}
	}

	public var intensity: Double {
		switch self {
		case .off: 0.0
		case .fine: 0.06
		case .medium: 0.12
		case .heavy: 0.20
		}
	}
}

public enum AspectRatioPreset: String, Codable, CaseIterable, Sendable, Identifiable {
	case free
	case source
	case r3x2
	case r4x5
	case r1x1
	case r16x9

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .free: "Free"
		case .source: "Source"
		case .r3x2: "3:2"
		case .r4x5: "4:5"
		case .r1x1: "1:1"
		case .r16x9: "16:9"
		}
	}

	/// Width / height ratio, or `nil` for Free / Source (which uses the photo's native ratio).
	public var fixedRatio: Double? {
		switch self {
		case .free, .source: nil
		case .r3x2: 3.0 / 2.0
		case .r4x5: 4.0 / 5.0
		case .r1x1: 1.0
		case .r16x9: 16.0 / 9.0
		}
	}
}

public enum WhiteBalancePreset: String, CaseIterable, Sendable, Identifiable {
	case asShot
	case daylight
	case cloudy
	case shade
	case tungsten
	case fluorescent

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .asShot: "As Shot"
		case .daylight: "Daylight"
		case .cloudy: "Cloudy"
		case .shade: "Shade"
		case .tungsten: "Tungsten"
		case .fluorescent: "Fluorescent"
		}
	}

	public var values: (warmth: Double, tint: Double) {
		switch self {
		case .asShot: (0, 0)
		case .daylight: (4, 0)
		case .cloudy: (18, 4)
		case .shade: (32, 6)
		case .tungsten: (-38, -4)
		case .fluorescent: (-16, 22)
		}
	}
}

public struct LightSettings: Equatable, Codable, Sendable {
	public var exposure: Double
	public var contrast: Double
	public var highlights: Double
	public var shadows: Double
	public var whites: Double
	public var blacks: Double
	public var warmth: Double
	public var tint: Double
	public var vibrance: Double
	public var saturation: Double
	public var clarity: Double
	public var sharpness: Double
	public var vignette: Double
	public var subjectExposure: Double
	public var backgroundDim: Double

	public static let identity = LightSettings()

	public init(
		exposure: Double = 0,
		contrast: Double = 0,
		highlights: Double = 0,
		shadows: Double = 0,
		whites: Double = 0,
		blacks: Double = 0,
		warmth: Double = 0,
		tint: Double = 0,
		vibrance: Double = 0,
		saturation: Double = 0,
		clarity: Double = 0,
		sharpness: Double = 0,
		vignette: Double = 0,
		subjectExposure: Double = 0,
		backgroundDim: Double = 0
	) {
		self.exposure = exposure
		self.contrast = contrast
		self.highlights = highlights
		self.shadows = shadows
		self.whites = whites
		self.blacks = blacks
		self.warmth = warmth
		self.tint = tint
		self.vibrance = vibrance
		self.saturation = saturation
		self.clarity = clarity
		self.sharpness = sharpness
		self.vignette = vignette
		self.subjectExposure = subjectExposure
		self.backgroundDim = backgroundDim
	}

	public init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		exposure = try c.decodeIfPresent(Double.self, forKey: .exposure) ?? 0
		contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0
		highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0
		shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0
		whites = try c.decodeIfPresent(Double.self, forKey: .whites) ?? 0
		blacks = try c.decodeIfPresent(Double.self, forKey: .blacks) ?? 0
		warmth = try c.decodeIfPresent(Double.self, forKey: .warmth) ?? 0
		tint = try c.decodeIfPresent(Double.self, forKey: .tint) ?? 0
		vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0
		saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0
		clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0
		sharpness = try c.decodeIfPresent(Double.self, forKey: .sharpness) ?? 0
		vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0
		subjectExposure = try c.decodeIfPresent(Double.self, forKey: .subjectExposure) ?? 0
		backgroundDim = try c.decodeIfPresent(Double.self, forKey: .backgroundDim) ?? 0
	}

	public var usesSubjectMask: Bool {
		abs(subjectExposure) > 0.005 || abs(backgroundDim) > 0.005
	}

	public var isIdentity: Bool {
		self == .identity
	}
}

public struct NormalizedRect: Equatable, Codable, Sendable {
	public var x: Double
	public var y: Double
	public var width: Double
	public var height: Double

	public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)

	public init(x: Double, y: Double, width: Double, height: Double) {
		self.x = x
		self.y = y
		self.width = width
		self.height = height
	}

	public func clamped(minSize: Double = 0.05) -> NormalizedRect {
		let w = min(max(width, minSize), 1.0)
		let h = min(max(height, minSize), 1.0)
		let cx = min(max(x, 0.0), 1.0 - w)
		let cy = min(max(y, 0.0), 1.0 - h)
		return NormalizedRect(x: cx, y: cy, width: w, height: h)
	}
}

public struct CropSettings: Equatable, Codable, Sendable {
	public var rect: NormalizedRect
	public var aspect: AspectRatioPreset
	public var straightenDegrees: Double
	public var quarterTurnsCCW: Int
	public var flippedHorizontal: Bool

	public static let identity = CropSettings()

	public init(
		rect: NormalizedRect = .full,
		aspect: AspectRatioPreset = .free,
		straightenDegrees: Double = 0,
		quarterTurnsCCW: Int = 0,
		flippedHorizontal: Bool = false
	) {
		self.rect = rect
		self.aspect = aspect
		self.straightenDegrees = straightenDegrees
		self.quarterTurnsCCW = quarterTurnsCCW
		self.flippedHorizontal = flippedHorizontal
	}

	public var isIdentity: Bool {
		rect == .full
			&& abs(straightenDegrees) < 0.001
			&& (quarterTurnsCCW % 4) == 0
			&& !flippedHorizontal
	}
}

public struct SpotHeal: Equatable, Codable, Sendable, Identifiable {
	public let id: UUID
	/// Normalized 0...1 top-left coordinates on the oriented, uncropped image.
	public var x: Double
	public var y: Double
	/// Normalized fraction of image long edge (0.005...0.08).
	public var radius: Double

	public init(id: UUID = UUID(), x: Double, y: Double, radius: Double = 0.022) {
		self.id = id
		self.x = min(max(x, 0.0), 1.0)
		self.y = min(max(y, 0.0), 1.0)
		self.radius = min(max(radius, 0.004), 0.12)
	}
}

public enum OutputColorSpace: String, Codable, CaseIterable, Sendable, Identifiable {
	case displayP3
	case sRGB

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .displayP3: "Display P3"
		case .sRGB: "sRGB"
		}
	}
}

public struct PhotoEdit: Equatable, Codable, Sendable {
	public var look: LookID
	public var lookStrength: Double
	public var grain: GrainLevel
	public var halation: Double
	public var light: LightSettings
	public var crop: CropSettings
	public var spots: [SpotHeal]
	public var rawFlat: Bool
	public var hdrEnabled: Bool
	public var colorSpace: OutputColorSpace
	public var kept: Bool

	public static let `default` = PhotoEdit()

	public init(
		look: LookID = .builtIn(.original),
		lookStrength: Double = 1.0,
		grain: GrainLevel = .off,
		halation: Double = 0,
		light: LightSettings = .identity,
		crop: CropSettings = .identity,
		spots: [SpotHeal] = [],
		rawFlat: Bool = false,
		hdrEnabled: Bool = false,
		colorSpace: OutputColorSpace = .displayP3,
		kept: Bool = false
	) {
		self.look = look
		self.lookStrength = lookStrength
		self.grain = grain
		self.halation = halation
		self.light = light
		self.crop = crop
		self.spots = spots
		self.rawFlat = rawFlat
		self.hdrEnabled = hdrEnabled
		self.colorSpace = colorSpace
		self.kept = kept
	}

	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		look = try container.decodeIfPresent(LookID.self, forKey: .look) ?? .builtIn(.original)
		lookStrength = try container.decodeIfPresent(Double.self, forKey: .lookStrength) ?? 1.0
		grain = try container.decodeIfPresent(GrainLevel.self, forKey: .grain) ?? .off
		halation = try container.decodeIfPresent(Double.self, forKey: .halation) ?? 0
		light = try container.decodeIfPresent(LightSettings.self, forKey: .light) ?? .identity
		crop = try container.decodeIfPresent(CropSettings.self, forKey: .crop) ?? .identity
		spots = try container.decodeIfPresent([SpotHeal].self, forKey: .spots) ?? []
		rawFlat = try container.decodeIfPresent(Bool.self, forKey: .rawFlat) ?? false
		hdrEnabled = try container.decodeIfPresent(Bool.self, forKey: .hdrEnabled) ?? false
		colorSpace = try container.decodeIfPresent(OutputColorSpace.self, forKey: .colorSpace) ?? .displayP3
		kept = try container.decodeIfPresent(Bool.self, forKey: .kept) ?? false
	}

	public var hasEdits: Bool {
		look != .builtIn(.original)
			|| grain != .off
			|| halation > 0.01
			|| !light.isIdentity
			|| !crop.isIdentity
			|| !spots.isEmpty
			|| rawFlat
			|| hdrEnabled
	}
}

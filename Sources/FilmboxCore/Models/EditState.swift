import Foundation

public enum LookCategory: String, Sendable {
    case fuji
    case recipe
}

public enum BuiltInLook: String, Codable, CaseIterable, Sendable, Identifiable {
    // Fuji Film Simulations
    case original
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
        case .original, .classicChrome, .classicNeg, .eterna, .bleachBypass,
             .velvia, .astia, .provia, .realaAce, .nostalgicNeg, .proNegHi,
             .acros, .acrosRed:
            return .fuji
        case .portra400, .kodakGold200, .cinestill800T, .kodachrome64,
             .superia400, .pacificBlues:
            return .recipe
        }
    }

    public var displayName: String {
        switch self {
        case .original: return "Original"
        case .classicChrome: return "Classic Chrome"
        case .classicNeg: return "Classic Neg"
        case .eterna: return "Eterna Cinema"
        case .bleachBypass: return "Bleach Bypass"
        case .velvia: return "Velvia 50"
        case .astia: return "Astia Soft"
        case .provia: return "Provia"
        case .realaAce: return "Reala Ace"
        case .nostalgicNeg: return "Nostalgic Neg"
        case .proNegHi: return "Pro Neg Hi"
        case .acros: return "Acros"
        case .acrosRed: return "Acros + Red"
        case .portra400: return "Portra 400"
        case .kodakGold200: return "Kodak Gold 200"
        case .cinestill800T: return "CineStill 800T"
        case .kodachrome64: return "Kodachrome 64"
        case .superia400: return "Superia 400"
        case .pacificBlues: return "Pacific Blues"
        }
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
            return a == b
        case let (.custom(_, fileA), .custom(_, fileB)):
            return fileA == fileB
        default:
            return false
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
        case let .builtIn(look): return "builtin:\(look.rawValue)"
        case let .custom(_, fileName): return "custom:\(fileName)"
        }
    }

    public var displayName: String {
        switch self {
        case let .builtIn(look): return look.displayName
        case let .custom(name, _): return name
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
        case .off: return "Off"
        case .fine: return "Fine"
        case .medium: return "Medium"
        case .heavy: return "Heavy"
        }
    }

    public var intensity: Double {
        switch self {
        case .off: return 0.0
        case .fine: return 0.06
        case .medium: return 0.12
        case .heavy: return 0.20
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
        case .free: return "Free"
        case .source: return "Source"
        case .r3x2: return "3:2"
        case .r4x5: return "4:5"
        case .r1x1: return "1:1"
        case .r16x9: return "16:9"
        }
    }

    /// Width / height ratio, or `nil` for Free / Source (which uses the photo's native ratio).
    public var fixedRatio: Double? {
        switch self {
        case .free, .source: return nil
        case .r3x2: return 3.0 / 2.0
        case .r4x5: return 4.0 / 5.0
        case .r1x1: return 1.0
        case .r16x9: return 16.0 / 9.0
        }
    }
}

public struct LightSettings: Equatable, Codable, Sendable {
    public var exposure: Double
    public var contrast: Double
    public var highlights: Double
    public var shadows: Double
    public var warmth: Double
    public var tint: Double
    public var vibrance: Double

    public static let identity = LightSettings()

    public init(
        exposure: Double = 0,
        contrast: Double = 0,
        highlights: Double = 0,
        shadows: Double = 0,
        warmth: Double = 0,
        tint: Double = 0,
        vibrance: Double = 0
    ) {
        self.exposure = exposure
        self.contrast = contrast
        self.highlights = highlights
        self.shadows = shadows
        self.warmth = warmth
        self.tint = tint
        self.vibrance = vibrance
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

public struct PhotoEdit: Equatable, Codable, Sendable {
    public var look: LookID
    public var lookStrength: Double
    public var grain: GrainLevel
    public var light: LightSettings
    public var crop: CropSettings
    public var spots: [SpotHeal]
    public var kept: Bool

    public static let `default` = PhotoEdit()

    public init(
        look: LookID = .builtIn(.original),
        lookStrength: Double = 1.0,
        grain: GrainLevel = .off,
        light: LightSettings = .identity,
        crop: CropSettings = .identity,
        spots: [SpotHeal] = [],
        kept: Bool = false
    ) {
        self.look = look
        self.lookStrength = lookStrength
        self.grain = grain
        self.light = light
        self.crop = crop
        self.spots = spots
        self.kept = kept
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        look = try container.decodeIfPresent(LookID.self, forKey: .look) ?? .builtIn(.original)
        lookStrength = try container.decodeIfPresent(Double.self, forKey: .lookStrength) ?? 1.0
        grain = try container.decodeIfPresent(GrainLevel.self, forKey: .grain) ?? .off
        light = try container.decodeIfPresent(LightSettings.self, forKey: .light) ?? .identity
        crop = try container.decodeIfPresent(CropSettings.self, forKey: .crop) ?? .identity
        spots = try container.decodeIfPresent([SpotHeal].self, forKey: .spots) ?? []
        kept = try container.decodeIfPresent(Bool.self, forKey: .kept) ?? false
    }

    public var hasEdits: Bool {
        look != .builtIn(.original)
            || grain != .off
            || !light.isIdentity
            || !crop.isIdentity
            || !spots.isEmpty
    }
}

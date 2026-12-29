import Foundation

public enum FujifilmLUTs {
    private static let dimension = 33

    private static let cachedCubes: [BuiltInLook: ColorCube] = {
        var map: [BuiltInLook: ColorCube] = [:]
        for look in BuiltInLook.allCases where look != .original {
            map[look] = generateCube(for: look)
        }
        return map
    }()

    public static func cube(for look: BuiltInLook) -> ColorCube? {
        guard look != .original else { return nil }
        return cachedCubes[look]
    }

    private static func generateCube(for look: BuiltInLook) -> ColorCube {
        let n = dimension
        var floats = [Float]()
        floats.reserveCapacity(n * n * n * 4)
        let inv = 1.0 / Double(n - 1)

        for bIdx in 0..<n {
            let bIn = Double(bIdx) * inv
            for gIdx in 0..<n {
                let gIn = Double(gIdx) * inv
                for rIdx in 0..<n {
                    let rIn = Double(rIdx) * inv
                    let (rOut, gOut, bOut) = transform(r: rIn, g: gIn, b: bIn, look: look)
                    floats.append(Float(clamp01(rOut)))
                    floats.append(Float(clamp01(gOut)))
                    floats.append(Float(clamp01(bOut)))
                    floats.append(1.0)
                }
            }
        }

        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        return ColorCube(dimension: n, title: look.displayName, rgbaFloatData: data)
    }

    // MARK: - Film Simulation Color Science

    private static func transform(r: Double, g: Double, b: Double, look: BuiltInLook) -> (Double, Double, Double) {
        switch look {
        case .original:
            return (r, g, b)

        case .classicChrome:
            // Muted documentary palette: soft highlight roll-off, cool slate shadows,
            // restrained reds/greens, slightly cyan skies.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.20, lift: 0.018, shoulder: 0.965)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.80
                var nv = v
                // Shift blues slightly cyan and pull saturation back
                if h >= 190 && h <= 250 {
                    nh -= 8 * bell(h, center: 215, width: 35)
                    ns *= 0.86
                }
                // Warm-earth reds/oranges slightly muted
                if h <= 45 || h >= 330 {
                    ns *= 0.88
                    nv *= 0.98
                }
                // Greens slightly desaturated & olive-leaning
                if h >= 75 && h <= 165 {
                    nh -= 6 * bell(h, center: 120, width: 40)
                    ns *= 0.82
                }
                return (nh, ns, nv)
            }
            return splitTone(cr, cg, cb, shadowTint: (-0.014, 0.004, 0.018), highlightTint: (0.016, 0.010, -0.008))

        case .classicNeg:
            // Punchy vintage print: strong S-curve, teal-shifted greens, warm amber highlights,
            // rich crimson reds, cool cyan-green shadow undertone.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.34, lift: 0.012, shoulder: 0.98)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.96
                var nv = v
                // Greens shift toward cyan/teal
                if h >= 75 && h <= 170 {
                    nh += 16 * bell(h, center: 125, width: 40)
                    ns *= 0.90
                    nv *= 0.96
                }
                // Skin/oranges stay warm & punchy
                if h >= 15 && h <= 55 {
                    nh -= 5 * bell(h, center: 35, width: 20)
                    ns *= 1.06
                }
                // Reds deepen slightly
                if h <= 20 || h >= 340 {
                    ns *= 1.08
                    nv *= 0.96
                }
                // Skies lean teal
                if h >= 185 && h <= 245 {
                    nh -= 10 * bell(h, center: 215, width: 30)
                    ns *= 0.94
                }
                return (nh, ns, nv)
            }
            return splitTone(cr, cg, cb, shadowTint: (-0.020, 0.008, 0.016), highlightTint: (0.026, 0.014, -0.018))

        case .provia:
            // Balanced standard slide film: clean neutral tones, gentle punch, vivid clear skies.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.14, lift: 0.004, shoulder: 0.992)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var ns = s * 1.06
                if h >= 195 && h <= 245 {
                    ns *= 1.06
                }
                return (h, ns, v)
            }
            return splitTone(cr, cg, cb, shadowTint: (-0.003, 0.000, 0.005), highlightTint: (0.004, 0.002, 0.000))

        case .velvia:
            // Iconic landscape slide: rich contrast, deep blacks, vivid greens, blues & magentas.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.30, lift: -0.008, shoulder: 1.0)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.28
                var nv = v
                // Lush emerald greens
                if h >= 80 && h <= 160 {
                    nh += 5 * bell(h, center: 120, width: 35)
                    ns *= 1.12
                }
                // Deep vivid blues & magenta sunset tones
                if h >= 200 && h <= 330 {
                    ns *= 1.10
                    nv *= 0.98
                }
                return (nh, ns, nv)
            }
            return splitTone(cr, cg, cb, shadowTint: (0.004, -0.004, 0.010), highlightTint: (0.010, 0.004, 0.006))

        case .astia:
            // Soft portrait slide: lifted gentle shadows, airy highlights, flattering warm skin.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.08, lift: 0.022, shoulder: 0.985)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.04
                var nv = v
                // Smooth warm skin tones
                if h >= 10 && h <= 45 {
                    nh += 3 * bell(h, center: 28, width: 18)
                    ns *= 0.94
                    nv = min(1.0, nv * 1.02)
                }
                // Airy pastel blues
                if h >= 190 && h <= 240 {
                    ns *= 1.06
                    nv = min(1.0, nv * 1.015)
                }
                return (nh, ns, nv)
            }
            return splitTone(cr, cg, cb, shadowTint: (0.008, 0.004, 0.010), highlightTint: (0.010, 0.006, 0.002))

        case .realaAce:
            // Neutral faithful color with crisp tonal separation and smooth highlight shoulder.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.22, lift: 0.006, shoulder: 0.972)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                // Keep hues faithful, moderate high-sat clipping
                let ns = s * (0.98 - 0.08 * s)
                return (h, ns, v)
            }
            return splitTone(cr, cg, cb, shadowTint: (-0.004, 0.002, 0.006), highlightTint: (0.006, 0.005, 0.000))

        case .nostalgicNeg:
            // Warm amber highlights, rich teal-brown shadows, editorial vintage color negative.
            var (cr, cg, cb) = sCurve(r, g, b, contrast: 0.24, lift: 0.016, shoulder: 0.97)
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.95
                // Warm golden shift in yellows/oranges
                if h >= 20 && h <= 75 {
                    nh -= 6 * bell(h, center: 45, width: 28)
                    ns *= 1.12
                }
                // Soften and slightly warm blues
                if h >= 195 && h <= 250 {
                    nh -= 10 * bell(h, center: 220, width: 30)
                    ns *= 0.84
                }
                return (nh, ns, v)
            }
            return splitTone(cr, cg, cb, shadowTint: (-0.012, 0.004, 0.008), highlightTint: (0.036, 0.020, -0.024))

        case .acros:
            // High-acutance fine monochrome: red-weighted skin luminance, deep blacks, smooth shoulder.
            let luma = clamp01(0.38 * r + 0.50 * g + 0.12 * b)
            let curved = toneCurveSingle(luma, contrast: 0.34, lift: 0.006, shoulder: 0.985)
            // Tiny cool-silver sheen in shadows, neutral paper highlights
            let sr = curved + 0.002 * curved
            let sg = curved + 0.001 * curved
            let sb = curved + 0.004 * (1.0 - curved)
            return (sr, sg, sb)
        }
    }

    // MARK: - Math Helpers

    private static func clamp01(_ x: Double) -> Double {
        min(max(x, 0.0), 1.0)
    }

    private static func toneCurveSingle(_ x: Double, contrast: Double, lift: Double, shoulder: Double) -> Double {
        let cx = clamp01(x)
        // Smooth S-curve via blended cubic hermite
        let s = cx * cx * (3.0 - 2.0 * cx)
        let blended = cx * (1.0 - contrast) + s * contrast
        let lifted = lift + blended * (shoulder - lift)
        return clamp01(lifted)
    }

    private static func sCurve(_ r: Double, _ g: Double, _ b: Double, contrast: Double, lift: Double, shoulder: Double) -> (Double, Double, Double) {
        (
            toneCurveSingle(r, contrast: contrast, lift: lift, shoulder: shoulder),
            toneCurveSingle(g, contrast: contrast, lift: lift, shoulder: shoulder),
            toneCurveSingle(b, contrast: contrast, lift: lift, shoulder: shoulder)
        )
    }

    private static func splitTone(
        _ r: Double, _ g: Double, _ b: Double,
        shadowTint: (Double, Double, Double),
        highlightTint: (Double, Double, Double)
    ) -> (Double, Double, Double) {
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let sw = pow(1.0 - luma, 2.0)
        let hw = pow(luma, 1.8)
        return (
            clamp01(r + shadowTint.0 * sw + highlightTint.0 * hw),
            clamp01(g + shadowTint.1 * sw + highlightTint.1 * hw),
            clamp01(b + shadowTint.2 * sw + highlightTint.2 * hw)
        )
    }

    private static func bell(_ x: Double, center: Double, width: Double) -> Double {
        let d = (x - center) / width
        return exp(-d * d)
    }

    private static func adjustHSV(
        _ r: Double, _ g: Double, _ b: Double,
        _ fn: (Double, Double, Double) -> (Double, Double, Double)
    ) -> (Double, Double, Double) {
        let (h, s, v) = rgbToHSV(r, g, b)
        let (nh, ns, nv) = fn(h, s, v)
        return hsvToRGB(nh, clamp01(ns), clamp01(nv))
    }

    private static func rgbToHSV(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let maxV = max(r, max(g, b))
        let minV = min(r, min(g, b))
        let delta = maxV - minV

        var h = 0.0
        if delta > 1e-6 {
            if maxV == r {
                h = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxV == g {
                h = 60.0 * (((b - r) / delta) + 2.0)
            } else {
                h = 60.0 * (((r - g) / delta) + 4.0)
            }
            if h < 0 { h += 360.0 }
        }
        let s = maxV > 1e-6 ? (delta / maxV) : 0.0
        return (h, s, maxV)
    }

    private static func hsvToRGB(_ h: Double, _ s: Double, _ v: Double) -> (Double, Double, Double) {
        var hue = h.truncatingRemainder(dividingBy: 360.0)
        if hue < 0 { hue += 360.0 }

        let c = v * s
        let x = c * (1.0 - abs((hue / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = v - c

        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case 0..<60: (r1, g1, b1) = (c, x, 0)
        case 60..<120: (r1, g1, b1) = (x, c, 0)
        case 120..<180: (r1, g1, b1) = (0, c, x)
        case 180..<240: (r1, g1, b1) = (0, x, c)
        case 240..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return (r1 + m, g1 + m, b1 + m)
    }
}

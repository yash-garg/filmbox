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

        for bIdx in 0 ..< n {
            let bIn = Double(bIdx) * inv
            for gIdx in 0 ..< n {
                let gIn = Double(gIdx) * inv
                for rIdx in 0 ..< n {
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

    // MARK: - Distinct Film Simulation & Recipe Color Science

    private static func transform(r: Double, g: Double, b: Double, look: BuiltInLook) -> (Double, Double, Double) {
        switch look {
        case .original:
            return (r, g, b)

        // MARK: Fuji Film Simulations

        case .classicChrome:
            // Documentary magazine look: matte lifted shadows, restrained saturation,
            // cyan-slate skies, olive greens, warm-cream highlight roll-off.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.30, lift: 0.032, gamma: 0.98, shoulder: 0.96),
                gCurve: (contrast: 0.28, lift: 0.038, gamma: 1.00, shoulder: 0.955),
                bCurve: (contrast: 0.24, lift: 0.052, gamma: 1.04, shoulder: 0.925)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.68
                var nv = v
                // Skies shift cyan and noticeably desaturate
                if h >= 185, h <= 255 {
                    nh -= 14 * bell(h, center: 215, width: 32)
                    ns *= 0.72
                    nv *= 0.95
                }
                // Foliage turns muted olive-sage
                if h >= 70, h <= 165 {
                    nh -= 12 * bell(h, center: 120, width: 38)
                    ns *= 0.70
                    nv *= 0.94
                }
                // Reds stay deep & grounded (Color Chrome depth)
                if h <= 25 || h >= 335 {
                    ns *= 0.92
                    nv *= 0.92
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.030, 0.008, 0.036),
                highlightTint: (0.032, 0.020, -0.022)
            )

        case .classicNeg:
            // Iconic Fuji Superia-inspired negative: punchy contrast, unmistakable teal-cyan greens,
            // deep crimson reds, warm golden highlights, cool cyan-green shadow undertone.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.46, lift: 0.015, gamma: 0.95, shoulder: 0.99),
                gCurve: (contrast: 0.42, lift: 0.028, gamma: 1.00, shoulder: 0.965),
                bCurve: (contrast: 0.36, lift: 0.036, gamma: 1.06, shoulder: 0.915)
            )
            (cr, cg, cb) = matrix3x3(
                cr, cg, cb,
                (1.06, -0.04, -0.02),
                (-0.04, 1.02, 0.02),
                (-0.02, 0.08, 0.94)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.96
                var nv = v
                // Signature teal-shifted greens
                if h >= 70, h <= 175 {
                    nh += 28 * bell(h, center: 122, width: 38)
                    ns *= 0.84
                    nv *= 0.90
                }
                // Warm amber/copper oranges
                if h >= 18, h <= 60 {
                    nh -= 8 * bell(h, center: 36, width: 20)
                    ns *= 1.14
                }
                // Deep punchy reds
                if h <= 20 || h >= 340 {
                    ns *= 1.16
                    nv *= 0.92
                }
                // Teal-leaning skies
                if h >= 185, h <= 250 {
                    nh -= 16 * bell(h, center: 215, width: 30)
                    ns *= 0.92
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.042, 0.022, 0.028),
                highlightTint: (0.048, 0.022, -0.036)
            )

        case .eterna:
            // Fujifilm cinema motion-picture stock: very soft low-contrast curve,
            // milky lifted blacks, gentle rolled-off highlights, cool-neutral cinema palette.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: -0.10, lift: 0.058, gamma: 1.02, shoulder: 0.91),
                gCurve: (contrast: -0.08, lift: 0.064, gamma: 1.00, shoulder: 0.915),
                bCurve: (contrast: -0.06, lift: 0.072, gamma: 0.99, shoulder: 0.905)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                let ns = s * 0.62
                if h >= 80, h <= 170 {
                    nh += 10 * bell(h, center: 125, width: 35)
                }
                return (nh, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.018, 0.012, 0.024),
                highlightTint: (0.014, 0.012, 0.002)
            )

        case .bleachBypass:
            // Eterna Bleach Bypass: dramatic silver-retention cinema look —
            // stark high contrast, heavily desaturated metallic tones, cold steel shadows.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.64, lift: 0.010, gamma: 1.06, shoulder: 0.99),
                gCurve: (contrast: 0.64, lift: 0.014, gamma: 1.05, shoulder: 0.985),
                bCurve: (contrast: 0.60, lift: 0.024, gamma: 1.02, shoulder: 0.96)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                (h, s * 0.36, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.024, -0.004, 0.026),
                highlightTint: (0.022, 0.016, -0.010)
            )

        case .velvia:
            // Velvia 50 landscape slide: deep velvety blacks, vivid emerald greens,
            // electric magenta-red sunsets, rich sapphire skies.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.44, lift: -0.020, gamma: 0.96, shoulder: 1.0),
                gCurve: (contrast: 0.42, lift: -0.018, gamma: 0.98, shoulder: 1.0),
                bCurve: (contrast: 0.46, lift: -0.015, gamma: 0.97, shoulder: 1.0)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = min(1.0, s * 1.48)
                var nv = v
                if h >= 75, h <= 165 {
                    nh += 8 * bell(h, center: 120, width: 35)
                    ns = min(1.0, ns * 1.14)
                }
                if h >= 200, h <= 340 {
                    ns = min(1.0, ns * 1.14)
                    nv *= 0.96
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (0.010, -0.010, 0.022),
                highlightTint: (0.022, 0.006, 0.016)
            )

        case .astia:
            // Astia Soft portrait slide: airy lifted shadows, creamy pastel highlights,
            // soft glowing skin tones, clean cerulean skies.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.08, lift: 0.036, gamma: 0.93, shoulder: 0.985),
                gCurve: (contrast: 0.08, lift: 0.032, gamma: 0.95, shoulder: 0.985),
                bCurve: (contrast: 0.06, lift: 0.042, gamma: 0.95, shoulder: 0.99)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.06
                var nv = v
                if h >= 8, h <= 48 {
                    nh += 4 * bell(h, center: 26, width: 18)
                    ns *= 0.90
                    nv = min(1.0, nv * 1.04)
                }
                if h >= 190, h <= 245 {
                    ns *= 1.12
                    nv = min(1.0, nv * 1.03)
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (0.018, 0.008, 0.024),
                highlightTint: (0.024, 0.012, 0.008)
            )

        case .provia:
            // Standard Fuji slide: crisp, clean, faithful with punchy clarity and rich blues.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.22, lift: 0.004, gamma: 0.97, shoulder: 0.995),
                gCurve: (contrast: 0.22, lift: 0.004, gamma: 0.98, shoulder: 0.995),
                bCurve: (contrast: 0.24, lift: 0.006, gamma: 0.97, shoulder: 0.995)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var ns = s * 1.12
                if h >= 195, h <= 250 { ns *= 1.10 }
                return (h, ns, v)
            }
            return (cr, cg, cb)

        case .realaAce:
            // Faithful neutral color with snappy tonal separation & velvety highlight roll-off.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.32, lift: 0.012, gamma: 0.99, shoulder: 0.955),
                gCurve: (contrast: 0.32, lift: 0.014, gamma: 0.99, shoulder: 0.955),
                bCurve: (contrast: 0.30, lift: 0.018, gamma: 1.00, shoulder: 0.95)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                (h, s * (0.94 - 0.10 * s), v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.010, 0.004, 0.014),
                highlightTint: (0.012, 0.010, 0.002)
            )

        case .nostalgicNeg:
            // Rich 1970s amber print: glowing honey-amber highlights, deep warm-teal shadows,
            // saturated rust/gold midtones.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.30, lift: 0.024, gamma: 0.92, shoulder: 0.985),
                gCurve: (contrast: 0.28, lift: 0.022, gamma: 0.97, shoulder: 0.96),
                bCurve: (contrast: 0.26, lift: 0.032, gamma: 1.12, shoulder: 0.87)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.04
                if h >= 15, h <= 75 {
                    nh -= 8 * bell(h, center: 42, width: 28)
                    ns *= 1.18
                }
                if h >= 185, h <= 255 {
                    nh -= 16 * bell(h, center: 220, width: 32)
                    ns *= 0.76
                }
                return (nh, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.024, 0.006, 0.018),
                highlightTint: (0.072, 0.038, -0.056)
            )

        case .proNegHi:
            // Editorial portrait negative: crisp shadow contrast, clean neutral skin, restrained color.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.36, lift: 0.016, gamma: 0.97, shoulder: 0.97),
                gCurve: (contrast: 0.36, lift: 0.018, gamma: 0.98, shoulder: 0.97),
                bCurve: (contrast: 0.34, lift: 0.024, gamma: 1.00, shoulder: 0.96)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var ns = s * 0.86
                if h >= 10, h <= 45 { ns *= 0.94 }
                return (h, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.010, -0.004, 0.012),
                highlightTint: (0.012, 0.008, 0.000)
            )

        case .acros:
            // Crisp high-acutance B&W: deep blacks, luminous midtones, gentle silver highlight roll-off.
            let luma = clamp01(0.36 * r + 0.52 * g + 0.12 * b)
            let curved = toneCurveSingle(luma, contrast: 0.44, lift: 0.010, gamma: 0.96, shoulder: 0.98)
            return (curved + 0.004 * curved, curved + 0.002 * curved, curved + 0.008 * (1.0 - curved))

        case .acrosRed:
            // Red-filter B&W: darkens blue skies dramatically, brightens warm stone/skin, bold street punch.
            let luma = clamp01(0.68 * r + 0.28 * g + 0.04 * b)
            let curved = toneCurveSingle(luma, contrast: 0.56, lift: 0.004, gamma: 0.98, shoulder: 0.99)
            return (curved + 0.005 * curved, curved + 0.002 * curved, curved)

        // MARK: Travel Film Recipes

        case .portra400:
            // Warm sunlit Portra 400 (Reggie's Portra vibe): creamy lifted shadows,
            // golden-peach skin & highlights, soft pastel greens, airy open feel.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.16, lift: 0.042, gamma: 0.91, shoulder: 0.98),
                gCurve: (contrast: 0.16, lift: 0.040, gamma: 0.94, shoulder: 0.97),
                bCurve: (contrast: 0.14, lift: 0.048, gamma: 1.04, shoulder: 0.925)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.88
                var nv = v
                // Warm golden skin tones
                if h >= 10, h <= 50 {
                    nh += 4 * bell(h, center: 28, width: 18)
                    ns *= 0.95
                    nv = min(1.0, nv * 1.04)
                }
                // Soft pastel mint-sage greens
                if h >= 75, h <= 165 {
                    nh -= 10 * bell(h, center: 120, width: 38)
                    ns *= 0.78
                    nv = min(1.0, nv * 1.03)
                }
                // Gentle sky blues
                if h >= 190, h <= 245 {
                    nh -= 8 * bell(h, center: 215, width: 28)
                    ns *= 0.88
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (0.016, 0.008, 0.012),
                highlightTint: (0.052, 0.030, -0.032)
            )

        case .kodakGold200:
            // Sun-drenched summer travel film: rich golden-yellow cast across midtones & highlights,
            // warm terracotta reds, slightly olive-green shadow undertone.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.30, lift: 0.028, gamma: 0.89, shoulder: 0.99),
                gCurve: (contrast: 0.28, lift: 0.032, gamma: 0.94, shoulder: 0.975),
                bCurve: (contrast: 0.24, lift: 0.024, gamma: 1.16, shoulder: 0.855)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.12
                // Golden-yellow warmth
                if h >= 25, h <= 85 {
                    nh -= 8 * bell(h, center: 55, width: 28)
                    ns *= 1.18
                }
                // Warm earthy reds
                if h <= 25 || h >= 340 {
                    nh += 6 * bell(h, center: 10, width: 18)
                    ns *= 1.12
                }
                // Soften cool blues into warm cyan
                if h >= 190, h <= 250 {
                    nh -= 14 * bell(h, center: 220, width: 30)
                    ns *= 0.85
                }
                return (nh, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.012, 0.016, -0.010),
                highlightTint: (0.078, 0.050, -0.068)
            )

        case .cinestill800T:
            // Tungsten night/neon cinema film: cool electric blue-cyan shadows & midtones,
            // glowing warm orange-red highlights & neon magentas.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.38, lift: 0.012, gamma: 1.04, shoulder: 1.0),
                gCurve: (contrast: 0.36, lift: 0.026, gamma: 0.99, shoulder: 0.96),
                bCurve: (contrast: 0.34, lift: 0.052, gamma: 0.88, shoulder: 0.97)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.10
                // Push greens & cyans toward electric teal
                if h >= 85, h <= 200 {
                    nh += 18 * bell(h, center: 145, width: 45)
                    ns *= 1.08
                }
                // Glowing neon reds/magentas
                if h <= 30 || h >= 310 {
                    ns *= 1.24
                }
                return (nh, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.052, 0.010, 0.072),
                highlightTint: (0.054, 0.012, -0.018)
            )

        case .kodachrome64:
            // Archival National Geographic slide: iconic deep crimson reds, warm ochre yellows,
            // crisp punchy contrast, cool slate shadows.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.38, lift: 0.014, gamma: 0.95, shoulder: 0.975),
                gCurve: (contrast: 0.36, lift: 0.016, gamma: 0.99, shoulder: 0.965),
                bCurve: (contrast: 0.34, lift: 0.024, gamma: 1.05, shoulder: 0.93)
            )
            (cr, cg, cb) = matrix3x3(
                cr, cg, cb,
                (1.08, -0.05, -0.03),
                (-0.02, 1.00, 0.02),
                (0.01, -0.04, 1.03)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 0.96
                var nv = v
                // Deep signature Kodachrome reds
                if h <= 22 || h >= 338 {
                    ns *= 1.24
                    nv *= 0.90
                }
                // Muted olive-forest greens
                if h >= 75, h <= 165 {
                    nh -= 10 * bell(h, center: 120, width: 35)
                    ns *= 0.80
                }
                // Rich warm yellows
                if h >= 35, h <= 70 {
                    nh -= 6 * bell(h, center: 52, width: 18)
                    ns *= 1.10
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.020, -0.004, 0.024),
                highlightTint: (0.034, 0.018, -0.024)
            )

        case .superia400:
            // Classic Japanese street print film: distinctive cool-green shadow cast,
            // punchy magenta-pink highlights & reds, crisp everyday energy.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.34, lift: 0.018, gamma: 0.98, shoulder: 0.99),
                gCurve: (contrast: 0.30, lift: 0.042, gamma: 0.97, shoulder: 0.96),
                bCurve: (contrast: 0.34, lift: 0.034, gamma: 0.99, shoulder: 0.985)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.06
                // Punchy emerald greens
                if h >= 85, h <= 165 {
                    nh += 12 * bell(h, center: 125, width: 35)
                    ns *= 1.10
                }
                // Slightly magenta reds
                if h <= 20 || h >= 325 {
                    nh -= 6 * bell(h, center: 350, width: 22)
                    ns *= 1.15
                }
                return (nh, ns, v)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.034, 0.034, 0.014),
                highlightTint: (0.036, -0.008, 0.024)
            )

        case .pacificBlues:
            // Coastal travel recipe: deep Mediterranean cyan-teal water & skies,
            // warm sun-bleached sand highlights, muted coastal greens.
            var (cr, cg, cb) = channelCurves(
                r, g, b,
                rCurve: (contrast: 0.28, lift: 0.024, gamma: 0.96, shoulder: 0.985),
                gCurve: (contrast: 0.28, lift: 0.030, gamma: 0.96, shoulder: 0.975),
                bCurve: (contrast: 0.30, lift: 0.044, gamma: 0.93, shoulder: 0.965)
            )
            (cr, cg, cb) = adjustHSV(cr, cg, cb) { h, s, v in
                var nh = h
                var ns = s * 1.04
                var nv = v
                // Deep vibrant coastal aqua-blue
                if h >= 180, h <= 255 {
                    nh -= 18 * bell(h, center: 215, width: 34)
                    ns = min(1.0, ns * 1.24)
                    nv *= 0.94
                }
                // Sun-bleached muted greens
                if h >= 70, h <= 160 {
                    ns *= 0.72
                }
                // Warm sandy oranges/yellows
                if h >= 20, h <= 65 {
                    ns *= 1.12
                }
                return (nh, ns, nv)
            }
            return splitTone(
                cr, cg, cb,
                shadowTint: (-0.036, 0.014, 0.048),
                highlightTint: (0.042, 0.026, -0.024)
            )
        }
    }

    // MARK: - Math Helpers

    private static func clamp01(_ x: Double) -> Double {
        min(max(x, 0.0), 1.0)
    }

    private static func toneCurveSingle(
        _ x: Double,
        contrast: Double,
        lift: Double,
        gamma: Double,
        shoulder: Double
    ) -> Double {
        let cx = clamp01(x)
        let g = pow(cx, gamma)
        let s = g * g * (3.0 - 2.0 * g)
        let blended: Double
        if contrast >= 0 {
            blended = g * (1.0 - contrast) + s * contrast
        } else {
            // Negative contrast flattens toward 0.5 midgray (cinema log-like softness)
            blended = g * (1.0 + contrast) + 0.5 * -contrast
        }
        return clamp01(lift + blended * (shoulder - lift))
    }

    private static func channelCurves(
        _ r: Double,
        _ g: Double,
        _ b: Double,
        rCurve: (contrast: Double, lift: Double, gamma: Double, shoulder: Double),
        gCurve: (contrast: Double, lift: Double, gamma: Double, shoulder: Double),
        bCurve: (contrast: Double, lift: Double, gamma: Double, shoulder: Double)
    ) -> (Double, Double, Double) {
        (
            toneCurveSingle(r, contrast: rCurve.contrast, lift: rCurve.lift, gamma: rCurve.gamma, shoulder: rCurve.shoulder),
            toneCurveSingle(g, contrast: gCurve.contrast, lift: gCurve.lift, gamma: gCurve.gamma, shoulder: gCurve.shoulder),
            toneCurveSingle(b, contrast: bCurve.contrast, lift: bCurve.lift, gamma: bCurve.gamma, shoulder: bCurve.shoulder)
        )
    }

    private static func matrix3x3(
        _ r: Double,
        _ g: Double,
        _ b: Double,
        _ rowR: (Double, Double, Double),
        _ rowG: (Double, Double, Double),
        _ rowB: (Double, Double, Double)
    ) -> (Double, Double, Double) {
        (
            clamp01(rowR.0 * r + rowR.1 * g + rowR.2 * b),
            clamp01(rowG.0 * r + rowG.1 * g + rowG.2 * b),
            clamp01(rowB.0 * r + rowB.1 * g + rowB.2 * b)
        )
    }

    private static func splitTone(
        _ r: Double,
        _ g: Double,
        _ b: Double,
        shadowTint: (Double, Double, Double),
        highlightTint: (Double, Double, Double)
    ) -> (Double, Double, Double) {
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let sw = pow(1.0 - luma, 1.8)
        let hw = pow(luma, 1.6)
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
        _ r: Double,
        _ g: Double,
        _ b: Double,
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
        case 0 ..< 60: (r1, g1, b1) = (c, x, 0)
        case 60 ..< 120: (r1, g1, b1) = (x, c, 0)
        case 120 ..< 180: (r1, g1, b1) = (0, c, x)
        case 180 ..< 240: (r1, g1, b1) = (0, x, c)
        case 240 ..< 300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return (r1 + m, g1 + m, b1 + m)
    }
}

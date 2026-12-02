import Foundation
import AppKit
import CoreGraphics

struct AnimatedGradientSpec: Sendable {
    /// Hue stops (in degrees) cycled smoothly across both body height and animation phase.
    let hueStops: [Double]
    let satScale: Double
    let valScale: Double
    let bellySatScale: Double
    let bellyValScale: Double
    /// How much of the hue cycle spans from Naiwa's head to feet at any instant (0.15..0.35 looks plush & natural).
    let spatialSpread: Double
    /// Whether stops wrap around 360° continuously (rainbow) or ping-pong smoothly (sunset/aurora/candy).
    let isCyclic360: Bool
}

enum NaiwaColorPreset: String, CaseIterable, Identifiable, Codable {
    // Row 1: Warm & Sweet
    case classicYellow
    case tangerineOrange
    case coralRed
    case sakuraPink
    // Row 2: Berry & Twilight
    case berryRose
    case grapeViolet
    case taroPurple
    case indigoBlue
    // Row 3: Ocean & Forest
    case denimBlue
    case skyBlue
    case mintTeal
    case pineGreen
    // Row 4: Fresh & Earthy
    case matchaGreen
    case yuzuLemon
    case cocoaBrown
    case charcoalGray
    // Row 5: Animated Flowing Gradients (原生动态流光)
    case sunsetFlow
    case auroraFlow
    case candyFlow
    case rainbowFlow

    var id: String { rawValue }

    var isAnimatedGradient: Bool {
        animatedGradientSpec != nil
    }

    var title: String {
        switch self {
        case .classicYellow: return "奶黄"
        case .tangerineOrange: return "橘子"
        case .coralRed: return "草莓"
        case .sakuraPink: return "樱粉"
        case .berryRose: return "树莓"
        case .grapeViolet: return "葡萄"
        case .taroPurple: return "香芋"
        case .indigoBlue: return "靛蓝"
        case .denimBlue: return "丹宁"
        case .skyBlue: return "海盐"
        case .mintTeal: return "薄荷"
        case .pineGreen: return "松绿"
        case .matchaGreen: return "抹茶"
        case .yuzuLemon: return "柠檬"
        case .cocoaBrown: return "可可"
        case .charcoalGray: return "炭灰"
        case .sunsetFlow: return "落日流光"
        case .auroraFlow: return "极光流光"
        case .candyFlow: return "糖果流光"
        case .rainbowFlow: return "彩虹流光"
        }
    }

    /// Preview swatch color for solid presets (and primary tint for gradient presets).
    var swatchRGB: (Double, Double, Double) {
        switch self {
        case .classicYellow: return (0.96, 0.76, 0.16)
        case .tangerineOrange: return (0.95, 0.50, 0.20)
        case .coralRed: return (0.90, 0.30, 0.32)
        case .sakuraPink: return (0.96, 0.58, 0.70)
        case .berryRose: return (0.82, 0.42, 0.68)
        case .grapeViolet: return (0.62, 0.36, 0.78)
        case .taroPurple: return (0.68, 0.56, 0.92)
        case .indigoBlue: return (0.44, 0.50, 0.86)
        case .denimBlue: return (0.30, 0.44, 0.74)
        case .skyBlue: return (0.40, 0.72, 0.96)
        case .mintTeal: return (0.36, 0.82, 0.74)
        case .pineGreen: return (0.28, 0.62, 0.46)
        case .matchaGreen: return (0.52, 0.78, 0.40)
        case .yuzuLemon: return (0.84, 0.86, 0.28)
        case .cocoaBrown: return (0.60, 0.42, 0.27)
        case .charcoalGray: return (0.34, 0.36, 0.40)
        case .sunsetFlow: return (0.97, 0.56, 0.34)
        case .auroraFlow: return (0.42, 0.78, 0.86)
        case .candyFlow: return (0.88, 0.52, 0.82)
        case .rainbowFlow: return (0.95, 0.52, 0.58)
        }
    }

    /// Multi-stop RGB palette for rendering gradient swatch dots in the UI.
    var swatchGradientRGBs: [(Double, Double, Double)]? {
        switch self {
        case .sunsetFlow:
            return [(0.98, 0.78, 0.24), (0.96, 0.48, 0.26), (0.96, 0.56, 0.72)]
        case .auroraFlow:
            return [(0.34, 0.86, 0.76), (0.38, 0.72, 0.96), (0.68, 0.54, 0.94)]
        case .candyFlow:
            return [(0.98, 0.60, 0.74), (0.80, 0.46, 0.86), (0.44, 0.62, 0.96)]
        case .rainbowFlow:
            return [
                (0.96, 0.42, 0.46),
                (0.98, 0.74, 0.26),
                (0.46, 0.84, 0.52),
                (0.38, 0.72, 0.96),
                (0.70, 0.52, 0.94),
                (0.96, 0.42, 0.46)
            ]
        default:
            return nil
        }
    }

    var animatedGradientSpec: AnimatedGradientSpec? {
        switch self {
        case .sunsetFlow:
            // Smooth warm golden -> tangerine -> coral -> sakura pink ping-pong flow
            return AnimatedGradientSpec(
                hueStops: [44.0, 22.0, 358.0, 336.0],
                satScale: 0.76,
                valScale: 1.00,
                bellySatScale: 0.32,
                bellyValScale: 1.02,
                spatialSpread: 0.35,
                isCyclic360: false
            )
        case .auroraFlow:
            // Dreamy mint -> sky blue -> periwinkle -> taro lavender ping-pong flow
            return AnimatedGradientSpec(
                hueStops: [162.0, 198.0, 232.0, 268.0],
                satScale: 0.60,
                valScale: 0.96,
                bellySatScale: 0.24,
                bellyValScale: 1.02,
                spatialSpread: 0.35,
                isCyclic360: false
            )
        case .candyFlow:
            // Sweet sakura -> berry rose -> lavender -> sky blue ping-pong flow
            return AnimatedGradientSpec(
                hueStops: [340.0, 312.0, 272.0, 214.0],
                satScale: 0.56,
                valScale: 0.98,
                bellySatScale: 0.24,
                bellyValScale: 1.02,
                spatialSpread: 0.36,
                isCyclic360: false
            )
        case .rainbowFlow:
            // Full pastel rainbow 360° seamless continuous rotation
            return AnimatedGradientSpec(
                hueStops: [],
                satScale: 0.64,
                valScale: 0.98,
                bellySatScale: 0.24,
                bellyValScale: 1.02,
                spatialSpread: 0.28,
                isCyclic360: true
            )
        default:
            return nil
        }
    }

    var targetHueDegrees: Double {
        switch self {
        case .classicYellow: return 42.0
        case .tangerineOrange: return 20.0
        case .coralRed: return 358.0
        case .sakuraPink: return 340.0
        case .berryRose: return 320.0
        case .grapeViolet: return 286.0
        case .taroPurple: return 266.0
        case .indigoBlue: return 240.0
        case .denimBlue: return 218.0
        case .skyBlue: return 202.0
        case .mintTeal: return 168.0
        case .pineGreen: return 146.0
        case .matchaGreen: return 102.0
        case .yuzuLemon: return 62.0
        case .cocoaBrown: return 27.0
        case .charcoalGray: return 220.0
        case .sunsetFlow: return 24.0
        case .auroraFlow: return 198.0
        case .candyFlow: return 316.0
        case .rainbowFlow: return 350.0
        }
    }

    var saturationScale: Double {
        switch self {
        case .classicYellow: return 1.00
        case .tangerineOrange: return 0.88
        case .coralRed: return 0.76
        case .sakuraPink: return 0.48
        case .berryRose: return 0.52
        case .grapeViolet: return 0.58
        case .taroPurple: return 0.46
        case .indigoBlue: return 0.54
        case .denimBlue: return 0.62
        case .skyBlue: return 0.64
        case .mintTeal: return 0.56
        case .pineGreen: return 0.58
        case .matchaGreen: return 0.48
        case .yuzuLemon: return 0.76
        case .cocoaBrown: return 0.58
        case .charcoalGray: return 0.10
        case .sunsetFlow: return 0.76
        case .auroraFlow: return 0.60
        case .candyFlow: return 0.56
        case .rainbowFlow: return 0.64
        }
    }

    var valueScale: Double {
        switch self {
        case .classicYellow: return 1.00
        case .tangerineOrange: return 0.99
        case .coralRed: return 0.94
        case .sakuraPink: return 1.02
        case .berryRose: return 0.88
        case .grapeViolet: return 0.78
        case .taroPurple: return 0.95
        case .indigoBlue: return 0.86
        case .denimBlue: return 0.72
        case .skyBlue: return 0.98
        case .mintTeal: return 0.92
        case .pineGreen: return 0.68
        case .matchaGreen: return 0.86
        case .yuzuLemon: return 0.96
        case .cocoaBrown: return 0.64
        case .charcoalGray: return 0.42
        case .sunsetFlow: return 1.00
        case .auroraFlow: return 0.96
        case .candyFlow: return 0.98
        case .rainbowFlow: return 0.98
        }
    }

    /// Belly tuning: keeps Naiwa's soft cream belly crisp & distinct from the body in every colorway.
    var bellyTuning: (satScale: Double, valScale: Double, hueShift: Double) {
        switch self {
        case .classicYellow: return (1.00, 1.00, 0.00)
        case .tangerineOrange: return (0.45, 1.01, 0.25)
        case .coralRed: return (0.35, 1.02, 0.25)
        case .sakuraPink: return (0.28, 1.03, 0.30)
        case .berryRose: return (0.28, 1.02, 0.25)
        case .grapeViolet: return (0.22, 1.00, 0.20)
        case .taroPurple: return (0.25, 1.02, 0.30)
        case .indigoBlue: return (0.22, 1.01, 0.18)
        case .denimBlue: return (0.22, 1.00, 0.15)
        case .skyBlue: return (0.25, 1.02, 0.20)
        case .mintTeal: return (0.25, 1.02, 0.20)
        case .pineGreen: return (0.25, 1.00, 0.15)
        case .matchaGreen: return (0.32, 1.02, 0.20)
        case .yuzuLemon: return (0.38, 1.02, 0.15)
        case .cocoaBrown: return (0.48, 0.98, 0.10)
        case .charcoalGray: return (0.20, 0.98, 0.05)
        case .sunsetFlow: return (0.32, 1.02, 0.22)
        case .auroraFlow: return (0.24, 1.02, 0.18)
        case .candyFlow: return (0.24, 1.02, 0.22)
        case .rainbowFlow: return (0.24, 1.02, 0.18)
        }
    }
}

/// Fast, selective HSV recolorizer that shifts Naiwa's golden-yellow body to curated plushie colorways
/// and native animated flowing gradients while preserving its contrasting cream belly, props, eyes, and wheel.
final class NaiwaColorizer {
    static let shared = NaiwaColorizer()

    private var cache: [String: NSImage] = [:]
    private var flowFramesCache: [String: [NSImage]] = [:]

    /// Returns cached 128x128 preview frames for animated flowing gradient presets so the UI
    /// shimmers smoothly in sync with the live macOS cursor at near-zero CPU cost.
    func previewFrames(
        for image: NSImage,
        cacheKey: String,
        preset: NaiwaColorPreset,
        frameCount: Int = 16
    ) -> [NSImage]? {
        guard let spec = preset.animatedGradientSpec else { return nil }
        let fullKey = "\(cacheKey)_\(preset.rawValue)_\(frameCount)"
        if let cached = flowFramesCache[fullKey] {
            return cached
        }
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let pxSize = CGSize(width: 128, height: 128)
        var frames: [NSImage] = []
        frames.reserveCapacity(frameCount)
        for i in 0..<frameCount {
            let phase = Double(i) / Double(frameCount)
            if let outCG = Self.renderFlowGradientFrame(from: cg, pixelSize: pxSize, spec: spec, phase: phase) {
                frames.append(NSImage(cgImage: outCG, size: NSSize(width: 128, height: 128)))
            }
        }
        guard !frames.isEmpty else { return nil }
        flowFramesCache[fullKey] = frames
        return frames
    }

    func recolor(image: NSImage, cacheKey: String, preset: NaiwaColorPreset) -> NSImage {
        if preset == .classicYellow {
            return image
        }
        let fullKey = "\(cacheKey)_\(preset.rawValue)"
        if let cached = cache[fullKey] {
            return cached
        }

        let result: NSImage?
        if let spec = preset.animatedGradientSpec {
            if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
               let outCG = Self.renderFlowGradientFrame(from: cg, pixelSize: CGSize(width: cg.width, height: cg.height), spec: spec, phase: 0.0) {
                result = NSImage(cgImage: outCG, size: image.size)
            } else {
                result = nil
            }
        } else {
            let belly = preset.bellyTuning
            result = applySelectiveHSV(
                to: image,
                targetHueDeg: preset.targetHueDegrees,
                satScale: preset.saturationScale,
                valScale: preset.valueScale,
                bellySatScale: belly.satScale,
                bellyValScale: belly.valScale,
                bellyHueShift: belly.hueShift
            )
        }

        guard let finalImg = result else { return image }
        cache[fullKey] = finalImg
        return finalImg
    }

    func clearCache() {
        cache.removeAll()
        flowFramesCache.removeAll()
    }

    private static func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
        return t * t * (3.0 - 2.0 * t)
    }

    /// Shortest angular interpolation between two hues in degrees.
    private static func lerpHue(_ h0: Double, _ h1: Double, _ t: Double) -> Double {
        var dh = (h1 - h0 + 180.0).truncatingRemainder(dividingBy: 360.0)
        if dh < 0 { dh += 360.0 }
        dh -= 180.0
        var res = (h0 + dh * t).truncatingRemainder(dividingBy: 360.0)
        if res < 0 { res += 360.0 }
        return res
    }

    /// Sample a hue (in degrees) at normalized progress `p` in [0, 1) for a flowing gradient spec.
    private static func sampleFlowHue(spec: AnimatedGradientSpec, progress: Double) -> Double {
        var p = progress.truncatingRemainder(dividingBy: 1.0)
        if p < 0 { p += 1.0 }

        if spec.isCyclic360 {
            return (p * 360.0).truncatingRemainder(dividingBy: 360.0)
        }

        let stops = spec.hueStops
        guard stops.count >= 2 else { return stops.first ?? 42.0 }

        // Smooth ping-pong triangle wave: 0 -> 1 -> 0 over one full cycle [0, 1)
        let tri = p < 0.5 ? (p * 2.0) : ((1.0 - p) * 2.0)
        // Ease slightly for silky turnaround
        let eased = tri * tri * (3.0 - 2.0 * tri)
        let scaled = eased * Double(stops.count - 1)
        let idx = min(stops.count - 2, max(0, Int(floor(scaled))))
        let frac = scaled - Double(idx)
        return lerpHue(stops[idx], stops[idx + 1], frac)
    }

    /// Thread-safe: downscales `cgSource` to `pixelSize` and applies flowing gradient recoloring at `phase` in [0, 1).
    static func renderFlowGradientFrame(
        from cgSource: CGImage,
        pixelSize: CGSize,
        spec: AnimatedGradientSpec,
        phase: Double
    ) -> CGImage? {
        let w = max(1, Int(pixelSize.width.rounded()))
        let h = max(1, Int(pixelSize.height.rounded()))
        let bytesPerRow = w * 4
        var buffer = [UInt8](repeating: 0, count: h * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: &buffer,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        ctx.interpolationQuality = .high
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: w, height: h))

        let invW = 1.0 / Double(max(1, w - 1))
        let invH = 1.0 / Double(max(1, h - 1))

        for y in 0..<h {
            // Normalized diagonal coordinate (top-left -> bottom-right) so gradient flows gracefully across body
            let yn = Double(y) * invH
            let rowOffset = y * bytesPerRow
            for x in 0..<w {
                let idx = rowOffset + x * 4
                let a = buffer[idx + 3]
                if a == 0 { continue }

                let af = Double(a) / 255.0
                let rf = min(1.0, Double(buffer[idx]) / 255.0 / af)
                let gf = min(1.0, Double(buffer[idx + 1]) / 255.0 / af)
                let bf = min(1.0, Double(buffer[idx + 2]) / 255.0 / af)

                let maxC = max(rf, gf, bf)
                let minC = min(rf, gf, bf)
                let delta = maxC - minC
                let ss = maxC > 0 ? delta / maxC : 0.0
                if ss < 0.06 { continue }

                var hDeg: Double = 0.0
                if delta > 0 {
                    if maxC == rf {
                        hDeg = 60.0 * (((gf - bf) / delta).truncatingRemainder(dividingBy: 6.0))
                    } else if maxC == gf {
                        hDeg = 60.0 * (((bf - rf) / delta) + 2.0)
                    } else {
                        hDeg = 60.0 * (((rf - gf) / delta) + 4.0)
                    }
                    if hDeg < 0 { hDeg += 360.0 }
                }

                if hDeg < 14.0 || hDeg > 66.0 { continue }

                let hueW = smoothstep(14.0, 24.0, hDeg) * (1.0 - smoothstep(54.0, 66.0, hDeg))
                let satW = smoothstep(0.06, 0.14, ss)
                let weight = hueW * satW
                if weight <= 0.001 { continue }

                let xn = Double(x) * invW
                let spatial = (yn * 0.72 + xn * 0.28) * spec.spatialSpread
                let targetHueDeg = sampleFlowHue(spec: spec, progress: phase + spatial)

                var deltaHue = (targetHueDeg - 42.0 + 180.0).truncatingRemainder(dividingBy: 360.0)
                if deltaHue < 0 { deltaHue += 360.0 }
                deltaHue -= 180.0

                let bodyMask = smoothstep(0.28, 0.46, ss)
                let effSatScale = spec.bellySatScale * (1.0 - bodyMask) + spec.satScale * bodyMask
                let effValScale = spec.bellyValScale * (1.0 - bodyMask) + spec.valScale * bodyMask
                let effHueShift = 0.20 * (1.0 - bodyMask) + 1.0 * bodyMask

                var newHDeg = (42.0 + deltaHue * effHueShift + (hDeg - 42.0) * 0.35).truncatingRemainder(dividingBy: 360.0)
                if newHDeg < 0 { newHDeg += 360.0 }
                let newS = max(0.0, min(1.0, ss * effSatScale))
                let newV = max(0.0, min(1.0, maxC * effValScale))

                let c = newV * newS
                let xx = c * (1.0 - abs((newHDeg / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
                let m = newV - c
                let (r1, g1, b1): (Double, Double, Double)
                switch newHDeg {
                case 0..<60: (r1, g1, b1) = (c, xx, 0)
                case 60..<120: (r1, g1, b1) = (xx, c, 0)
                case 120..<180: (r1, g1, b1) = (0, c, xx)
                case 180..<240: (r1, g1, b1) = (0, xx, c)
                case 240..<300: (r1, g1, b1) = (xx, 0, c)
                default: (r1, g1, b1) = (c, 0, xx)
                }

                let outR = rf * (1.0 - weight) + (r1 + m) * weight
                let outG = gf * (1.0 - weight) + (g1 + m) * weight
                let outB = bf * (1.0 - weight) + (b1 + m) * weight

                buffer[idx]     = UInt8(max(0, min(255, (outR * af * 255.0).rounded())))
                buffer[idx + 1] = UInt8(max(0, min(255, (outG * af * 255.0).rounded())))
                buffer[idx + 2] = UInt8(max(0, min(255, (outB * af * 255.0).rounded())))
            }
        }

        return ctx.makeImage()
    }

    /// Thread-safe: builds vertical animated sprite sheets (1x, 2x) for a flowing gradient static cursor.
    static func renderAnimatedFlowSpriteSheets(
        from cgSource: CGImage,
        pointSize: CGSize,
        spec: AnimatedGradientSpec,
        scales: [CGFloat] = [1, 2],
        frameCount: Int = 24
    ) -> [CGImage]? {
        var sheets: [CGImage] = []
        sheets.reserveCapacity(scales.count)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        for scale in scales {
            let fw = max(1, Int((pointSize.width * scale).rounded()))
            let fh = max(1, Int((pointSize.height * scale).rounded()))
            let totalH = fh * frameCount

            guard let ctx = CGContext(
                data: nil,
                width: fw,
                height: totalH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return nil
            }

            ctx.interpolationQuality = .high
            ctx.clear(CGRect(x: 0, y: 0, width: fw, height: totalH))

            for i in 0..<frameCount {
                let phase = Double(i) / Double(frameCount)
                guard let frameCG = renderFlowGradientFrame(
                    from: cgSource,
                    pixelSize: CGSize(width: fw, height: fh),
                    spec: spec,
                    phase: phase
                ) else {
                    return nil
                }
                let frameOriginY = CGFloat(frameCount - 1 - i) * CGFloat(fh)
                ctx.draw(frameCG, in: CGRect(x: 0, y: frameOriginY, width: CGFloat(fw), height: CGFloat(fh)))
            }

            guard let sheet = ctx.makeImage() else { return nil }
            sheets.append(sheet)
        }
        return sheets
    }

    /// Thread-safe: builds vertical animated sprite sheets (1x, 2x) for Wait where BOTH the wheel spins AND Naiwa flows!
    static func renderAnimatedFlowWaitSpriteSheets(
        backCG: CGImage,
        wheelCG: CGImage,
        handsCG: CGImage,
        wheelNormalizedRect: CGRect,
        pointSize: CGSize,
        spec: AnimatedGradientSpec,
        scales: [CGFloat] = [1, 2],
        frameCount: Int = 24
    ) -> [CGImage]? {
        var sheets: [CGImage] = []
        sheets.reserveCapacity(scales.count)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        for scale in scales {
            let fw = max(1, Int((pointSize.width * scale).rounded()))
            let fh = max(1, Int((pointSize.height * scale).rounded()))
            let totalH = fh * frameCount

            guard let ctx = CGContext(
                data: nil,
                width: fw,
                height: totalH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return nil
            }

            ctx.interpolationQuality = .high
            ctx.clear(CGRect(x: 0, y: 0, width: fw, height: totalH))

            let w = CGFloat(fw)
            let h = CGFloat(fh)

            for i in 0..<frameCount {
                let phase = Double(i) / Double(frameCount)
                guard let rBack = renderFlowGradientFrame(from: backCG, pixelSize: CGSize(width: fw, height: fh), spec: spec, phase: phase),
                      let rHands = renderFlowGradientFrame(from: handsCG, pixelSize: CGSize(width: fw, height: fh), spec: spec, phase: phase) else {
                    return nil
                }

                let frameOriginY = CGFloat(frameCount - 1 - i) * h
                let frameRect = CGRect(x: 0, y: frameOriginY, width: w, height: h)

                ctx.draw(rBack, in: frameRect)

                let wx = wheelNormalizedRect.origin.x * w
                let wyTop = wheelNormalizedRect.origin.y * h
                let ww = wheelNormalizedRect.size.width * w
                let wh = wheelNormalizedRect.size.height * h
                let wyBottom = frameOriginY + (h - wyTop - wh)
                let wheelCenter = CGPoint(x: wx + ww / 2, y: wyBottom + wh / 2)
                let angle = -CGFloat(i) / CGFloat(frameCount) * 2.0 * .pi

                ctx.saveGState()
                ctx.translateBy(x: wheelCenter.x, y: wheelCenter.y)
                ctx.rotate(by: angle)
                ctx.draw(wheelCG, in: CGRect(x: -ww / 2, y: -wh / 2, width: ww, height: wh))
                ctx.restoreGState()

                ctx.draw(rHands, in: frameRect)
            }

            guard let sheet = ctx.makeImage() else { return nil }
            sheets.append(sheet)
        }
        return sheets
    }

    private func applySelectiveHSV(
        to image: NSImage,
        targetHueDeg: Double,
        satScale: Double,
        valScale: Double,
        bellySatScale: Double,
        bellyValScale: Double,
        bellyHueShift: Double
    ) -> NSImage? {
        guard let cgImg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let w = cgImg.width
        let h = cgImg.height
        let bytesPerRow = w * 4
        var buffer = [UInt8](repeating: 0, count: h * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: &buffer,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Shortest signed angular delta from Naiwa's native golden hue (42 deg) to targetHueDeg
        var deltaHue = (targetHueDeg - 42.0 + 180.0).truncatingRemainder(dividingBy: 360.0)
        if deltaHue < 0 { deltaHue += 360.0 }
        deltaHue -= 180.0

        let pixelCount = w * h
        for i in 0..<pixelCount {
            let idx = i * 4
            let a = buffer[idx + 3]
            if a == 0 { continue }

            let af = Double(a) / 255.0
            let rf = min(1.0, Double(buffer[idx]) / 255.0 / af)
            let gf = min(1.0, Double(buffer[idx + 1]) / 255.0 / af)
            let bf = min(1.0, Double(buffer[idx + 2]) / 255.0 / af)

            let maxC = max(rf, gf, bf)
            let minC = min(rf, gf, bf)
            let delta = maxC - minC
            let ss = maxC > 0 ? delta / maxC : 0.0
            if ss < 0.06 { continue }

            var hDeg: Double = 0.0
            if delta > 0 {
                if maxC == rf {
                    hDeg = 60.0 * (((gf - bf) / delta).truncatingRemainder(dividingBy: 6.0))
                } else if maxC == gf {
                    hDeg = 60.0 * (((bf - rf) / delta) + 2.0)
                } else {
                    hDeg = 60.0 * (((rf - gf) / delta) + 4.0)
                }
                if hDeg < 0 { hDeg += 360.0 }
            }

            if hDeg < 14.0 || hDeg > 66.0 { continue }

            let hueW = Self.smoothstep(14.0, 24.0, hDeg) * (1.0 - Self.smoothstep(54.0, 66.0, hDeg))
            let satW = Self.smoothstep(0.06, 0.14, ss)
            let weight = hueW * satW
            if weight <= 0.001 { continue }

            let bodyMask = Self.smoothstep(0.28, 0.46, ss)
            let effSatScale = bellySatScale * (1.0 - bodyMask) + satScale * bodyMask
            let effValScale = bellyValScale * (1.0 - bodyMask) + valScale * bodyMask
            let effHueShift = bellyHueShift * (1.0 - bodyMask) + 1.0 * bodyMask

            var newHDeg = (42.0 + deltaHue * effHueShift + (hDeg - 42.0) * 0.40).truncatingRemainder(dividingBy: 360.0)
            if newHDeg < 0 { newHDeg += 360.0 }
            let newS = max(0.0, min(1.0, ss * effSatScale))
            let newV = max(0.0, min(1.0, maxC * effValScale))

            let c = newV * newS
            let x = c * (1.0 - abs((newHDeg / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
            let m = newV - c
            let (r1, g1, b1): (Double, Double, Double)
            switch newHDeg {
            case 0..<60: (r1, g1, b1) = (c, x, 0)
            case 60..<120: (r1, g1, b1) = (x, c, 0)
            case 120..<180: (r1, g1, b1) = (0, c, x)
            case 180..<240: (r1, g1, b1) = (0, x, c)
            case 240..<300: (r1, g1, b1) = (x, 0, c)
            default: (r1, g1, b1) = (c, 0, x)
            }

            let outR = rf * (1.0 - weight) + (r1 + m) * weight
            let outG = gf * (1.0 - weight) + (g1 + m) * weight
            let outB = bf * (1.0 - weight) + (b1 + m) * weight

            buffer[idx]     = UInt8(max(0, min(255, (outR * af * 255.0).rounded())))
            buffer[idx + 1] = UInt8(max(0, min(255, (outG * af * 255.0).rounded())))
            buffer[idx + 2] = UInt8(max(0, min(255, (outB * af * 255.0).rounded())))
        }

        guard let outCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: outCG, size: image.size)
    }
}

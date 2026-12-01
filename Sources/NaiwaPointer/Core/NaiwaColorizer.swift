import Foundation
import AppKit
import CoreGraphics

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

    var id: String { rawValue }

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
        }
    }

    /// Preview swatch color for the UI dot.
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
        }
    }
}

/// Fast, selective HSV recolorizer that shifts Naiwa's golden-yellow body to curated plushie colorways
/// while preserving its iconic contrasting cream belly, black/white props, green eyes, '+' badge, and rainbow wheel.
final class NaiwaColorizer {
    static let shared = NaiwaColorizer()

    private var cache: [String: NSImage] = [:]

    func recolor(image: NSImage, cacheKey: String, preset: NaiwaColorPreset) -> NSImage {
        if preset == .classicYellow {
            return image
        }
        let fullKey = "\(cacheKey)_\(preset.rawValue)"
        if let cached = cache[fullKey] {
            return cached
        }

        let belly = preset.bellyTuning
        guard let result = applySelectiveHSV(
            to: image,
            targetHueDeg: preset.targetHueDegrees,
            satScale: preset.saturationScale,
            valScale: preset.valueScale,
            bellySatScale: belly.satScale,
            bellyValScale: belly.valScale,
            bellyHueShift: belly.hueShift
        ) else {
            return image
        }

        cache[fullKey] = result
        return result
    }

    func clearCache() {
        cache.removeAll()
    }

    private func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
        return t * t * (3.0 - 2.0 * t)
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

            // Unpremultiply alpha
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

            // Strictly select Naiwa's golden-yellow body & warm cream belly (14..66 deg),
            // leaving green eyes (75..150 deg), green '+' badge, and neutral black/white props untouched!
            if hDeg < 14.0 || hDeg > 66.0 { continue }

            let hueW = smoothstep(14.0, 24.0, hDeg) * (1.0 - smoothstep(54.0, 66.0, hDeg))
            let satW = smoothstep(0.06, 0.14, ss)
            let weight = hueW * satW
            if weight <= 0.001 { continue }

            // Smoothly separate higher-saturation body (S >= 0.42) from warm cream belly (S ~ 0.10..0.32)
            let bodyMask = smoothstep(0.28, 0.46, ss)
            let effSatScale = bellySatScale * (1.0 - bodyMask) + satScale * bodyMask
            let effValScale = bellyValScale * (1.0 - bodyMask) + valScale * bodyMask
            let effHueShift = bellyHueShift * (1.0 - bodyMask) + 1.0 * bodyMask

            var newHDeg = (42.0 + deltaHue * effHueShift + (hDeg - 42.0) * 0.40).truncatingRemainder(dividingBy: 360.0)
            if newHDeg < 0 { newHDeg += 360.0 }
            let newS = max(0.0, min(1.0, ss * effSatScale))
            let newV = max(0.0, min(1.0, maxC * effValScale))

            // HSV -> RGB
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

            let nr = r1 + m
            let ng = g1 + m
            let nb = b1 + m

            let outR = rf * (1.0 - weight) + nr * weight
            let outG = gf * (1.0 - weight) + ng * weight
            let outB = bf * (1.0 - weight) + nb * weight

            // Re-premultiply alpha
            buffer[idx]     = UInt8(max(0, min(255, (outR * af * 255.0).rounded())))
            buffer[idx + 1] = UInt8(max(0, min(255, (outG * af * 255.0).rounded())))
            buffer[idx + 2] = UInt8(max(0, min(255, (outB * af * 255.0).rounded())))
        }

        guard let outCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: outCG, size: image.size)
    }
}

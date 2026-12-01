import Foundation
import AppKit
import CoreGraphics

enum NaiwaColorPreset: String, CaseIterable, Identifiable, Codable {
    case classicYellow
    case grapefruitOrange
    case cherryRed
    case peachPink
    case magentaBerry
    case taroPurple
    case blueberryBlue
    case mintCyan
    case matchaGreen
    case caramelBrown
    case cloudWhite
    case obsidianBlack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classicYellow: return "奶黄"
        case .grapefruitOrange: return "西柚"
        case .cherryRed: return "樱桃"
        case .peachPink: return "蜜桃"
        case .magentaBerry: return "莓紫"
        case .taroPurple: return "芋泥"
        case .blueberryBlue: return "冰蓝"
        case .mintCyan: return "薄荷"
        case .matchaGreen: return "抹茶"
        case .caramelBrown: return "焦糖"
        case .cloudWhite: return "奶白"
        case .obsidianBlack: return "黑曜"
        }
    }

    /// Preview swatch color for the UI pill.
    var swatchRGB: (Double, Double, Double) {
        switch self {
        case .classicYellow: return (0.96, 0.74, 0.14)
        case .grapefruitOrange: return (0.97, 0.48, 0.22)
        case .cherryRed: return (0.90, 0.28, 0.34)
        case .peachPink: return (0.96, 0.54, 0.68)
        case .magentaBerry: return (0.84, 0.38, 0.76)
        case .taroPurple: return (0.66, 0.50, 0.92)
        case .blueberryBlue: return (0.36, 0.70, 0.95)
        case .mintCyan: return (0.28, 0.80, 0.72)
        case .matchaGreen: return (0.45, 0.76, 0.36)
        case .caramelBrown: return (0.68, 0.45, 0.26)
        case .cloudWhite: return (0.92, 0.91, 0.88)
        case .obsidianBlack: return (0.24, 0.25, 0.28)
        }
    }

    var targetHueDegrees: Double {
        switch self {
        case .classicYellow: return 42.0
        case .grapefruitOrange: return 18.0
        case .cherryRed: return 356.0
        case .peachPink: return 336.0
        case .magentaBerry: return 305.0
        case .taroPurple: return 268.0
        case .blueberryBlue: return 205.0
        case .mintCyan: return 166.0
        case .matchaGreen: return 110.0
        case .caramelBrown: return 28.0
        case .cloudWhite: return 40.0
        case .obsidianBlack: return 220.0
        }
    }

    var saturationScale: Double {
        switch self {
        case .classicYellow: return 1.0
        case .grapefruitOrange: return 0.90
        case .cherryRed: return 0.82
        case .peachPink: return 0.58
        case .magentaBerry: return 0.62
        case .taroPurple: return 0.54
        case .blueberryBlue: return 0.72
        case .mintCyan: return 0.68
        case .matchaGreen: return 0.72
        case .caramelBrown: return 0.62
        case .cloudWhite: return 0.10
        case .obsidianBlack: return 0.12
        }
    }

    var valueScale: Double {
        switch self {
        case .classicYellow: return 1.0
        case .grapefruitOrange: return 1.00
        case .cherryRed: return 0.95
        case .peachPink: return 1.02
        case .magentaBerry: return 0.95
        case .taroPurple: return 0.98
        case .blueberryBlue: return 1.00
        case .mintCyan: return 0.96
        case .matchaGreen: return 0.96
        case .caramelBrown: return 0.66
        case .cloudWhite: return 1.06
        case .obsidianBlack: return 0.38
        }
    }
}

/// Fast, selective HSV recolorizer that shifts ONLY Naiwa's golden-yellow body & cream belly
/// while preserving black/white cursor props, green eyes, green '+' badge, and rainbow beachball.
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

        guard let result = applySelectiveHSV(
            to: image,
            targetHueDeg: preset.targetHueDegrees,
            satScale: preset.saturationScale,
            valScale: preset.valueScale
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
        valScale: Double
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
            if ss < 0.07 { continue }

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
            let satW = smoothstep(0.07, 0.16, ss)
            let weight = hueW * satW
            if weight <= 0.001 { continue }

            var newHDeg = (targetHueDeg + (hDeg - 42.0) * 0.45).truncatingRemainder(dividingBy: 360.0)
            if newHDeg < 0 { newHDeg += 360.0 }
            let newS = max(0.0, min(1.0, ss * satScale))
            let newV = max(0.0, min(1.0, maxC * valScale))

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

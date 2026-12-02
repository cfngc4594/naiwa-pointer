import Foundation
import CoreGraphics
import AppKit
import Darwin

/// Safe dynamic bridge to private CoreGraphics cursor registration APIs.
/// Compatible with macOS Sonoma, Sequoia, and macOS 26 (Tahoe).
final class CGSCursorBridge {
    static let shared = CGSCursorBridge()

    private typealias MainCIDFn = @convention(c) () -> Int32
    private typealias RegisterCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        Bool,
        Bool,
        Int,
        CFArray,
        CGSize,
        CGPoint,
        Double,                         // frameDuration (in FP register d4 on arm64!)
        UnsafeMutablePointer<Int32>,    // seed
        CGRect,                         // bounds
        Int                             // repeatCount
    ) -> Int32
    private typealias RemoveCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        Bool
    ) -> Int32
    private typealias SetRegisteredCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<Int32>
    ) -> Int32
    private typealias UnregisterAllFn = @convention(c) (Int32) -> Int32

    private let mainCID: MainCIDFn?
    private let registerCursor: RegisterCursorFn?
    private let removeCursor: RemoveCursorFn?
    private let setRegisteredCursorFn: SetRegisteredCursorFn?
    private let unregisterAllHIServices: UnregisterAllFn?

    var isAvailable: Bool {
        mainCID != nil && registerCursor != nil
    }

    private init() {
        let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
        if let h = handle {
            if let sym = dlsym(h, "CGSMainConnectionID") {
                mainCID = unsafeBitCast(sym, to: MainCIDFn.self)
            } else { mainCID = nil }

            if let sym = dlsym(h, "CGSRegisterCursorWithImages") {
                registerCursor = unsafeBitCast(sym, to: RegisterCursorFn.self)
            } else { registerCursor = nil }

            if let sym = dlsym(h, "CGSRemoveRegisteredCursor") {
                removeCursor = unsafeBitCast(sym, to: RemoveCursorFn.self)
            } else { removeCursor = nil }

            if let sym = dlsym(h, "CGSSetRegisteredCursor") {
                setRegisteredCursorFn = unsafeBitCast(sym, to: SetRegisteredCursorFn.self)
            } else { setRegisteredCursorFn = nil }
        } else {
            mainCID = nil
            registerCursor = nil
            removeCursor = nil
            setRegisteredCursorFn = nil
        }

        let hiHandle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY)
        if let hi = hiHandle, let sym = dlsym(hi, "CoreCursorUnregisterAll") {
            unregisterAllHIServices = unsafeBitCast(sym, to: UnregisterAllFn.self)
        } else {
            unregisterAllHIServices = nil
        }
    }

    func unregisterAllHIServicesCursors() {
        guard let mainCID, let unregisterAllHIServices else { return }
        _ = unregisterAllHIServices(mainCID())
    }

    /// Statelessly restore a cursor to its macOS default without ever reading or caching the current cursor.
    /// `com.apple.cursor.*` slots are removed so macOS reloads factory assets directly;
    /// protected `com.apple.coregraphics.*` slots are overwritten with crisp built-in HiDPI native vectors.
    @discardableResult
    func restoreToMacOSDefault(cursorName: String) -> Bool {
        guard let mainCID, let registerCursor else { return false }
        let cid = mainCID()

        if let removeCursor {
            let removeErr = cursorName.withCString { removeCursor(cid, $0, true) }
            if removeErr == 0 {
                return true
            }
        }

        guard let native = Self.nativeDefaultCursor(for: cursorName) else { return false }
        let images = native.images as CFArray
        let bounds = CGRect(origin: .zero, size: native.size)
        var seed: Int32 = 0
        let err = cursorName.withCString {
            registerCursor(
                cid,
                $0,
                true,
                false,
                native.frameCount,
                images,
                native.size,
                native.hotSpot,
                native.frameDuration,
                &seed,
                bounds,
                0
            )
        }
        return err == 0
    }

    private struct NativeDefaultSpec {
        let size: CGSize
        let hotSpot: CGPoint
        let frameCount: Int
        let frameDuration: Double
        let images: [CGImage]
    }

    private static func nativeDefaultCursor(for cursorName: String) -> NativeDefaultSpec? {
        switch cursorName {
        case "com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS":
            let size = CGSize(width: 24, height: 24)
            let imgs = [1, 2, 3, 4].compactMap { renderNativeArrow(pointSize: size, scale: CGFloat($0)) }
            guard !imgs.isEmpty else { return nil }
            return NativeDefaultSpec(size: size, hotSpot: CGPoint(x: 4, y: 3), frameCount: 1, frameDuration: 0, images: imgs)
        case "com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS", "com.apple.coregraphics.IBeamXOR":
            let size = CGSize(width: 24, height: 24)
            let imgs = [1, 2, 3, 4].compactMap { renderNativeIBeam(pointSize: size, scale: CGFloat($0)) }
            guard !imgs.isEmpty else { return nil }
            return NativeDefaultSpec(size: size, hotSpot: CGPoint(x: 12, y: 12), frameCount: 1, frameDuration: 0, images: imgs)
        case "com.apple.coregraphics.Wait":
            let size = CGSize(width: 22, height: 22)
            let frames = 24
            let imgs = [1, 2].compactMap { renderNativeBeachballSheet(pointSize: size, scale: CGFloat($0), frameCount: frames) }
            guard !imgs.isEmpty else { return nil }
            return NativeDefaultSpec(size: size, hotSpot: CGPoint(x: 11, y: 11), frameCount: frames, frameDuration: 1.0 / 24.0, images: imgs)
        default:
            return nil
        }
    }

    private static func renderNativeArrow(pointSize: CGSize, scale: CGFloat) -> CGImage? {
        let w = Int((pointSize.width * scale).rounded())
        let h = Int((pointSize.height * scale).rounded())
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)

        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4.5, y: 3.0))
        path.addLine(to: CGPoint(x: 4.5, y: 19.2))
        path.addLine(to: CGPoint(x: 8.3, y: 15.6))
        path.addLine(to: CGPoint(x: 11.1, y: 21.4))
        path.addLine(to: CGPoint(x: 13.5, y: 20.3))
        path.addLine(to: CGPoint(x: 10.7, y: 14.5))
        path.addLine(to: CGPoint(x: 15.8, y: 14.5))
        path.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.9), blur: 1.4, color: CGColor(gray: 0, alpha: 0.35))
        ctx.addPath(path)
        ctx.setLineWidth(2.1)
        ctx.setLineJoin(.miter)
        ctx.setStrokeColor(CGColor(gray: 1.0, alpha: 1.0))
        ctx.strokePath()
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setFillColor(CGColor(gray: 0.0, alpha: 1.0))
        ctx.fillPath()
        return ctx.makeImage()
    }

    private static func renderNativeIBeam(pointSize: CGSize, scale: CGFloat) -> CGImage? {
        let w = Int((pointSize.width * scale).rounded())
        let h = Int((pointSize.height * scale).rounded())
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)

        let path = CGMutablePath()
        path.move(to: CGPoint(x: 9.0, y: 4.5))
        path.addLine(to: CGPoint(x: 15.0, y: 4.5))
        path.move(to: CGPoint(x: 12.0, y: 4.5))
        path.addLine(to: CGPoint(x: 12.0, y: 19.5))
        path.move(to: CGPoint(x: 9.0, y: 19.5))
        path.addLine(to: CGPoint(x: 15.0, y: 19.5))

        ctx.addPath(path)
        ctx.setLineCap(.round)
        ctx.setLineWidth(3.0)
        ctx.setStrokeColor(CGColor(gray: 1.0, alpha: 1.0))
        ctx.strokePath()

        ctx.addPath(path)
        ctx.setLineWidth(1.2)
        ctx.setStrokeColor(CGColor(gray: 0.0, alpha: 1.0))
        ctx.strokePath()
        return ctx.makeImage()
    }

    private static func renderNativeBeachballSheet(pointSize: CGSize, scale: CGFloat, frameCount: Int) -> CGImage? {
        let fw = Int((pointSize.width * scale).rounded())
        let fh = Int((pointSize.height * scale).rounded())
        let totalH = fh * frameCount
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil, width: fw, height: totalH, bitsPerComponent: 8, bytesPerRow: 0,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        let colors: [CGColor] = [
            CGColor(red: 1.0, green: 0.25, blue: 0.25, alpha: 1.0),
            CGColor(red: 1.0, green: 0.62, blue: 0.15, alpha: 1.0),
            CGColor(red: 1.0, green: 0.90, blue: 0.20, alpha: 1.0),
            CGColor(red: 0.25, green: 0.82, blue: 0.35, alpha: 1.0),
            CGColor(red: 0.20, green: 0.60, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.65, green: 0.35, blue: 0.95, alpha: 1.0)
        ]

        let radius = CGFloat(min(fw, fh)) * 0.42
        for i in 0..<frameCount {
            let originY = CGFloat(frameCount - 1 - i) * CGFloat(fh)
            let cx = CGFloat(fw) * 0.5
            let cy = originY + CGFloat(fh) * 0.5
            let baseAngle = -CGFloat(i) / CGFloat(frameCount) * 2.0 * .pi
            let slice = 2.0 * .pi / CGFloat(colors.count)

            for (idx, color) in colors.enumerated() {
                let start = baseAngle + CGFloat(idx) * slice
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cx, y: cy))
                ctx.addArc(center: CGPoint(x: cx, y: cy), radius: radius, startAngle: start, endAngle: start + slice, clockwise: false)
                ctx.closePath()
                ctx.setFillColor(color)
                ctx.fillPath()
            }
            ctx.setStrokeColor(CGColor(gray: 1.0, alpha: 0.85))
            ctx.setLineWidth(max(1.0, scale))
            ctx.strokeEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        }
        return ctx.makeImage()
    }

    /// Immediately display a registered system cursor (e.g. "com.apple.coregraphics.Arrow" or "Wait").
    @discardableResult
    func setActiveRegisteredCursor(named cursorName: String) -> Bool {
        guard let mainCID, let setRegisteredCursorFn else { return false }
        var seed: Int32 = 0
        let err = cursorName.withCString { setRegisteredCursorFn(mainCID(), $0, &seed) }
        return err == 0
    }

    /// Register pre-rendered HiDPI CGImages for one or more CoreGraphics cursor keys.
    @discardableResult
    func registerPrepared(
        cursorNames: [String],
        images renderedImages: [CGImage],
        pointSize: CGSize,
        normalizedHotSpot: CGPoint,
        frameCount: Int = 1,
        frameDuration: Double = 0.0,
        instantly: Bool = false
    ) -> Bool {
        guard let mainCID, let registerCursor, !renderedImages.isEmpty else { return false }

        let cid = mainCID()
        let images = renderedImages as CFArray
        let hotSpot = CGPoint(
            x: (normalizedHotSpot.x * pointSize.width).rounded(),
            y: (normalizedHotSpot.y * pointSize.height).rounded()
        )
        let bounds = CGRect(origin: .zero, size: pointSize)
        var allOK = true

        for cursorName in cursorNames {
            var seed: Int32 = 0
            let err = cursorName.withCString {
                registerCursor(
                    cid,
                    $0,
                    true,       // setGlobally
                    instantly,
                    frameCount,
                    images,
                    pointSize,
                    hotSpot,
                    frameDuration,
                    &seed,
                    bounds,
                    0
                )
            }
            if err != 0 { allOK = false }
        }
        return allOK
    }

    /// Thread-safe pure-CoreGraphics HiDPI rendering helper (safe to call from background queues).
    static func renderHiDPICGImages(
        from cgSource: CGImage,
        pointSize: CGSize,
        scales: [CGFloat] = [1, 2, 3, 4]
    ) -> [CGImage]? {
        var result: [CGImage] = []
        result.reserveCapacity(scales.count)
        for scale in scales {
            let pxSize = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
            guard let img = renderCGImage(fromCGImage: cgSource, pixelSize: pxSize) else {
                return nil
            }
            result.append(img)
        }
        return result
    }

    /// Thread-safe pure-CoreGraphics animated wheel sprite sheet builder (safe to call from background queues).
    static func renderAnimatedWheelSpriteSheets(
        backCG: CGImage,
        wheelCG: CGImage,
        handsCG: CGImage,
        wheelNormalizedRect: CGRect,
        pointSize: CGSize,
        scales: [CGFloat] = [1, 2, 3],
        frameCount: Int = 24
    ) -> [CGImage]? {
        var sheets: [CGImage] = []
        sheets.reserveCapacity(scales.count)
        for scale in scales {
            let framePx = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
            guard let sheet = renderAnimatedWheelSpriteSheet(
                backCG: backCG,
                wheelCG: wheelCG,
                handsCG: handsCG,
                wheelNormalizedRect: wheelNormalizedRect,
                framePixelSize: framePx,
                frameCount: frameCount
            ) else {
                return nil
            }
            sheets.append(sheet)
        }
        return sheets
    }

    private static func renderCGImage(fromCGImage cgImage: CGImage, pixelSize: CGSize) -> CGImage? {
        let w = max(1, Int(pixelSize.width.rounded()))
        let h = max(1, Int(pixelSize.height.rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        ctx.interpolationQuality = .high
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.clear(rect)
        ctx.draw(cgImage, in: rect)
        return ctx.makeImage()
    }

    private static func renderAnimatedWheelSpriteSheet(
        backCG: CGImage,
        wheelCG: CGImage,
        handsCG: CGImage,
        wheelNormalizedRect: CGRect,
        framePixelSize: CGSize,
        frameCount: Int
    ) -> CGImage? {
        let fw = max(1, Int(framePixelSize.width.rounded()))
        let fh = max(1, Int(framePixelSize.height.rounded()))
        let totalH = fh * frameCount

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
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
            let frameOriginY = CGFloat(frameCount - 1 - i) * h
            let frameRect = CGRect(x: 0, y: frameOriginY, width: w, height: h)

            ctx.draw(backCG, in: frameRect)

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

            ctx.draw(handsCG, in: frameRect)
        }

        return ctx.makeImage()
    }
}

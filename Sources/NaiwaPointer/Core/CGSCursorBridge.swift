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
    private typealias SetRegisteredCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<Int32>
    ) -> Int32

    private let mainCID: MainCIDFn?
    private let registerCursor: RegisterCursorFn?
    private let setRegisteredCursorFn: SetRegisteredCursorFn?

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

            if let sym = dlsym(h, "CGSSetRegisteredCursor") {
                setRegisteredCursorFn = unsafeBitCast(sym, to: SetRegisteredCursorFn.self)
            } else { setRegisteredCursorFn = nil }
        } else {
            mainCID = nil
            registerCursor = nil
            setRegisteredCursorFn = nil
        }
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

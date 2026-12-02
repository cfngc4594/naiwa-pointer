import Foundation
import CoreGraphics
import AppKit
import Darwin

/// Snapshot of a system cursor before overriding so it can be cleanly restored.
struct SystemCursorBackup {
    let name: String
    let size: CGSize
    let hotSpot: CGPoint
    let frameCount: Int
    let frameDuration: Double
    let images: [CGImage]
}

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
    private typealias CopyCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<CGSize>,
        UnsafeMutablePointer<CGPoint>,
        UnsafeMutablePointer<Int>,
        UnsafeMutablePointer<Double>,
        UnsafeMutablePointer<Unmanaged<CFArray>?>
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
    private let copyCursor: CopyCursorFn?
    private let setRegisteredCursorFn: SetRegisteredCursorFn?
    private let unregisterAllHIServices: UnregisterAllFn?

    private var backups: [String: SystemCursorBackup] = [:]

    private let backupDir: URL = {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSup.appendingPathComponent("NaiwaPointer/FactoryBackup", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    var isAvailable: Bool {
        mainCID != nil && registerCursor != nil && removeCursor != nil && copyCursor != nil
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

            if let sym = dlsym(h, "CGSCopyRegisteredCursorImages") {
                copyCursor = unsafeBitCast(sym, to: CopyCursorFn.self)
            } else { copyCursor = nil }

            if let sym = dlsym(h, "CGSSetRegisteredCursor") {
                setRegisteredCursorFn = unsafeBitCast(sym, to: SetRegisteredCursorFn.self)
            } else { setRegisteredCursorFn = nil }
        } else {
            mainCID = nil
            registerCursor = nil
            removeCursor = nil
            copyCursor = nil
            setRegisteredCursorFn = nil
        }

        let hiHandle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY)
        if let hi = hiHandle, let sym = dlsym(hi, "CoreCursorUnregisterAll") {
            unregisterAllHIServices = unsafeBitCast(sym, to: UnregisterAllFn.self)
        } else {
            unregisterAllHIServices = nil
        }

        loadPersistedBackups()
    }

    /// Immediately display a registered system cursor (e.g. "com.apple.coregraphics.Wait") for live hover preview.
    @discardableResult
    func setActiveRegisteredCursor(named cursorName: String) -> Bool {
        guard let mainCID, let setRegisteredCursorFn else { return false }
        var seed: Int32 = 0
        let err = cursorName.withCString { setRegisteredCursorFn(mainCID(), $0, &seed) }
        return err == 0
    }

    /// Back up the original system cursor images before first modification.
    /// Guards against backing up an already-modified Naiwa cursor (size > 34pt) across app restarts.
    func backupIfNeeded(cursorName: String) {
        guard backups[cursorName] == nil,
              let mainCID, let copyCursor else { return }

        let cid = mainCID()
        var size = CGSize.zero
        var hot = CGPoint.zero
        var frameCount = 0
        var frameDuration = 0.0
        var arrayUnmanaged: Unmanaged<CFArray>?

        let err = cursorName.withCString {
            copyCursor(cid, $0, &size, &hot, &frameCount, &frameDuration, &arrayUnmanaged)
        }
        guard err == 0, let cfArray = arrayUnmanaged?.takeRetainedValue() else { return }

        // Only accept genuine macOS factory cursors (factory Arrow/IBeam/Wait are <= 32pt wide)
        if cursorName.hasPrefix("com.apple.coregraphics."), size.width > 34 {
            return
        }

        let count = CFArrayGetCount(cfArray)
        var imgs: [CGImage] = []
        imgs.reserveCapacity(count)
        for i in 0..<count {
            if let ptr = CFArrayGetValueAtIndex(cfArray, i) {
                let cgImg = Unmanaged<CGImage>.fromOpaque(ptr).takeUnretainedValue()
                imgs.append(cgImg)
            }
        }
        guard !imgs.isEmpty else { return }

        let backup = SystemCursorBackup(
            name: cursorName,
            size: size,
            hotSpot: hot,
            frameCount: max(1, frameCount),
            frameDuration: frameDuration,
            images: imgs
        )
        backups[cursorName] = backup
        if cursorName.hasPrefix("com.apple.coregraphics.") {
            persistBackupToDisk(backup)
        }
    }

    private struct BackupMetadata: Codable {
        let name: String
        let width: Double
        let height: Double
        let hotX: Double
        let hotY: Double
        let frameCount: Int
        let frameDuration: Double
        let imageCount: Int
    }

    private func persistBackupToDisk(_ backup: SystemCursorBackup) {
        let safeName = backup.name.replacingOccurrences(of: "/", with: "_")
        let metaURL = backupDir.appendingPathComponent("\(safeName).json")
        if FileManager.default.fileExists(atPath: metaURL.path) { return }

        let meta = BackupMetadata(
            name: backup.name,
            width: backup.size.width,
            height: backup.size.height,
            hotX: backup.hotSpot.x,
            hotY: backup.hotSpot.y,
            frameCount: backup.frameCount,
            frameDuration: backup.frameDuration,
            imageCount: backup.images.count
        )
        guard let data = try? JSONEncoder().encode(meta) else { return }
        try? data.write(to: metaURL)

        for (idx, cgImg) in backup.images.enumerated() {
            let pngURL = backupDir.appendingPathComponent("\(safeName)_\(idx).png")
            let rep = NSBitmapImageRep(cgImage: cgImg)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: pngURL)
            }
        }
    }

    private func loadPersistedBackups() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil) else { return }
        for url in files where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let meta = try? JSONDecoder().decode(BackupMetadata.self, from: data) else { continue }
            let safeName = meta.name.replacingOccurrences(of: "/", with: "_")
            var imgs: [CGImage] = []
            for idx in 0..<meta.imageCount {
                let pngURL = backupDir.appendingPathComponent("\(safeName)_\(idx).png")
                if let nsImg = NSImage(contentsOf: pngURL),
                   let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    imgs.append(cgImg)
                }
            }
            if imgs.count == meta.imageCount {
                backups[meta.name] = SystemCursorBackup(
                    name: meta.name,
                    size: CGSize(width: meta.width, height: meta.height),
                    hotSpot: CGPoint(x: meta.hotX, y: meta.hotY),
                    frameCount: meta.frameCount,
                    frameDuration: meta.frameDuration,
                    images: imgs
                )
            }
        }
    }

    func unregisterAllHIServicesCursors() {
        guard let mainCID, let unregisterAllHIServices else { return }
        _ = unregisterAllHIServices(mainCID())
    }

    /// Register pre-rendered HiDPI CGImages for one or more CoreGraphics cursor keys.
    /// Avoids redundantly re-rendering identical bitmaps for cursor slots that share multiple OS keys.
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
            backupIfNeeded(cursorName: cursorName)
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
        scales: [CGFloat] = [1, 2, 3, 4],
        normalizedHotSpot: CGPoint? = nil,
        showHotspotDot: Bool = false
    ) -> [CGImage]? {
        let hotPt: CGPoint? = (showHotspotDot && normalizedHotSpot != nil)
            ? CGPoint(
                x: (normalizedHotSpot!.x * pointSize.width).rounded(),
                y: (normalizedHotSpot!.y * pointSize.height).rounded()
            )
            : nil
        var result: [CGImage] = []
        result.reserveCapacity(scales.count)
        for scale in scales {
            let pxSize = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
            guard let img = renderCGImage(
                fromCGImage: cgSource,
                pixelSize: pxSize,
                scale: scale,
                hotSpotInPoints: hotPt
            ) else {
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
        frameCount: Int = 24,
        normalizedHotSpot: CGPoint? = nil,
        showHotspotDot: Bool = false
    ) -> [CGImage]? {
        let hotPt: CGPoint? = (showHotspotDot && normalizedHotSpot != nil)
            ? CGPoint(
                x: (normalizedHotSpot!.x * pointSize.width).rounded(),
                y: (normalizedHotSpot!.y * pointSize.height).rounded()
            )
            : nil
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
                scale: scale,
                frameCount: frameCount,
                hotSpotInPoints: hotPt
            ) else {
                return nil
            }
            sheets.append(sheet)
        }
        return sheets
    }

    /// Register a HiDPI custom cursor image globally for the given CoreGraphics cursor key.
    @discardableResult
    func register(
        cursorName: String,
        sourceImage: NSImage,
        pointSize: CGSize,
        normalizedHotSpot: CGPoint
    ) -> Bool {
        guard let cgSource = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let renderedImages = Self.renderHiDPICGImages(from: cgSource, pointSize: pointSize, scales: [1, 2, 3, 4]) else {
            return false
        }
        return registerPrepared(
            cursorNames: [cursorName],
            images: renderedImages,
            pointSize: pointSize,
            normalizedHotSpot: normalizedHotSpot
        )
    }

    /// Register a multi-frame animated HiDPI cursor using vertical sprite sheets (width x height*frameCount),
    /// matching macOS WindowServer's native animated Wait cursor layout.
    @discardableResult
    func registerAnimatedWheel(
        cursorName: String,
        backImage: NSImage,
        wheelImage: NSImage,
        handsImage: NSImage,
        wheelNormalizedRect: CGRect,
        pointSize: CGSize,
        normalizedHotSpot: CGPoint,
        frameCount: Int = 24,
        frameDuration: Double = 1.0 / 24.0
    ) -> Bool {
        guard let backCG = backImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let wheelCG = wheelImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let handsCG = handsImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let sheets = Self.renderAnimatedWheelSpriteSheets(
                backCG: backCG,
                wheelCG: wheelCG,
                handsCG: handsCG,
                wheelNormalizedRect: wheelNormalizedRect,
                pointSize: pointSize,
                scales: [1, 2, 3],
                frameCount: frameCount
              ) else {
            return false
        }
        return registerPrepared(
            cursorNames: [cursorName],
            images: sheets,
            pointSize: pointSize,
            normalizedHotSpot: normalizedHotSpot,
            frameCount: frameCount,
            frameDuration: frameDuration
        )
    }

    /// Restore a cursor back to its genuine macOS factory appearance.
    /// For `com.apple.cursor.*` slots, removing the registration immediately restores the OS factory cursor.
    /// For protected `com.apple.coregraphics.*` slots, fall back to the backed-up original images.
    @discardableResult
    func restore(cursorName: String) -> Bool {
        guard let mainCID, let registerCursor, let removeCursor else { return false }
        let cid = mainCID()

        let removeErr = cursorName.withCString {
            removeCursor(cid, $0, true)
        }
        if removeErr == 0 {
            return true
        }

        if let backup = backups[cursorName] {
            let images = backup.images as CFArray
            let bounds = CGRect(origin: .zero, size: backup.size)
            var seed: Int32 = 0
            let err = cursorName.withCString {
                registerCursor(
                    cid,
                    $0,
                    true,
                    false,
                    backup.frameCount,
                    images,
                    backup.size,
                    backup.hotSpot,
                    backup.frameDuration,
                    &seed,
                    bounds,
                    0
                )
            }
            return err == 0
        }
        return false
    }

    /// Draw a crisp, high-contrast red-with-white-halo hotspot dot at the exact click pixel.
    private static func drawHotspotMarker(in ctx: CGContext, at center: CGPoint, scale: CGFloat) {
        ctx.saveGState()

        // 1. Subtle dark outer ring for contrast on pure white backgrounds
        let darkR = 3.1 * scale
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.42))
        ctx.fillEllipse(in: CGRect(x: center.x - darkR, y: center.y - darkR, width: darkR * 2, height: darkR * 2))

        // 2. Crisp white halo ring for contrast on dark backgrounds
        let whiteR = 2.65 * scale
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
        ctx.fillEllipse(in: CGRect(x: center.x - whiteR, y: center.y - whiteR, width: whiteR * 2, height: whiteR * 2))

        // 3. Vivid crimson core dot at exact hotspot center
        let redR = 1.75 * scale
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.23, blue: 0.29, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: center.x - redR, y: center.y - redR, width: redR * 2, height: redR * 2))

        ctx.restoreGState()
    }

    private static func renderCGImage(
        fromCGImage cgImage: CGImage,
        pixelSize: CGSize,
        scale: CGFloat = 1.0,
        hotSpotInPoints: CGPoint? = nil
    ) -> CGImage? {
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

        if let hotPt = hotSpotInPoints {
            let center = CGPoint(x: hotPt.x * scale, y: CGFloat(h) - hotPt.y * scale)
            drawHotspotMarker(in: ctx, at: center, scale: scale)
        }
        return ctx.makeImage()
    }

    private static func renderAnimatedWheelSpriteSheet(
        backCG: CGImage,
        wheelCG: CGImage,
        handsCG: CGImage,
        wheelNormalizedRect: CGRect,
        framePixelSize: CGSize,
        scale: CGFloat = 1.0,
        frameCount: Int,
        hotSpotInPoints: CGPoint? = nil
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
            // CoreGraphics reads vertical sprite sheets top-to-bottom; in CGContext origin bottom-left, top frame is highest y.
            let frameOriginY = CGFloat(frameCount - 1 - i) * h
            let frameRect = CGRect(x: 0, y: frameOriginY, width: w, height: h)

            // 1. Draw Naiwa base
            ctx.draw(backCG, in: frameRect)

            // 2. Draw rotated rainbow beachball wheel
            // wheelNormalizedRect is in top-left origin; convert to bottom-left origin inside frameRect
            let wx = wheelNormalizedRect.origin.x * w
            let wyTop = wheelNormalizedRect.origin.y * h
            let ww = wheelNormalizedRect.size.width * w
            let wh = wheelNormalizedRect.size.height * h
            let wyBottom = frameOriginY + (h - wyTop - wh)
            let wheelCenter = CGPoint(x: wx + ww / 2, y: wyBottom + wh / 2)

            let angle = -CGFloat(i) / CGFloat(frameCount) * 2.0 * .pi  // clockwise spin

            ctx.saveGState()
            ctx.translateBy(x: wheelCenter.x, y: wheelCenter.y)
            ctx.rotate(by: angle)
            ctx.draw(wheelCG, in: CGRect(x: -ww / 2, y: -wh / 2, width: ww, height: wh))
            ctx.restoreGState()

            // 3. Draw Naiwa's gripping fingers on top of the wheel rim
            ctx.draw(handsCG, in: frameRect)

            // 4. Optional hotspot indicator dot on top
            if let hotPt = hotSpotInPoints {
                let center = CGPoint(x: hotPt.x * scale, y: frameOriginY + (h - hotPt.y * scale))
                drawHotspotMarker(in: ctx, at: center, scale: scale)
            }
        }

        return ctx.makeImage()
    }
}

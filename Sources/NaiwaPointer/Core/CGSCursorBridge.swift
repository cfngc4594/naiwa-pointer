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

    /// Register a HiDPI custom cursor image globally for the given CoreGraphics cursor key.
    @discardableResult
    func register(
        cursorName: String,
        sourceImage: NSImage,
        pointSize: CGSize,
        normalizedHotSpot: CGPoint
    ) -> Bool {
        guard let mainCID, let registerCursor else { return false }

        backupIfNeeded(cursorName: cursorName)

        // Render crisp 1x, 2x, 3x, 4x CGImages (matching macOS native imgs=4) so cursors stay razor-sharp
        // even under Retina scaling, Accessibility pointer zoom, or "Shake mouse pointer to locate".
        let scales: [CGFloat] = [1, 2, 3, 4]
        var renderedImages: [CGImage] = []
        renderedImages.reserveCapacity(scales.count)
        for scale in scales {
            let pxSize = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
            guard let img = renderCGImage(from: sourceImage, pixelSize: pxSize) else {
                return false
            }
            renderedImages.append(img)
        }

        let cid = mainCID()
        let images = renderedImages as CFArray
        let hotSpot = CGPoint(
            x: (normalizedHotSpot.x * pointSize.width).rounded(),
            y: (normalizedHotSpot.y * pointSize.height).rounded()
        )
        let bounds = CGRect(origin: .zero, size: pointSize)
        var seed: Int32 = 0

        let err = cursorName.withCString {
            registerCursor(
                cid,
                $0,
                true,   // setGlobally
                false,  // instantly = false so registering 16 slots never flashes each cursor on screen
                1,      // frameCount
                images,
                pointSize,
                hotSpot,
                0.0,    // frameDuration
                &seed,
                bounds,
                0
            )
        }
        return err == 0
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
        guard let mainCID, let registerCursor else { return false }

        backupIfNeeded(cursorName: cursorName)

        // Build 1x, 2x, 3x, 4x vertical sprite sheets (keep memory reasonable: 1x, 2x, 3x)
        let scales: [CGFloat] = [1, 2, 3]
        var sheets: [CGImage] = []
        sheets.reserveCapacity(scales.count)
        for scale in scales {
            let framePx = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
            guard let sheet = renderAnimatedWheelSpriteSheet(
                backImage: backImage,
                wheelImage: wheelImage,
                handsImage: handsImage,
                wheelNormalizedRect: wheelNormalizedRect,
                framePixelSize: framePx,
                frameCount: frameCount
            ) else {
                return false
            }
            sheets.append(sheet)
        }

        let cid = mainCID()
        let images = sheets as CFArray
        let hotSpot = CGPoint(
            x: (normalizedHotSpot.x * pointSize.width).rounded(),
            y: (normalizedHotSpot.y * pointSize.height).rounded()
        )
        let bounds = CGRect(origin: .zero, size: pointSize)
        var seed: Int32 = 0

        let err = cursorName.withCString {
            registerCursor(
                cid,
                $0,
                true,
                false,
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
        return err == 0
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

    private func renderCGImage(from image: NSImage, pixelSize: CGSize) -> CGImage? {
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

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        return ctx.makeImage()
    }

    private func renderAnimatedWheelSpriteSheet(
        backImage: NSImage,
        wheelImage: NSImage,
        handsImage: NSImage,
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

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        let w = CGFloat(fw)
        let h = CGFloat(fh)

        for i in 0..<frameCount {
            // CoreGraphics reads vertical sprite sheets top-to-bottom; in flipped=false CGContext, top frame is highest y.
            let frameOriginY = CGFloat(frameCount - 1 - i) * h
            let frameRect = CGRect(x: 0, y: frameOriginY, width: w, height: h)

            // 1. Draw Naiwa base
            backImage.draw(in: frameRect, from: .zero, operation: .sourceOver, fraction: 1.0)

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
            wheelImage.draw(
                in: CGRect(x: -ww / 2, y: -wh / 2, width: ww, height: wh),
                from: .zero,
                operation: .sourceOver,
                fraction: 1.0
            )
            ctx.restoreGState()

            // 3. Draw Naiwa's gripping fingers on top of the wheel rim
            handsImage.draw(in: frameRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }

        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}

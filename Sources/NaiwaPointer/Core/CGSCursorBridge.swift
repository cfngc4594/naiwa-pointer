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
        UnsafeMutablePointer<Int32>,
        CGRect,
        Double,
        Int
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

    private let mainCID: MainCIDFn?
    private let registerCursor: RegisterCursorFn?
    private let removeCursor: RemoveCursorFn?
    private let copyCursor: CopyCursorFn?

    private var backups: [String: SystemCursorBackup] = [:]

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
        } else {
            mainCID = nil
            registerCursor = nil
            removeCursor = nil
            copyCursor = nil
        }
    }

    /// Back up the original system cursor images before first modification.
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

        backups[cursorName] = SystemCursorBackup(
            name: cursorName,
            size: size,
            hotSpot: hot,
            frameCount: max(1, frameCount),
            frameDuration: frameDuration,
            images: imgs
        )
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
                true,   // instantly
                1,      // frameCount
                images,
                pointSize,
                hotSpot,
                &seed,
                bounds,
                0.0,
                0
            )
        }
        return err == 0
    }

    /// Restore a cursor back to its backed-up system appearance.
    @discardableResult
    func restore(cursorName: String) -> Bool {
        guard let mainCID, let registerCursor, let removeCursor else { return false }
        let cid = mainCID()

        if let backup = backups[cursorName] {
            let images = backup.images as CFArray
            let bounds = CGRect(origin: .zero, size: backup.size)
            var seed: Int32 = 0
            let err = cursorName.withCString {
                registerCursor(
                    cid,
                    $0,
                    true,
                    true,
                    backup.frameCount,
                    images,
                    backup.size,
                    backup.hotSpot,
                    &seed,
                    bounds,
                    backup.frameDuration,
                    0
                )
            }
            return err == 0
        } else {
            let err = cursorName.withCString {
                removeCursor(cid, $0, true)
            }
            return err == 0
        }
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
}

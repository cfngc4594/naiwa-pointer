import Foundation
import AppKit

enum CursorSlotID: String, CaseIterable, Identifiable, Codable {
    case arrow
    case ibeam
    case pointing
    case notAllowed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .arrow: return "默认箭头"
        case .ibeam: return "文本输入"
        case .pointing: return "链接手指"
        case .notAllowed: return "禁止操作"
        }
    }

    var subtitle: String {
        switch self {
        case .arrow: return "Arrow · 日常指向"
        case .ibeam: return "I-Beam · 编辑文字"
        case .pointing: return "Pointing · 点击链接"
        case .notAllowed: return "Not Allowed · 不可用"
        }
    }

    var resourceName: String {
        switch self {
        case .arrow: return "naiwa_arrow"
        case .ibeam: return "naiwa_ibeam"
        case .pointing: return "naiwa_pointing"
        case .notAllowed: return "naiwa_notallowed"
        }
    }

    /// CoreGraphics cursor identifiers (including macOS 26 Tahoe `*S` aliases).
    var systemCursorNames: [String] {
        switch self {
        case .arrow:
            return ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS"]
        case .ibeam:
            return ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS"]
        case .pointing:
            return ["com.apple.cursor.13"]
        case .notAllowed:
            return ["com.apple.cursor.3"]
        }
    }

    /// Normalized hotspot in [0, 1] x [0, 1] (top-left origin, matching CoreGraphics).
    var normalizedHotSpot: CGPoint {
        switch self {
        case .arrow:
            return CGPoint(x: 0.155, y: 0.085)
        case .ibeam:
            return CGPoint(x: 0.405, y: 0.500)
        case .pointing:
            return CGPoint(x: 0.220, y: 0.215)
        case .notAllowed:
            return CGPoint(x: 0.375, y: 0.465)
        }
    }

    /// Relative size multiplier so each cursor feels balanced visually.
    var sizeMultiplier: CGFloat {
        switch self {
        case .arrow: return 1.00
        case .ibeam: return 0.96
        case .pointing: return 1.00
        case .notAllowed: return 0.96
        }
    }

    func bundledImage() -> NSImage? {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: resourceName, withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        if let url = Bundle.module.url(forResource: resourceName, withExtension: "png", subdirectory: "Cursors") {
            return NSImage(contentsOf: url)
        }
        #endif
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "png", subdirectory: "Cursors") {
            return NSImage(contentsOf: url)
        }
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return nil
    }
}

enum CursorSizePreset: String, CaseIterable, Identifiable {
    case compact = "精致"
    case standard = "标准"
    case large = "显眼"

    var id: String { rawValue }

    var size: Double {
        switch self {
        case .compact: return 42
        case .standard: return 54
        case .large: return 68
        }
    }
}

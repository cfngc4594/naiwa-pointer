import Foundation
import AppKit

enum CursorSlotID: String, CaseIterable, Identifiable, Codable {
    case arrow
    case ibeam
    case pointing
    case notAllowed
    case openHand
    case closedHand
    case copy
    case crosshair

    var id: String { rawValue }

    var title: String {
        switch self {
        case .arrow: return "默认箭头"
        case .ibeam: return "文本输入"
        case .pointing: return "链接手指"
        case .notAllowed: return "禁止操作"
        case .openHand: return "张手抓移"
        case .closedHand: return "按住拖拽"
        case .copy: return "拖拽复制"
        case .crosshair: return "十字准星"
        }
    }

    var subtitle: String {
        switch self {
        case .arrow: return "Arrow · 日常指向"
        case .ibeam: return "I-Beam · 编辑文字"
        case .pointing: return "Pointing · 点击链接"
        case .notAllowed: return "Not Allowed · 不可用"
        case .openHand: return "Open Hand · 悬停画布"
        case .closedHand: return "Closed Hand · 拖动中"
        case .copy: return "Drag Copy · Option 复制"
        case .crosshair: return "Crosshair · 精准选区"
        }
    }

    var resourceName: String {
        switch self {
        case .arrow: return "naiwa_arrow"
        case .ibeam: return "naiwa_ibeam"
        case .pointing: return "naiwa_pointing"
        case .notAllowed: return "naiwa_notallowed"
        case .openHand: return "naiwa_openhand"
        case .closedHand: return "naiwa_closedhand"
        case .copy: return "naiwa_copy"
        case .crosshair: return "naiwa_crosshair"
        }
    }

    /// CoreGraphics cursor identifiers verified on macOS 26 (Tahoe).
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
        case .openHand:
            return ["com.apple.cursor.12"]
        case .closedHand:
            return ["com.apple.cursor.11"]
        case .copy:
            return ["com.apple.cursor.5"]
        case .crosshair:
            return ["com.apple.cursor.20"]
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
        case .openHand:
            return CGPoint(x: 0.310, y: 0.440)
        case .closedHand:
            return CGPoint(x: 0.340, y: 0.460)
        case .copy:
            return CGPoint(x: 0.155, y: 0.085)
        case .crosshair:
            return CGPoint(x: 0.345, y: 0.375)
        }
    }

    /// Relative size multiplier so each cursor feels balanced visually.
    var sizeMultiplier: CGFloat {
        switch self {
        case .arrow, .copy: return 1.00
        case .ibeam, .notAllowed: return 0.96
        case .pointing, .openHand, .closedHand: return 1.00
        case .crosshair: return 0.96
        }
    }

    var previewNSCursor: NSCursor {
        switch self {
        case .arrow: return .arrow
        case .ibeam: return .iBeam
        case .pointing: return .pointingHand
        case .notAllowed: return .operationNotAllowed
        case .openHand: return .openHand
        case .closedHand: return .closedHand
        case .copy: return .dragCopy
        case .crosshair: return .crosshair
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

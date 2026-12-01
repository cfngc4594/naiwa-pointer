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
    case alias
    case crosshair
    case wait
    case zoomIn
    case zoomOut
    case resizeLR
    case resizeUD
    case resizeNWSE
    case resizeNESW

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
        case .alias: return "创建替身"
        case .crosshair: return "十字准星"
        case .wait: return "彩虹加载"
        case .zoomIn: return "放大镜"
        case .zoomOut: return "缩小镜"
        case .resizeLR: return "左右缩放"
        case .resizeUD: return "上下缩放"
        case .resizeNWSE: return "斜向缩放 ↘"
        case .resizeNESW: return "斜向缩放 ↙"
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
        case .alias: return "Make Alias · 创建替身"
        case .crosshair: return "Crosshair · 精准选区"
        case .wait: return "Wait · 24帧动态转圈"
        case .zoomIn: return "Zoom In · 放大预览"
        case .zoomOut: return "Zoom Out · 缩小预览"
        case .resizeLR: return "Resize ↔ · 水平调节"
        case .resizeUD: return "Resize ↕ · 垂直调节"
        case .resizeNWSE: return "Resize ⤡ · 左上右下"
        case .resizeNESW: return "Resize ⤢ · 右上左下"
        }
    }

    var isAnimated: Bool {
        self == .wait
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
        case .alias: return "naiwa_alias"
        case .crosshair: return "naiwa_crosshair"
        case .wait: return "naiwa_wait"
        case .zoomIn: return "naiwa_zoomin"
        case .zoomOut: return "naiwa_zoomout"
        case .resizeLR: return "naiwa_resize_lr"
        case .resizeUD: return "naiwa_resize_ud"
        case .resizeNWSE: return "naiwa_resize_nwse"
        case .resizeNESW: return "naiwa_resize_nesw"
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
        case .alias:
            return ["com.apple.cursor.2"]
        case .crosshair:
            return ["com.apple.cursor.20"]
        case .wait:
            return ["com.apple.coregraphics.Wait"]
        case .zoomIn:
            return ["com.apple.cursor.42"]
        case .zoomOut:
            return ["com.apple.cursor.43"]
        case .resizeLR:
            return [
                "com.apple.cursor.17", "com.apple.cursor.18", "com.apple.cursor.19",
                "com.apple.cursor.27", "com.apple.cursor.28", "com.apple.cursor.38"
            ]
        case .resizeUD:
            return [
                "com.apple.cursor.21", "com.apple.cursor.22", "com.apple.cursor.23",
                "com.apple.cursor.31", "com.apple.cursor.32", "com.apple.cursor.36"
            ]
        case .resizeNWSE:
            return ["com.apple.cursor.33", "com.apple.cursor.34", "com.apple.cursor.35"]
        case .resizeNESW:
            return ["com.apple.cursor.29", "com.apple.cursor.30", "com.apple.cursor.37"]
        }
    }

    /// Normalized hotspot in [0, 1] x [0, 1] (top-left origin, matching CoreGraphics).
    /// Calibrated directly against the unified 1024x1024 Codex transparent set so visual cues match click points.
    var normalizedHotSpot: CGPoint {
        switch self {
        case .arrow, .copy, .alias:
            return CGPoint(x: 0.180, y: 0.120)
        case .ibeam:
            return CGPoint(x: 0.382, y: 0.480)
        case .pointing:
            return CGPoint(x: 0.188, y: 0.188)
        case .notAllowed:
            return CGPoint(x: 0.338, y: 0.482)
        case .openHand:
            return CGPoint(x: 0.320, y: 0.460)
        case .closedHand:
            return CGPoint(x: 0.380, y: 0.470)
        case .crosshair:
            return CGPoint(x: 0.365, y: 0.402)
        case .wait:
            return CGPoint(x: 0.485, y: 0.485)
        case .zoomIn, .zoomOut:
            return CGPoint(x: 0.372, y: 0.402)
        case .resizeLR:
            return CGPoint(x: 0.435, y: 0.402)
        case .resizeUD:
            return CGPoint(x: 0.370, y: 0.422)
        case .resizeNWSE:
            return CGPoint(x: 0.420, y: 0.425)
        case .resizeNESW:
            return CGPoint(x: 0.470, y: 0.460)
        }
    }

    /// Relative size multiplier so each cursor feels balanced visually.
    var sizeMultiplier: CGFloat {
        switch self {
        case .arrow, .copy, .alias, .pointing, .openHand, .closedHand:
            return 1.00
        case .ibeam, .notAllowed, .crosshair, .wait, .zoomIn, .zoomOut, .resizeLR, .resizeUD, .resizeNWSE, .resizeNESW:
            return 0.96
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
        case .alias: return .dragLink
        case .crosshair: return .crosshair
        case .wait: return .arrow
        case .zoomIn:
            if #available(macOS 15.0, *) { return .zoomIn }
            return .arrow
        case .zoomOut:
            if #available(macOS 15.0, *) { return .zoomOut }
            return .arrow
        case .resizeLR: return .resizeLeftRight
        case .resizeUD: return .resizeUpDown
        case .resizeNWSE:
            if #available(macOS 15.0, *) { return .frameResize(position: .topLeft, directions: .all) }
            return .arrow
        case .resizeNESW:
            if #available(macOS 15.0, *) { return .frameResize(position: .topRight, directions: .all) }
            return .arrow
        }
    }

    private static var bundledImageCache: [String: NSImage] = [:]

    static func loadBundledImage(named name: String) -> NSImage? {
        if let cached = bundledImageCache[name] {
            return cached
        }
        var loaded: NSImage?
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: name, withExtension: "png") {
            loaded = NSImage(contentsOf: url)
        } else if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Cursors") {
            loaded = NSImage(contentsOf: url)
        }
        #endif
        if loaded == nil, let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Cursors") {
            loaded = NSImage(contentsOf: url)
        }
        if loaded == nil, let url = Bundle.main.url(forResource: name, withExtension: "png") {
            loaded = NSImage(contentsOf: url)
        }
        if let loaded {
            bundledImageCache[name] = loaded
        }
        return loaded
    }

    func bundledImage() -> NSImage? {
        Self.loadBundledImage(named: resourceName)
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

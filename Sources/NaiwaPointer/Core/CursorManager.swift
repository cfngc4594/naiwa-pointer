import Foundation
import AppKit
import Combine

@MainActor
final class CursorManager: ObservableObject {
    static let shared = CursorManager()

    @Published var isNaiwaEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isNaiwaEnabled, forKey: Keys.isEnabled)
            if isNaiwaEnabled {
                applyAllEnabledCursors()
            } else {
                restoreAllSystemCursors()
            }
        }
    }

    @Published var cursorSize: Double {
        didSet {
            UserDefaults.standard.set(cursorSize, forKey: Keys.cursorSize)
            if isNaiwaEnabled {
                scheduleDebouncedApplyAll()
            }
        }
    }

    @Published var keepActiveOnQuit: Bool {
        didSet {
            UserDefaults.standard.set(keepActiveOnQuit, forKey: Keys.keepActiveOnQuit)
        }
    }

    @Published var colorPreset: NaiwaColorPreset {
        didSet {
            UserDefaults.standard.set(colorPreset.rawValue, forKey: Keys.colorPreset)
            if isNaiwaEnabled {
                // Only re-apply slots that actually follow the global color (skip slots with individual overrides)
                for slot in CursorSlotID.allCases where enabledSlots.contains(slot) && slotColorOverrides[slot] == nil {
                    apply(slot: slot)
                }
                NSCursor.arrow.set()
            }
        }
    }

    /// Optional per-slot color overrides (slots not in this dict follow global `colorPreset`).
    @Published var slotColorOverrides: [CursorSlotID: NaiwaColorPreset] {
        didSet {
            let encoded = Dictionary(uniqueKeysWithValues: slotColorOverrides.map { ($0.key.rawValue, $0.value.rawValue) })
            UserDefaults.standard.set(encoded, forKey: Keys.slotColorOverrides)
        }
    }

    @Published var enabledSlots: Set<CursorSlotID> {
        didSet {
            let raw = enabledSlots.map(\.rawValue)
            UserDefaults.standard.set(raw, forKey: Keys.enabledSlots)
        }
    }

    private var debounceTask: Task<Void, Never>?

    private enum Keys {
        static let isEnabled = "naiwa.isEnabled"
        static let cursorSize = "naiwa.cursorSize"
        static let keepActiveOnQuit = "naiwa.keepActiveOnQuit"
        static let enabledSlots = "naiwa.enabledSlots"
        static let knownSlots = "naiwa.knownSlots"
        static let colorPreset = "naiwa.colorPreset"
        static let slotColorOverrides = "naiwa.slotColorOverrides"
    }

    private var observers: [NSObjectProtocol] = []
    private var waitPreviewCache: [NaiwaColorPreset: NSImage] = [:]

    private init() {
        let savedSize = UserDefaults.standard.double(forKey: Keys.cursorSize)
        self.cursorSize = savedSize > 0 ? savedSize : CursorSizePreset.standard.size

        if UserDefaults.standard.object(forKey: Keys.keepActiveOnQuit) != nil {
            self.keepActiveOnQuit = UserDefaults.standard.bool(forKey: Keys.keepActiveOnQuit)
        } else {
            self.keepActiveOnQuit = true
        }

        if let rawColor = UserDefaults.standard.string(forKey: Keys.colorPreset),
           let savedColor = NaiwaColorPreset(rawValue: rawColor) {
            self.colorPreset = savedColor
        } else {
            self.colorPreset = .classicYellow
        }

        if let rawOverrides = UserDefaults.standard.dictionary(forKey: Keys.slotColorOverrides) as? [String: String] {
            var parsed: [CursorSlotID: NaiwaColorPreset] = [:]
            for (k, v) in rawOverrides {
                if let slot = CursorSlotID(rawValue: k), let preset = NaiwaColorPreset(rawValue: v) {
                    parsed[slot] = preset
                }
            }
            self.slotColorOverrides = parsed
        } else {
            self.slotColorOverrides = [:]
        }

        let allSlots = Set(CursorSlotID.allCases)
        if let rawSlots = UserDefaults.standard.stringArray(forKey: Keys.enabledSlots) {
            var restored = Set(rawSlots.compactMap(CursorSlotID.init(rawValue:)))
            let previousKnown = Set((UserDefaults.standard.stringArray(forKey: Keys.knownSlots) ?? []).compactMap(CursorSlotID.init(rawValue:)))
            // Automatically enable newly introduced cursor slots on upgrade
            let newlyAdded = allSlots.subtracting(previousKnown)
            restored.formUnion(newlyAdded)
            self.enabledSlots = restored
        } else {
            self.enabledSlots = allSlots
        }
        UserDefaults.standard.set(allSlots.map(\.rawValue), forKey: Keys.knownSlots)

        self.isNaiwaEnabled = false

        // Pre-backup all system cursors on launch while they are still pristine
        for slot in CursorSlotID.allCases {
            for name in slot.systemCursorNames {
                CGSCursorBridge.shared.backupIfNeeded(cursorName: name)
            }
        }

        setupSystemObservers()

        // Restore previous enabled state if user left it active
        if UserDefaults.standard.bool(forKey: Keys.isEnabled) {
            self.isNaiwaEnabled = true
        }
    }

    private func setupSystemObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isNaiwaEnabled else { return }
                try? await Task.sleep(for: .milliseconds(600))
                self.applyAllEnabledCursors()
            }
        }

        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isNaiwaEnabled else { return }
                try? await Task.sleep(for: .milliseconds(300))
                self.applyAllEnabledCursors()
            }
        }

        observers = [wakeObs, screenObs]
    }

    func effectiveColor(for slot: CursorSlotID) -> NaiwaColorPreset {
        slotColorOverrides[slot] ?? colorPreset
    }

    func setColorOverride(_ preset: NaiwaColorPreset?, for slot: CursorSlotID) {
        if let preset {
            if slotColorOverrides[slot] == preset { return }
            slotColorOverrides[slot] = preset
        } else {
            if slotColorOverrides[slot] == nil { return }
            slotColorOverrides.removeValue(forKey: slot)
        }
        if isNaiwaEnabled && enabledSlots.contains(slot) {
            apply(slot: slot)
            NSCursor.arrow.set()
        }
    }

    func clearAllColorOverrides() {
        let affected = Array(slotColorOverrides.keys)
        guard !affected.isEmpty else { return }
        slotColorOverrides.removeAll()
        if isNaiwaEnabled {
            for slot in affected where enabledSlots.contains(slot) {
                apply(slot: slot)
            }
            NSCursor.arrow.set()
        }
    }

    func image(for slot: CursorSlotID) -> NSImage? {
        let preset = effectiveColor(for: slot)
        // For Wait, composite recolored body/hands with the untouched rainbow beachball wheel (cached to avoid SwiftUI flicker)
        if slot == .wait, preset != .classicYellow {
            if let cached = waitPreviewCache[preset] {
                return cached
            }
            if let back = CursorSlotID.loadBundledImage(named: "naiwa_wait_back"),
               let wheel = CursorSlotID.loadBundledImage(named: "naiwa_wait_wheel"),
               let hands = CursorSlotID.loadBundledImage(named: "naiwa_wait_hands") {
                let rBack = NaiwaColorizer.shared.recolor(image: back, cacheKey: "wait_back", preset: preset)
                let rHands = NaiwaColorizer.shared.recolor(image: hands, cacheKey: "wait_hands", preset: preset)
                let composed = composeWaitPreview(back: rBack, wheel: wheel, hands: rHands)
                waitPreviewCache[preset] = composed
                return composed
            }
        }
        guard let base = slot.bundledImage() else { return nil }
        return NaiwaColorizer.shared.recolor(image: base, cacheKey: slot.rawValue, preset: preset)
    }

    private func composeWaitPreview(back: NSImage, wheel: NSImage, hands: NSImage) -> NSImage {
        let size = NSSize(width: 256, height: 256)
        let out = NSImage(size: size)
        out.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        back.draw(in: rect)
        let wx = 0.1963 * size.width
        let wyTop = 0.2373 * size.height
        let ww = 0.4531 * size.width
        let wh = 0.4531 * size.height
        wheel.draw(in: NSRect(x: wx, y: size.height - wyTop - wh, width: ww, height: wh))
        hands.draw(in: rect)
        out.unlockFocus()
        return out
    }

    func isSlotEnabled(_ slot: CursorSlotID) -> Bool {
        enabledSlots.contains(slot)
    }

    func toggleSlot(_ slot: CursorSlotID) {
        if enabledSlots.contains(slot) {
            enabledSlots.remove(slot)
            if isNaiwaEnabled {
                restore(slot: slot)
                NSCursor.arrow.set()
            }
        } else {
            enabledSlots.insert(slot)
            if isNaiwaEnabled {
                apply(slot: slot)
                NSCursor.arrow.set()
            }
        }
    }

    func toggleMaster() {
        isNaiwaEnabled.toggle()
    }

    private func scheduleDebouncedApplyAll() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, let self, self.isNaiwaEnabled else { return }
            self.applyAllEnabledCursors()
        }
    }

    func applyAllEnabledCursors() {
        guard CGSCursorBridge.shared.isAvailable else { return }

        for slot in CursorSlotID.allCases {
            if enabledSlots.contains(slot) {
                apply(slot: slot)
            } else {
                restore(slot: slot)
            }
        }

        // Nudge active arrow cursor so the change is visible immediately
        NSCursor.arrow.set()
    }

    @discardableResult
    private func apply(slot: CursorSlotID) -> Bool {
        let scaled = CGFloat(cursorSize) * slot.sizeMultiplier
        let size = CGSize(width: scaled.rounded(), height: scaled.rounded())

        // Use native 24-frame spinning rainbow wheel animation for .wait
        if slot == .wait,
           let back = CursorSlotID.loadBundledImage(named: "naiwa_wait_back"),
           let wheel = CursorSlotID.loadBundledImage(named: "naiwa_wait_wheel"),
           let hands = CursorSlotID.loadBundledImage(named: "naiwa_wait_hands") {
            let preset = effectiveColor(for: slot)
            let rBack = NaiwaColorizer.shared.recolor(image: back, cacheKey: "wait_back", preset: preset)
            let rHands = NaiwaColorizer.shared.recolor(image: hands, cacheKey: "wait_hands", preset: preset)
            let wheelRect = CGRect(x: 0.1963, y: 0.2373, width: 0.4531, height: 0.4531)
            var ok = true
            for name in slot.systemCursorNames {
                let res = CGSCursorBridge.shared.registerAnimatedWheel(
                    cursorName: name,
                    backImage: rBack,
                    wheelImage: wheel,
                    handsImage: rHands,
                    wheelNormalizedRect: wheelRect,
                    pointSize: size,
                    normalizedHotSpot: slot.normalizedHotSpot,
                    frameCount: 24,
                    frameDuration: 1.0 / 24.0
                )
                ok = ok && res
            }
            return ok
        }

        guard let img = image(for: slot) else { return false }
        var ok = true
        for name in slot.systemCursorNames {
            let res = CGSCursorBridge.shared.register(
                cursorName: name,
                sourceImage: img,
                pointSize: size,
                normalizedHotSpot: slot.normalizedHotSpot
            )
            ok = ok && res
        }
        return ok
    }

    private func restore(slot: CursorSlotID) {
        for name in slot.systemCursorNames {
            CGSCursorBridge.shared.restore(cursorName: name)
        }
    }

    func restoreAllSystemCursors() {
        debounceTask?.cancel()
        for slot in CursorSlotID.allCases {
            restore(slot: slot)
        }
        NSCursor.arrow.set()
    }

    func handleAppTermination() {
        if !keepActiveOnQuit && isNaiwaEnabled {
            restoreAllSystemCursors()
        }
    }
}

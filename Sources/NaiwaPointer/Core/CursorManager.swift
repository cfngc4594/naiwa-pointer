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
                if isSliderDragging {
                    scheduleLiveArrowResize()
                } else {
                    applyLiveArrowNow()
                    scheduleFullApplyAll(delayMs: 60)
                }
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
                applyLiveArrowNow()
                let affected = CursorSlotID.allCases.filter { enabledSlots.contains($0) && slotColorOverrides[$0] == nil }
                applySlotsAsync(affected)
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

    private var isSliderDragging = false
    private var lastLiveResizeTime: CFAbsoluteTime = 0
    private var liveResizeTask: Task<Void, Never>?
    private var fullApplyTask: Task<Void, Never>?
    private var applyGeneration: Int = 0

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
    private var waitFlowPreviewCache: [NaiwaColorPreset: [NSImage]] = [:]

    var hasAnyAnimatedGradient: Bool {
        CursorSlotID.allCases.contains { effectiveColor(for: $0).isAnimatedGradient }
    }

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

        // Always keep all slots enabled since the app uses a clean single global mode switch
        self.enabledSlots = Set(CursorSlotID.allCases)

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

    func previewImage(for slot: CursorSlotID, frameIndex: Int) -> NSImage? {
        let preset = effectiveColor(for: slot)
        let frameCount = 16
        let idx = ((frameIndex % frameCount) + frameCount) % frameCount

        // Always animate Wait's spinning rainbow beachball in UI previews (plus flowing body if gradient preset)
        if slot == .wait {
            if let cached = waitFlowPreviewCache[preset], idx < cached.count {
                return cached[idx]
            }
            if let back = CursorSlotID.loadBundledImage(named: "naiwa_wait_back"),
               let wheel = CursorSlotID.loadBundledImage(named: "naiwa_wait_wheel"),
               let hands = CursorSlotID.loadBundledImage(named: "naiwa_wait_hands") {
                var composed: [NSImage] = []
                composed.reserveCapacity(frameCount)

                if preset.isAnimatedGradient,
                   let rBacks = NaiwaColorizer.shared.previewFrames(for: back, cacheKey: "wait_back", preset: preset, frameCount: frameCount),
                   let rHands = NaiwaColorizer.shared.previewFrames(for: hands, cacheKey: "wait_hands", preset: preset, frameCount: frameCount) {
                    let count = min(rBacks.count, rHands.count)
                    for i in 0..<count {
                        let angle = -CGFloat(i) / CGFloat(count) * 2.0 * .pi
                        composed.append(composeWaitPreview(back: rBacks[i], wheel: wheel, hands: rHands[i], canvasSize: 128, wheelAngleRadians: angle))
                    }
                } else {
                    let rBack = NaiwaColorizer.shared.recolor(image: back, cacheKey: "wait_back", preset: preset)
                    let rHands = NaiwaColorizer.shared.recolor(image: hands, cacheKey: "wait_hands", preset: preset)
                    for i in 0..<frameCount {
                        let angle = -CGFloat(i) / CGFloat(frameCount) * 2.0 * .pi
                        composed.append(composeWaitPreview(back: rBack, wheel: wheel, hands: rHands, canvasSize: 128, wheelAngleRadians: angle))
                    }
                }

                if !composed.isEmpty {
                    waitFlowPreviewCache[preset] = composed
                    return idx < composed.count ? composed[idx] : composed.first
                }
            }
            return image(for: slot)
        }

        guard preset.isAnimatedGradient else {
            return image(for: slot)
        }

        guard let base = slot.bundledImage(),
              let frames = NaiwaColorizer.shared.previewFrames(for: base, cacheKey: slot.rawValue, preset: preset, frameCount: frameCount),
              !frames.isEmpty else {
            return image(for: slot)
        }
        return frames[idx % frames.count]
    }

    private func composeWaitPreview(
        back: NSImage,
        wheel: NSImage,
        hands: NSImage,
        canvasSize: CGFloat = 256,
        wheelAngleRadians: CGFloat = 0
    ) -> NSImage {
        let size = NSSize(width: canvasSize, height: canvasSize)
        let out = NSImage(size: size)
        out.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        back.draw(in: rect)
        let wx = 0.2734 * size.width
        let wyTop = 0.2471 * size.height
        let ww = 0.4336 * size.width
        let wh = 0.4336 * size.height
        let wyBottom = size.height - wyTop - wh
        if wheelAngleRadians != 0, let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.translateBy(x: wx + ww / 2, y: wyBottom + wh / 2)
            ctx.rotate(by: wheelAngleRadians)
            wheel.draw(in: NSRect(x: -ww / 2, y: -wh / 2, width: ww, height: wh))
            ctx.restoreGState()
        } else {
            wheel.draw(in: NSRect(x: wx, y: wyBottom, width: ww, height: wh))
        }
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

    func setSliderDragging(_ dragging: Bool) {
        isSliderDragging = dragging
        guard isNaiwaEnabled else { return }
        if dragging {
            // Cancel any in-flight full batch render while user is actively scrubbing
            fullApplyTask?.cancel()
            applyGeneration += 1
            applyLiveArrowNow()
        } else {
            liveResizeTask?.cancel()
            applyLiveArrowNow()
            applySlotsAsync(CursorSlotID.allCases.filter { enabledSlots.contains($0) })
        }
    }

    /// Ultra-fast (~1ms) live update of ONLY the active Arrow cursor while dragging the slider,
    /// forcing WindowServer to repaint the visible cursor immediately with zero UI stutter.
    private func applyLiveArrowNow() {
        guard isNaiwaEnabled, enabledSlots.contains(.arrow), CGSCursorBridge.shared.isAvailable else { return }
        guard let img = image(for: .arrow),
              let cgSource = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }

        let scaled = CGFloat(cursorSize) * CursorSlotID.arrow.sizeMultiplier
        let size = CGSize(width: scaled.rounded(), height: scaled.rounded())
        guard let rendered = CGSCursorBridge.renderHiDPICGImages(from: cgSource, pointSize: size, scales: [1, 2]) else {
            return
        }
        CGSCursorBridge.shared.registerPrepared(
            cursorNames: CursorSlotID.arrow.systemCursorNames,
            images: rendered,
            pointSize: size,
            normalizedHotSpot: CursorSlotID.arrow.normalizedHotSpot,
            instantly: false
        )
        // Force WindowServer to repaint the active Arrow cursor immediately
        CGSCursorBridge.shared.setActiveRegisteredCursor(named: "com.apple.coregraphics.Arrow")
        lastLiveResizeTime = CFAbsoluteTimeGetCurrent()
    }

    private func scheduleLiveArrowResize() {
        let now = CFAbsoluteTimeGetCurrent()
        let elapsed = now - lastLiveResizeTime
        let minInterval: CFTimeInterval = 0.028 // ~36 fps live cursor scaling

        if elapsed >= minInterval {
            liveResizeTask?.cancel()
            applyLiveArrowNow()
        } else {
            liveResizeTask?.cancel()
            let waitMs = max(5, Int(((minInterval - elapsed) * 1000).rounded()))
            liveResizeTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(waitMs))
                guard !Task.isCancelled, let self, self.isNaiwaEnabled else { return }
                self.applyLiveArrowNow()
            }
        }
    }

    private func scheduleFullApplyAll(delayMs: Int) {
        fullApplyTask?.cancel()
        fullApplyTask = Task { [weak self] in
            if delayMs > 0 {
                try? await Task.sleep(for: .milliseconds(delayMs))
            }
            guard !Task.isCancelled, let self, self.isNaiwaEnabled else { return }
            self.applySlotsAsync(CursorSlotID.allCases.filter { self.enabledSlots.contains($0) })
        }
    }

    private enum SlotRenderInput: Sendable {
        case staticCursor(names: [String], cgImage: CGImage, pointSize: CGSize, hotSpot: CGPoint)
        case animatedFlowCursor(names: [String], baseCG: CGImage, spec: AnimatedGradientSpec, pointSize: CGSize, hotSpot: CGPoint)
        case animatedWait(names: [String], back: CGImage, wheel: CGImage, hands: CGImage, wheelRect: CGRect, pointSize: CGSize, hotSpot: CGPoint)
        case animatedFlowWait(names: [String], back: CGImage, wheel: CGImage, hands: CGImage, wheelRect: CGRect, spec: AnimatedGradientSpec, pointSize: CGSize, hotSpot: CGPoint)
    }

    private struct SlotRenderOutput: Sendable {
        let names: [String]
        let images: [CGImage]
        let pointSize: CGSize
        let hotSpot: CGPoint
        let frameCount: Int
        let frameDuration: Double
    }

    private func buildRenderInputs(for slots: [CursorSlotID]) -> [SlotRenderInput] {
        var inputs: [SlotRenderInput] = []
        inputs.reserveCapacity(slots.count)

        for slot in slots {
            let scaled = CGFloat(cursorSize) * slot.sizeMultiplier
            let size = CGSize(width: scaled.rounded(), height: scaled.rounded())
            let preset = effectiveColor(for: slot)

            if slot == .wait,
               let back = CursorSlotID.loadBundledImage(named: "naiwa_wait_back"),
               let wheel = CursorSlotID.loadBundledImage(named: "naiwa_wait_wheel"),
               let hands = CursorSlotID.loadBundledImage(named: "naiwa_wait_hands") {
                let wheelRect = CGRect(x: 0.2734, y: 0.2471, width: 0.4336, height: 0.4336)
                if let spec = preset.animatedGradientSpec,
                   let backCG = back.cgImage(forProposedRect: nil, context: nil, hints: nil),
                   let wheelCG = wheel.cgImage(forProposedRect: nil, context: nil, hints: nil),
                   let handsCG = hands.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    inputs.append(.animatedFlowWait(
                        names: slot.systemCursorNames,
                        back: backCG,
                        wheel: wheelCG,
                        hands: handsCG,
                        wheelRect: wheelRect,
                        spec: spec,
                        pointSize: size,
                        hotSpot: slot.normalizedHotSpot
                    ))
                    continue
                }
                let rBack = NaiwaColorizer.shared.recolor(image: back, cacheKey: "wait_back", preset: preset)
                let rHands = NaiwaColorizer.shared.recolor(image: hands, cacheKey: "wait_hands", preset: preset)
                if let backCG = rBack.cgImage(forProposedRect: nil, context: nil, hints: nil),
                   let wheelCG = wheel.cgImage(forProposedRect: nil, context: nil, hints: nil),
                   let handsCG = rHands.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    inputs.append(.animatedWait(
                        names: slot.systemCursorNames,
                        back: backCG,
                        wheel: wheelCG,
                        hands: handsCG,
                        wheelRect: wheelRect,
                        pointSize: size,
                        hotSpot: slot.normalizedHotSpot
                    ))
                    continue
                }
            }

            if let spec = preset.animatedGradientSpec,
               let base = slot.bundledImage(),
               let baseCG = base.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                inputs.append(.animatedFlowCursor(
                    names: slot.systemCursorNames,
                    baseCG: baseCG,
                    spec: spec,
                    pointSize: size,
                    hotSpot: slot.normalizedHotSpot
                ))
                continue
            }

            if let img = image(for: slot),
               let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                inputs.append(.staticCursor(
                    names: slot.systemCursorNames,
                    cgImage: cg,
                    pointSize: size,
                    hotSpot: slot.normalizedHotSpot
                ))
            }
        }
        return inputs
    }

    /// Render all requested slots off the main thread so the UI never stutters, then register cleanly on MainActor.
    private func applySlotsAsync(_ slots: [CursorSlotID]) {
        guard CGSCursorBridge.shared.isAvailable, !slots.isEmpty else { return }

        fullApplyTask?.cancel()
        applyGeneration += 1
        let gen = applyGeneration
        let inputs = buildRenderInputs(for: slots)

        fullApplyTask = Task { [weak self] in
            let outputs: [SlotRenderOutput] = await Task.detached(priority: .userInitiated) {
                var results: [SlotRenderOutput] = []
                results.reserveCapacity(inputs.count)
                for input in inputs {
                    if Task.isCancelled { return [] }
                    switch input {
                    case let .staticCursor(names, cgImage, pointSize, hotSpot):
                        if let imgs = CGSCursorBridge.renderHiDPICGImages(from: cgImage, pointSize: pointSize, scales: [1, 2, 3, 4]) {
                            results.append(SlotRenderOutput(
                                names: names,
                                images: imgs,
                                pointSize: pointSize,
                                hotSpot: hotSpot,
                                frameCount: 1,
                                frameDuration: 0.0
                            ))
                        }
                    case let .animatedFlowCursor(names, baseCG, spec, pointSize, hotSpot):
                        if let sheets = NaiwaColorizer.renderAnimatedFlowSpriteSheets(
                            from: baseCG,
                            pointSize: pointSize,
                            spec: spec,
                            scales: [1, 2],
                            frameCount: 24
                        ) {
                            results.append(SlotRenderOutput(
                                names: names,
                                images: sheets,
                                pointSize: pointSize,
                                hotSpot: hotSpot,
                                frameCount: 24,
                                frameDuration: 1.0 / 12.0
                            ))
                        }
                    case let .animatedWait(names, back, wheel, hands, wheelRect, pointSize, hotSpot):
                        if let sheets = CGSCursorBridge.renderAnimatedWheelSpriteSheets(
                            backCG: back,
                            wheelCG: wheel,
                            handsCG: hands,
                            wheelNormalizedRect: wheelRect,
                            pointSize: pointSize,
                            scales: [1, 2, 3],
                            frameCount: 24
                        ) {
                            results.append(SlotRenderOutput(
                                names: names,
                                images: sheets,
                                pointSize: pointSize,
                                hotSpot: hotSpot,
                                frameCount: 24,
                                frameDuration: 1.0 / 24.0
                            ))
                        }
                    case let .animatedFlowWait(names, back, wheel, hands, wheelRect, spec, pointSize, hotSpot):
                        if let sheets = NaiwaColorizer.renderAnimatedFlowWaitSpriteSheets(
                            backCG: back,
                            wheelCG: wheel,
                            handsCG: hands,
                            wheelNormalizedRect: wheelRect,
                            pointSize: pointSize,
                            spec: spec,
                            scales: [1, 2],
                            frameCount: 24
                        ) {
                            results.append(SlotRenderOutput(
                                names: names,
                                images: sheets,
                                pointSize: pointSize,
                                hotSpot: hotSpot,
                                frameCount: 24,
                                frameDuration: 1.0 / 24.0
                            ))
                        }
                    }
                }
                return results
            }.value

            guard !Task.isCancelled, let self, self.isNaiwaEnabled, self.applyGeneration == gen else { return }

            for item in outputs {
                CGSCursorBridge.shared.registerPrepared(
                    cursorNames: item.names,
                    images: item.images,
                    pointSize: item.pointSize,
                    normalizedHotSpot: item.hotSpot,
                    frameCount: item.frameCount,
                    frameDuration: item.frameDuration,
                    instantly: false
                )
            }
            CGSCursorBridge.shared.setActiveRegisteredCursor(named: "com.apple.coregraphics.Arrow")
        }
    }

    func applyAllEnabledCursors() {
        guard CGSCursorBridge.shared.isAvailable else { return }

        applyLiveArrowNow()
        let toApply = CursorSlotID.allCases.filter { enabledSlots.contains($0) }
        for slot in CursorSlotID.allCases where !enabledSlots.contains(slot) {
            restore(slot: slot)
        }
        applySlotsAsync(toApply)
    }

    @discardableResult
    private func apply(slot: CursorSlotID) -> Bool {
        applySlotsAsync([slot])
        return true
    }

    private func restore(slot: CursorSlotID) {
        for name in slot.systemCursorNames {
            CGSCursorBridge.shared.restore(cursorName: name)
        }
    }

    func restoreAllSystemCursors() {
        liveResizeTask?.cancel()
        fullApplyTask?.cancel()
        applyGeneration += 1
        CGSCursorBridge.shared.unregisterAllHIServicesCursors()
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

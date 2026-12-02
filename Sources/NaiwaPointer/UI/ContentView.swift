import SwiftUI
import AppKit

private enum ColorScope: String, CaseIterable {
    case all = "全部"
    case single = "仅当前"
}

struct ContentView: View {
    @ObservedObject var manager: CursorManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedSlot: CursorSlotID = .arrow
    @State private var colorScope: ColorScope = .all

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    /// Smooth 1pt-precision binding without discrete tick marks on the macOS slider.
    private var smoothSizeBinding: Binding<Double> {
        Binding(
            get: { manager.cursorSize },
            set: { newVal in
                let rounded = newVal.rounded()
                if rounded != manager.cursorSize {
                    manager.cursorSize = rounded
                }
            }
        )
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Refined layered macOS canvas
            VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Subtle top-down ambient sheen for depth
            LinearGradient(
                colors: [
                    colorScheme == .dark ? Color.white.opacity(0.03) : Color.white.opacity(0.35),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()

            if manager.hasAnyAnimatedGradient {
                TimelineView(.periodic(from: .now, by: 1.0 / 8.0)) { context in
                    let frame = Int(context.date.timeIntervalSinceReferenceDate * 8.0) % 16
                    mainSplitContent(animFrame: frame)
                }
            } else {
                mainSplitContent(animFrame: 0)
            }

            // Crafted pill toggle flush with macOS traffic lights
            masterStatusPill
                .padding(.top, 7)
                .padding(.trailing, 14)
                .ignoresSafeArea(.container, edges: .top)
        }
        .frame(width: 760)
    }

    private func mainSplitContent(animFrame: Int) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Left: Floating macOS Tahoe-style frosted sidebar card (matches exact height of 4x4 grid)
            sidebarCard(animFrame: animFrame)
                .frame(width: 232)

            // Right: Airy 4x4 cursor gallery (drives the exact vertical height of the HStack)
            cursorGridPane(animFrame: animFrame)
                .frame(maxWidth: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .padding(.leading, 12)
        .padding(.trailing, 14)
    }

    // MARK: - Top-Right 2-Segment Mode Switcher

    private var masterStatusPill: some View {
        let isOn = manager.isNaiwaEnabled
        let isDark = colorScheme == .dark
        let trackFill = isDark ? Color.white.opacity(0.065) : Color.black.opacity(0.055)
        let activeFill = isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.95)
        let trackStroke = isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)

        return HStack(spacing: 2) {
            Button {
                if isOn {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        manager.isNaiwaEnabled = false
                    }
                }
            } label: {
                Text("系统默认")
                    .font(.system(size: 11, weight: !isOn ? .semibold : .regular))
                    .foregroundStyle(!isOn ? .primary : .secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(
                        Capsule(style: .continuous)
                            .fill(!isOn ? activeFill : Color.clear)
                    )
            }
            .buttonStyle(.plain)

            Button {
                if !isOn {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        manager.isNaiwaEnabled = true
                    }
                }
            } label: {
                Text("奶蛙光标")
                    .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? .primary : .secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isOn ? activeFill : Color.clear)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(2)
        .background(Capsule(style: .continuous).fill(trackFill))
        .overlay(Capsule(style: .continuous).strokeBorder(trackStroke, lineWidth: 0.75))
    }

    // MARK: - Left Floating Sidebar Card

    private func sidebarCard(animFrame: Int) -> some View {
        let slot = selectedSlot
        let overridePreset = manager.slotColorOverrides[slot]
        let effectivePreset = manager.effectiveColor(for: slot)
        let rgb = effectivePreset.swatchRGB
        let subtleTint = Color(red: rgb.0, green: rgb.1, blue: rgb.2)

        return VStack(alignment: .leading, spacing: 0) {
            // 1. Selected cursor header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [subtleTint.opacity(0.16), Color.primary.opacity(0.04)],
                                center: .center,
                                startRadius: 4,
                                endRadius: 32
                            )
                        )
                    if let img = manager.previewImage(for: slot, frameIndex: animFrame) {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 40, height: 40)
                            .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    }
                }
                .frame(width: 50, height: 50)
                .hoverSlotCursor(slot)

                VStack(alignment: .leading, spacing: 3) {
                    Text(slot.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text(overridePreset.map { "\($0.title) · 单独" } ?? "跟随\(manager.colorPreset.title)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            Divider()
                .opacity(0.35)
                .padding(.vertical, 16)

            // 2. Unified 12-color palette
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("配色")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    HStack(spacing: 2) {
                        ForEach(ColorScope.allCases, id: \.self) { scope in
                            let active = colorScope == scope
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    colorScope = scope
                                }
                            } label: {
                                Text(scope.rawValue)
                                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                                    .foregroundStyle(active ? .primary : .secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                            .fill(active ? (colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.9)) : Color.clear)
                                            .shadow(color: active ? Color.black.opacity(0.10) : .clear, radius: 1.5, y: 0.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                }

                LazyVGrid(columns: colorColumns, spacing: 10) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        let selected: Bool = {
                            switch colorScope {
                            case .all:
                                return manager.colorPreset == preset
                            case .single:
                                return effectivePreset == preset
                            }
                        }()

                        ColorSwatchDot(preset: preset, isSelected: selected) {
                            withAnimation(.easeOut(duration: 0.15)) {
                                switch colorScope {
                                case .all:
                                    manager.colorPreset = preset
                                case .single:
                                    manager.setColorOverride(preset, for: slot)
                                }
                            }
                        }
                    }
                }

                if colorScope == .all && !manager.slotColorOverrides.isEmpty {
                    Button("全部统一为\(manager.colorPreset.title)") {
                        manager.clearAllColorOverrides()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                } else if colorScope == .single && overridePreset != nil {
                    Button("恢复跟随全局") {
                        manager.setColorOverride(nil, for: slot)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 16)

            Divider()
                .opacity(0.35)
                .padding(.bottom, 14)

            // 3. Silky-smooth tickless size slider anchored cleanly at bottom
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("尺寸")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(manager.cursorSize)) pt")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(value: smoothSizeBinding, in: 32...80, onEditingChanged: { editing in
                    manager.setSliderDragging(editing)
                })
                    .controlSize(.small)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.045) : Color.white.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.85),
                            colorScheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.06)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
    }

    // MARK: - Right 4x4 Cursor Grid

    private func cursorGridPane(animFrame: Int) -> some View {
        LazyVGrid(columns: gridColumns, spacing: 10) {
            ForEach(CursorSlotID.allCases) { slot in
                CursorTile(
                    slot: slot,
                    image: manager.previewImage(for: slot, frameIndex: animFrame),
                    isSelected: selectedSlot == slot
                ) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selectedSlot = slot
                    }
                }
                .equatable()
            }
        }
    }
}

// MARK: - Refined Cursor Tile

private struct CursorTile: View, Equatable {
    let slot: CursorSlotID
    let image: NSImage?
    let isSelected: Bool
    let onSelect: () -> Void

    static func == (lhs: CursorTile, rhs: CursorTile) -> Bool {
        lhs.slot == rhs.slot &&
        lhs.isSelected == rhs.isSelected &&
        lhs.image === rhs.image
    }

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 6) {
                Group {
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 64, height: 64)
                            .shadow(
                                color: Color.black.opacity(isSelected ? 0.24 : (isHovered ? 0.18 : 0.10)),
                                radius: isSelected ? 7 : 4,
                                y: isSelected ? 4 : 2
                            )
                            .scaleEffect(isHovered ? 1.04 : 1.0)
                    } else {
                        Color.clear.frame(width: 64, height: 64)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

                Text(slot.title)
                    .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(tileFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(tileBorder, lineWidth: 0.75)
            )
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .hoverSlotCursor(slot)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var tileFill: Color {
        if isSelected {
            return colorScheme == .dark ? Color.white.opacity(0.085) : Color.white.opacity(0.78)
        } else if isHovered {
            return colorScheme == .dark ? Color.white.opacity(0.04) : Color.white.opacity(0.45)
        }
        return .clear
    }

    private var tileBorder: LinearGradient {
        if isSelected {
            return LinearGradient(
                colors: [
                    colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.12),
                    colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(colors: [.clear, .clear], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Refined Color Swatch Dot

private struct ColorSwatchDot: View {
    let preset: NaiwaColorPreset
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let rgb = preset.swatchRGB
        let color = Color(red: rgb.0, green: rgb.1, blue: rgb.2)

        Button(action: action) {
            ZStack {
                if isSelected {
                    Circle()
                        .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.85) : Color.black.opacity(0.65), lineWidth: 1.5)
                        .frame(width: 23, height: 23)
                }
                if let gradRGBs = preset.swatchGradientRGBs {
                    let stops = gradRGBs.map { Color(red: $0.0, green: $0.1, blue: $0.2) }
                    Group {
                        if preset == .rainbowFlow {
                            Circle()
                                .fill(AngularGradient(colors: stops, center: .center))
                        } else {
                            Circle()
                                .fill(LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                    .frame(width: isSelected ? 16 : 18, height: isSelected ? 16 : 18)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.24 : 0.45), lineWidth: 0.7)
                    )
                } else {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.95), color],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: isSelected ? 16 : 18, height: isSelected ? 16 : 18)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.35), lineWidth: 0.6)
                        )
                }
            }
            .frame(width: 23, height: 23)
        }
        .buttonStyle(.plain)
        .help(preset.title)
    }
}

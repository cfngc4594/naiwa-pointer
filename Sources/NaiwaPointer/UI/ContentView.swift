import SwiftUI
import AppKit

private enum ColorScope: String, CaseIterable {
    case all = "全部"
    case single = "仅当前"
}

struct ContentView: View {
    @ObservedObject var manager: CursorManager
    @State private var selectedSlot: CursorSlotID = .arrow
    @State private var colorScope: ColorScope = .all

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow)
                .ignoresSafeArea()

            HStack(spacing: 0) {
                // Left: Airy minimal sidebar
                sidebarPane
                    .frame(width: 226)
                    .frame(maxHeight: .infinity)
                    .background(Color.primary.opacity(0.02))

                Divider().opacity(0.45)

                // Right: Pure borderless 3x4 cursor grid
                cursorGridPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.container, edges: .top)

            // Master switch aligned flush with macOS traffic lights at top-right
            HStack(spacing: 7) {
                Circle()
                    .fill(manager.isNaiwaEnabled ? NaiwaTheme.mint : Color.secondary.opacity(0.35))
                    .frame(width: 6, height: 6)
                Text(manager.isNaiwaEnabled ? "已开启" : "系统默认")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Toggle("", isOn: $manager.isNaiwaEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(NaiwaTheme.gold)
            }
            .padding(.top, 6)
            .padding(.trailing, 14)
            .ignoresSafeArea(.container, edges: .top)
        }
        .frame(width: 740, height: 422)
    }

    // MARK: - Left Sidebar

    private var sidebarPane: some View {
        let slot = selectedSlot
        let isSlotOn = manager.isSlotEnabled(slot)
        let overridePreset = manager.slotColorOverrides[slot]

        return VStack(alignment: .leading, spacing: 22) {
            // 1. Selected cursor header
            HStack(spacing: 11) {
                if let img = manager.image(for: slot) {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 44, height: 44)
                        .opacity(isSlotOn ? 1.0 : 0.38)
                        .hoverCursor(slot.previewNSCursor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(slot.title)
                        .font(.system(size: 14, weight: .semibold))
                    Text(overridePreset.map { "\($0.title) · 单独" } ?? manager.colorPreset.title)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { isSlotOn },
                    set: { _ in manager.toggleSlot(slot) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(NaiwaTheme.gold)
            }

            Divider().opacity(0.45)

            // 2. Unified single color palette (All / Current)
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    Text("配色")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    HStack(spacing: 2) {
                        ForEach(ColorScope.allCases, id: \.self) { scope in
                            let active = colorScope == scope
                            Button {
                                colorScope = scope
                            } label: {
                                Text(scope.rawValue)
                                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                                    .foregroundStyle(active ? .primary : .secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(active ? Color.primary.opacity(0.11) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                }

                LazyVGrid(columns: colorColumns, spacing: 10) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        let selected: Bool = {
                            switch colorScope {
                            case .all:
                                return manager.colorPreset == preset
                            case .single:
                                return manager.effectiveColor(for: slot) == preset
                            }
                        }()

                        ColorSwatchDot(preset: preset, isSelected: selected) {
                            switch colorScope {
                            case .all:
                                manager.colorPreset = preset
                            case .single:
                                manager.setColorOverride(preset, for: slot)
                            }
                        }
                    }
                }

                // Subtle reset action only when needed
                if colorScope == .all && !manager.slotColorOverrides.isEmpty {
                    Button("全部统一为\(manager.colorPreset.title)") {
                        manager.clearAllColorOverrides()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                } else if colorScope == .single && overridePreset != nil {
                    Button("恢复跟随全局") {
                        manager.setColorOverride(nil, for: slot)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }

            Divider().opacity(0.45)

            // 3. Clean single size slider
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("尺寸")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(manager.cursorSize)) pt")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }

                Slider(value: $manager.cursorSize, in: 32...80, step: 2)
                    .tint(NaiwaTheme.gold)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 40) // Clean clearance below traffic lights
        .padding(.bottom, 18)
    }

    // MARK: - Right Borderless 3x4 Grid

    private var cursorGridPane: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(CursorSlotID.allCases) { slot in
                    CursorTile(
                        slot: slot,
                        image: manager.image(for: slot),
                        isSelected: selectedSlot == slot,
                        isEnabled: manager.isSlotEnabled(slot),
                        overrideColor: manager.slotColorOverrides[slot]
                    ) {
                        selectedSlot = slot
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 36) // Symmetrical top clearance with traffic lights & top-right toggle
        .padding(.bottom, 16)
    }
}

// MARK: - Borderless Airy Cursor Tile

private struct CursorTile: View {
    let slot: CursorSlotID
    let image: NSImage?
    let isSelected: Bool
    let isEnabled: Bool
    let overrideColor: NaiwaColorPreset?
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if let image {
                            Image(nsImage: image)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 72, height: 72)
                                .saturation(isEnabled ? 1.0 : 0.15)
                                .opacity(isEnabled ? 1.0 : 0.36)
                        } else {
                            Color.clear.frame(width: 72, height: 72)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)

                    if let overrideColor {
                        let rgb = overrideColor.swatchRGB
                        Circle()
                            .fill(Color(red: rgb.0, green: rgb.1, blue: rgb.2))
                            .frame(width: 6, height: 6)
                            .padding(.top, 2)
                            .padding(.trailing, 2)
                    }
                }

                Text(slot.title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isEnabled ? (isSelected ? .primary : .secondary) : .tertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : (isHovered ? Color.primary.opacity(0.045) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.primary.opacity(0.18) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .hoverCursor(slot.previewNSCursor)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Refined Color Swatch Dot

private struct ColorSwatchDot: View {
    let preset: NaiwaColorPreset
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let rgb = preset.swatchRGB
        let color = Color(red: rgb.0, green: rgb.1, blue: rgb.2)

        Button(action: action) {
            ZStack {
                if isSelected {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.6)
                        .frame(width: 22, height: 22)
                }
                Circle()
                    .fill(color)
                    .frame(width: isSelected ? 15 : 17, height: isSelected ? 15 : 17)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.6)
                    )
            }
            .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .help(preset.title)
    }
}

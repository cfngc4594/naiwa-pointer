import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var manager: CursorManager
    @State private var selectedSlot: CursorSlotID = .arrow

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Divider().opacity(0.6)

                HStack(spacing: 0) {
                    // Left: Clean 3x4 cursor grid
                    cursorGridPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider().opacity(0.6)

                    // Right: Direct-manipulation inspector
                    inspectorPane
                        .frame(width: 248)
                        .frame(maxHeight: .infinity)
                        .background(Color.primary.opacity(0.02))
                }
            }
        }
        .frame(width: 780, height: 540)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Spacer().frame(width: 64) // Room for macOS traffic lights

            Text("奶蛙光标")
                .font(.system(size: 14, weight: .semibold))

            Circle()
                .fill(manager.isNaiwaEnabled ? NaiwaTheme.mint : Color.secondary.opacity(0.35))
                .frame(width: 7, height: 7)

            Text(manager.isNaiwaEnabled ? "已开启" : "系统默认")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Spacer()

            Toggle("", isOn: $manager.isNaiwaEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(NaiwaTheme.gold)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }

    // MARK: - Left Grid Pane (3x4)

    private var cursorGridPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("全部光标")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("点选调整单个光标，悬停可预览")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(CursorSlotID.allCases) { slot in
                    CursorTile(
                        slot: slot,
                        image: manager.image(for: slot),
                        isSelected: selectedSlot == slot,
                        isEnabled: manager.isSlotEnabled(slot),
                        isMasterEnabled: manager.isNaiwaEnabled,
                        overrideColor: manager.slotColorOverrides[slot]
                    ) {
                        selectedSlot = slot
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
    }

    // MARK: - Right Inspector Pane

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section 1: Selected Cursor (direct 1-click editing)
            selectedCursorSection

            Divider().opacity(0.6)

            // Section 2: Global Settings
            globalSettingsSection

            Spacer(minLength: 0)
        }
        .padding(16)
    }

    private var selectedCursorSection: some View {
        let slot = selectedSlot
        let isSlotOn = manager.isSlotEnabled(slot)
        let overridePreset = manager.slotColorOverrides[slot]
        let hasCustomImage = manager.customImagePaths[slot] != nil

        return VStack(alignment: .leading, spacing: 12) {
            // Header row: preview + title + direct enable switch
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                    if let img = manager.image(for: slot) {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 44, height: 44)
                            .opacity(isSlotOn ? 1.0 : 0.4)
                    }
                }
                .frame(width: 54, height: 54)
                .hoverCursor(slot.previewNSCursor)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(slot.title)
                            .font(.system(size: 14, weight: .semibold))
                        if slot.isAnimated {
                            Text("动态")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(NaiwaTheme.goldDeep)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(NaiwaTheme.gold.opacity(0.16)))
                        }
                    }
                    Text(overridePreset.map { "单独配色 · \($0.title)" } ?? "跟随全局配色")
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

            // Per-cursor 1-click color grid
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("单独配色")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if overridePreset != nil {
                        Button("跟随全局") {
                            manager.setColorOverride(nil, for: slot)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    }
                }

                LazyVGrid(columns: colorColumns, spacing: 8) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        ColorSwatchDot(
                            preset: preset,
                            isSelected: overridePreset == preset
                        ) {
                            manager.setColorOverride(preset, for: slot)
                        }
                    }
                }
            }

            // Custom PNG action
            HStack(spacing: 8) {
                Button {
                    pickCustomPNG(for: slot)
                } label: {
                    Text(hasCustomImage ? "更换图片…" : "自定义 PNG…")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)

                if hasCustomImage {
                    Button {
                        manager.resetCustomImage(for: slot)
                    } label: {
                        Text("还原")
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var globalSettingsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Global size
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("全局尺寸")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(manager.cursorSize)) pt")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(value: $manager.cursorSize, in: 32...80, step: 2)
                    .tint(NaiwaTheme.gold)

                HStack(spacing: 6) {
                    ForEach(CursorSizePreset.allCases) { preset in
                        let selected = abs(manager.cursorSize - preset.size) < 1.5
                        Button {
                            manager.cursorSize = preset.size
                        } label: {
                            Text(preset.rawValue)
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .foregroundStyle(selected ? Color.black.opacity(0.85) : .secondary)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selected ? NaiwaTheme.gold : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Global color
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("全局配色 · \(manager.colorPreset.title)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !manager.slotColorOverrides.isEmpty {
                        Button("全部统一") {
                            manager.clearAllColorOverrides()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    }
                }

                LazyVGrid(columns: colorColumns, spacing: 8) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        ColorSwatchDot(
                            preset: preset,
                            isSelected: manager.colorPreset == preset
                        ) {
                            manager.colorPreset = preset
                        }
                    }
                }
            }

            // Keep active on quit
            HStack {
                Text("退出后保持光标")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("", isOn: $manager.keepActiveOnQuit)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(NaiwaTheme.gold)
            }
        }
    }

    // MARK: - Helpers

    private func pickCustomPNG(for slot: CursorSlotID) {
        let panel = NSOpenPanel()
        panel.title = "选择「\(slot.title)」自定义光标图片 (建议透明 PNG)"
        panel.allowedContentTypes = [.png, .tiff, .icns]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            manager.importCustomImage(for: slot, from: url)
        }
    }
}

// MARK: - Minimal Cursor Tile

private struct CursorTile: View {
    let slot: CursorSlotID
    let image: NSImage?
    let isSelected: Bool
    let isEnabled: Bool
    let isMasterEnabled: Bool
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
                                .opacity(isEnabled ? 1.0 : 0.4)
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
                            .frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 0.8))
                            .padding(.top, 2)
                            .padding(.trailing, 2)
                    }
                }

                Text(slot.title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isEnabled ? .primary : .tertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : (isHovered ? Color.primary.opacity(0.05) : Color.primary.opacity(0.025)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isSelected ? NaiwaTheme.gold : Color.primary.opacity(isHovered ? 0.14 : 0.06),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .hoverCursor(slot.previewNSCursor)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Color Swatch Dot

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
                        .strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.8)
                        .frame(width: 24, height: 24)
                }
                Circle()
                    .fill(color)
                    .frame(width: isSelected ? 17 : 19, height: isSelected ? 17 : 19)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.7)
                    )
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .help(preset.title)
    }
}

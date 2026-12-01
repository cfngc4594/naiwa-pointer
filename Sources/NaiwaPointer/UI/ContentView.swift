import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var manager: CursorManager
    @State private var floatOffset: CGFloat = 0
    @State private var playgroundText: String = "在这里点一下，试试奶蛙思考 I-Beam 光标"
    @State private var showTipPopover = false

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var activeAccent: Color {
        let rgb = manager.colorPreset.swatchRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Subtle ambient glow adapting to the active Naiwa color
            RadialGradient(
                colors: [
                    activeAccent.opacity(manager.isNaiwaEnabled ? 0.17 : 0.06),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.4), value: manager.isNaiwaEnabled)
            .animation(.easeInOut(duration: 0.35), value: manager.colorPreset)

            VStack(spacing: 14) {
                heroHeader
                controlsBar
                ScrollView(.vertical, showsIndicators: false) {
                    cursorGrid
                        .padding(.vertical, 2)
                }
                playgroundBar
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
        .frame(minWidth: 780, idealWidth: 830, maxWidth: 960, minHeight: 720, idealHeight: 790, maxHeight: 920)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                floatOffset = -5
            }
        }
    }

    // MARK: - Hero Card

    private var heroHeader: some View {
        HStack(spacing: 18) {
            // Mascot stage
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: manager.isNaiwaEnabled
                                ? [NaiwaTheme.goldSoft.opacity(0.32), NaiwaTheme.gold.opacity(0.14)]
                                : [Color.primary.opacity(0.06), Color.primary.opacity(0.03)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(
                                manager.isNaiwaEnabled ? NaiwaTheme.gold.opacity(0.45) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    )

                if let mascot = manager.image(for: .arrow) {
                    Image(nsImage: mascot)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 70, height: 70)
                        .shadow(color: Color.black.opacity(0.18), radius: 8, y: 4)
                        .offset(y: manager.isNaiwaEnabled ? floatOffset : 0)
                        .saturation(manager.isNaiwaEnabled ? 1.0 : 0.35)
                        .opacity(manager.isNaiwaEnabled ? 1.0 : 0.72)
                        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: manager.isNaiwaEnabled)
                }
            }
            .frame(width: 86, height: 86)

            // Title & live status
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text("奶蛙光标")
                        .font(.system(size: 24, weight: .bold, design: .rounded))

                    statusPill
                }

                Text("一键切换全局 macOS 奶蛙主题光标，支持 Retina 高清渲染与休眠自动保持")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(manager.statusMessage)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.tertiary)

                    Button {
                        showTipPopover.toggle()
                    } label: {
                        Label("使用提示", systemImage: "questionmark.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showTipPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("macOS 全局光标小贴士")
                                .font(.headline)
                            Text("• 若此前在「系统设置 → 辅助功能 → 显示 → 指针」修改过指针颜色，建议先点一次「还原颜色」，再开启奶蛙光标效果最佳。")
                            Text("• 顶部菜单栏也常驻快捷开关，随时一键切换回系统默认。")
                            Text("• 点击任意卡片右上角「替换」可导入自定义透明 PNG。")
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(14)
                        .frame(width: 310)
                    }
                }
            }

            Spacer(minLength: 10)

            // Primary action button
            VStack(alignment: .trailing, spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        manager.toggleMaster()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: manager.isNaiwaEnabled ? "sparkles" : "cursorarrow.click.2")
                            .font(.system(size: 14, weight: .semibold))
                        Text(manager.isNaiwaEnabled ? "已开启奶蛙" : "开启奶蛙光标")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .foregroundStyle(manager.isNaiwaEnabled ? Color.black.opacity(0.88) : Color.primary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                manager.isNaiwaEnabled
                                    ? LinearGradient(colors: [NaiwaTheme.goldSoft, NaiwaTheme.gold], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [Color.primary.opacity(0.11), Color.primary.opacity(0.07)], startPoint: .top, endPoint: .bottom)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                manager.isNaiwaEnabled ? NaiwaTheme.goldDeep.opacity(0.4) : Color.primary.opacity(0.14),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: manager.isNaiwaEnabled ? NaiwaTheme.gold.opacity(0.32) : .clear, radius: 10, y: 4)
                }
                .buttonStyle(.plain)

                if manager.isNaiwaEnabled {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            manager.isNaiwaEnabled = false
                        }
                    } label: {
                        Text("恢复系统默认")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: NaiwaTheme.cardCorner, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: NaiwaTheme.cardCorner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var statusPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(manager.isNaiwaEnabled ? NaiwaTheme.mint : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
            Text(manager.isNaiwaEnabled ? "已生效" : "系统默认")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(manager.isNaiwaEnabled ? NaiwaTheme.mint : .secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(manager.isNaiwaEnabled ? NaiwaTheme.mint.opacity(0.14) : Color.primary.opacity(0.06))
        )
    }

    // MARK: - Controls Bar

    private var controlsBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                // Size slider
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    Text("尺寸")
                        .font(.system(size: 12.5, weight: .medium))

                    Slider(value: $manager.cursorSize, in: 32...80, step: 2)
                        .tint(activeAccent)
                        .frame(width: 140)

                    Text("\(Int(manager.cursorSize)) pt")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                Divider()
                    .frame(height: 16)

                // Quick size presets
                HStack(spacing: 5) {
                    ForEach(CursorSizePreset.allCases) { preset in
                        let selected = abs(manager.cursorSize - preset.size) < 1.5
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                manager.cursorSize = preset.size
                            }
                        } label: {
                            Text(preset.rawValue)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? Color.black.opacity(0.85) : .secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? NaiwaTheme.gold : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                // Keep active on quit toggle
                Toggle(isOn: $manager.keepActiveOnQuit) {
                    Text("退出后保持")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(NaiwaTheme.gold)
            }

            Divider()
                .opacity(0.45)

            // Naiwa color swatch selector
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(activeAccent)
                    Text("奶蛙换色")
                        .font(.system(size: 12.5, weight: .medium))
                }

                HStack(spacing: 7) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        let selected = manager.colorPreset == preset
                        let rgb = preset.swatchRGB
                        let swatchColor = Color(red: rgb.0, green: rgb.1, blue: rgb.2)

                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                manager.colorPreset = preset
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(swatchColor)
                                    .frame(width: 12, height: 12)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                                    )
                                    .shadow(color: swatchColor.opacity(0.4), radius: 2, y: 1)

                                Text(preset.title)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .primary : .secondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? swatchColor.opacity(0.18) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(selected ? swatchColor.opacity(0.65) : Color.clear, lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                if !manager.slotColorOverrides.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            manager.clearAllColorOverrides()
                        }
                    } label: {
                        Text("全部统一")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    // MARK: - Cursor Gallery Grid

    private var cursorGrid: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(CursorSlotID.allCases) { slot in
                CursorCardView(
                    slot: slot,
                    image: manager.image(for: slot),
                    isMasterEnabled: manager.isNaiwaEnabled,
                    isSlotEnabled: manager.isSlotEnabled(slot),
                    hasCustomImage: manager.customImagePaths[slot] != nil,
                    effectiveColor: manager.effectiveColor(for: slot),
                    colorOverride: manager.slotColorOverrides[slot],
                    onToggle: { manager.toggleSlot(slot) },
                    onSelectColor: { preset in manager.setColorOverride(preset, for: slot) },
                    onImport: { pickCustomPNG(for: slot) },
                    onResetImage: { manager.resetCustomImage(for: slot) }
                )
            }
        }
    }

    // MARK: - Interactive Playground

    private var playgroundBar: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("实时试玩区", systemImage: "hand.point.up.left.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Text("将鼠标移到任意卡片或下方控件上，立即体验全部 12 种奶蛙光标")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 8) {
                // 1. I-Beam text field
                HStack(spacing: 6) {
                    Image(systemName: "character.cursor.ibeam")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NaiwaTheme.goldDeep)
                    TextField("试试文本光标...", text: $playgroundText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                )

                // 2. Pointing hand link
                Button {
                    if !manager.isNaiwaEnabled {
                        manager.isNaiwaEnabled = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.point.up.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("手指")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(NaiwaTheme.goldDeep)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(NaiwaTheme.gold.opacity(0.14))
                    )
                }
                .buttonStyle(.plain)
                .hoverCursor(.pointingHand)

                // 3. Open / Closed Hand grab test
                GrabTestPill()

                // 4. Copy cursor
                HStack(spacing: 5) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NaiwaTheme.mint)
                    Text("复制")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(NaiwaTheme.mint.opacity(0.10))
                )
                .hoverCursor(.dragCopy)

                // 5. Crosshair cursor
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text("准星")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .hoverCursor(.crosshair)

                // 6. Not allowed badge
                HStack(spacing: 5) {
                    Image(systemName: "nosign")
                        .font(.system(size: 11, weight: .semibold))
                    Text("禁止")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.red.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.16), lineWidth: 1)
                )
                .hoverCursor(.operationNotAllowed)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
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

// MARK: - Cursor Card

private struct CursorCardView: View {
    let slot: CursorSlotID
    let image: NSImage?
    let isMasterEnabled: Bool
    let isSlotEnabled: Bool
    let hasCustomImage: Bool
    let effectiveColor: NaiwaColorPreset
    let colorOverride: NaiwaColorPreset?
    let onToggle: () -> Void
    let onSelectColor: (NaiwaColorPreset?) -> Void
    let onImport: () -> Void
    let onResetImage: () -> Void

    @State private var isHovered = false

    private var isActive: Bool {
        isMasterEnabled && isSlotEnabled
    }

    private var cardAccent: Color {
        let rgb = effectiveColor.swatchRGB
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private var previewCursor: NSCursor {
        slot.previewNSCursor
    }

    var body: some View {
        VStack(spacing: 7) {
            // Top bar with subtle custom-image & per-slot color menu
            HStack(spacing: 5) {
                Circle()
                    .fill(isActive ? cardAccent : Color.secondary.opacity(0.28))
                    .frame(width: 7, height: 7)

                if slot.isAnimated {
                    Text("动态")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(NaiwaTheme.goldDeep)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(NaiwaTheme.gold.opacity(0.18))
                        )
                }

                if let override = colorOverride {
                    Text(override.title)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(cardAccent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(cardAccent.opacity(0.16))
                        )
                }

                Spacer()

                Menu {
                    Menu("单独换色") {
                        Button {
                            onSelectColor(nil)
                        } label: {
                            HStack {
                                Text("跟随全局配色")
                                if colorOverride == nil {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        Divider()
                        ForEach(NaiwaColorPreset.allCases) { preset in
                            Button {
                                onSelectColor(preset)
                            } label: {
                                HStack {
                                    Text(preset.title)
                                    if colorOverride == preset {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    Divider()

                    Button("替换为自定义 PNG…", action: onImport)
                    if hasCustomImage {
                        Button("恢复奶蛙原图", action: onResetImage)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            Circle().fill(Color.primary.opacity(isHovered ? 0.08 : 0.0))
                        )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
            }

            // Sprite preview stage
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                isActive ? cardAccent.opacity(0.24) : Color.primary.opacity(0.06),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 5,
                            endRadius: 48
                        )
                    )
                    .frame(width: 88, height: 88)

                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 78, height: 78)
                        .shadow(color: Color.black.opacity(isHovered ? 0.24 : 0.14), radius: isHovered ? 10 : 6, y: isHovered ? 5 : 3)
                        .scaleEffect(isHovered ? 1.07 : 1.0)
                        .saturation(isSlotEnabled ? 1.0 : 0.25)
                        .opacity(isSlotEnabled ? 1.0 : 0.55)
                }
            }
            .frame(height: 88)
            .hoverCursor(previewCursor)

            // Label & switch
            VStack(spacing: 2) {
                Text(slot.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(slot.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Divider()
                .opacity(0.5)

            HStack {
                Text(isSlotEnabled ? "已启用" : "已跳过")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSlotEnabled ? .secondary : .tertiary)

                Spacer()

                Toggle("", isOn: Binding(get: { isSlotEnabled }, set: { _ in onToggle() }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(NaiwaTheme.gold)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isActive
                        ? NaiwaTheme.gold.opacity(isHovered ? 0.65 : 0.35)
                        : Color.primary.opacity(isHovered ? 0.16 : 0.08),
                    lineWidth: isActive ? 1.25 : 1
                )
        )
        .shadow(color: Color.black.opacity(isHovered ? 0.09 : 0.03), radius: isHovered ? 14 : 6, y: isHovered ? 5 : 2)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isHovered)
        .animation(.easeInOut(duration: 0.22), value: isActive)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Interactive Open/Closed Hand Test Pill

private struct GrabTestPill: View {
    @State private var isHovering = false
    @State private var isPressing = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: isPressing ? "hand.raised.fingers.spread.fill" : "hand.raised")
                .font(.system(size: 11, weight: .semibold))
            Text(isPressing ? "抓取中" : "按住抓")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(isPressing ? NaiwaTheme.goldDeep : .secondary)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isPressing ? NaiwaTheme.gold.opacity(0.18) : Color.primary.opacity(0.06))
        )
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                (isPressing ? NSCursor.closedHand : NSCursor.openHand).push()
            } else {
                isPressing = false
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressing {
                        isPressing = true
                        NSCursor.closedHand.set()
                    }
                }
                .onEnded { _ in
                    isPressing = false
                    if isHovering {
                        NSCursor.openHand.set()
                    }
                }
        )
    }
}

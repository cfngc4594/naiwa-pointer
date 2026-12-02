import SwiftUI
import AppKit

struct MenuBarView: View {
    @ObservedObject var manager: CursorManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let img = manager.image(for: .arrow) {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 34, height: 34)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("奶蛙光标")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    Text(manager.isNaiwaEnabled ? "奶蛙模式运行中" : "当前为系统默认")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: $manager.isNaiwaEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(NaiwaTheme.gold)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("光标大小")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(manager.cursorSize)) pt")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    ForEach(CursorSizePreset.allCases) { preset in
                        let selected = abs(manager.cursorSize - preset.size) < 1.5
                        Button {
                            manager.cursorSize = preset.size
                        } label: {
                            Text(preset.rawValue)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .foregroundStyle(selected ? Color.black.opacity(0.85) : .primary)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? NaiwaTheme.gold : Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("奶蛙配色")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(manager.colorPreset.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 10), spacing: 6) {
                    ForEach(NaiwaColorPreset.allCases) { preset in
                        let selected = manager.colorPreset == preset
                        let rgb = preset.swatchRGB
                        let color = Color(red: rgb.0, green: rgb.1, blue: rgb.2)
                        Button {
                            manager.colorPreset = preset
                        } label: {
                            Group {
                                if let gradRGBs = preset.swatchGradientRGBs {
                                    let stops = gradRGBs.map { Color(red: $0.0, green: $0.1, blue: $0.2) }
                                    if preset == .rainbowFlow {
                                        Circle().fill(AngularGradient(colors: stops, center: .center))
                                    } else {
                                        Circle().fill(LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    }
                                } else {
                                    Circle().fill(color)
                                }
                            }
                            .frame(width: 17, height: 17)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.primary.opacity(selected ? 0.85 : 0.15), lineWidth: selected ? 2 : 1)
                            )
                            .scaleEffect(selected ? 1.12 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .help(preset.title)
                    }
                }
            }

            Divider()

            VStack(spacing: 4) {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                } label: {
                    HStack {
                        Label("打开奶蛙光标主窗口", systemImage: "macwindow")
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    manager.isNaiwaEnabled = false
                } label: {
                    HStack {
                        Label("恢复系统默认光标", systemImage: "arrow.uturn.backward")
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!manager.isNaiwaEnabled)

                Divider()
                    .padding(.vertical, 2)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    HStack {
                        Label("退出奶蛙光标", systemImage: "power")
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 12.5))
        }
        .padding(14)
        .frame(width: 245)
    }
}

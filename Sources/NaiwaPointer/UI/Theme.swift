import SwiftUI
import AppKit

enum NaiwaTheme {
    static let gold = Color(red: 0.96, green: 0.72, blue: 0.08)
    static let goldDeep = Color(red: 0.87, green: 0.58, blue: 0.02)
    static let goldSoft = Color(red: 1.00, green: 0.85, blue: 0.35)
    static let mint = Color(red: 0.24, green: 0.78, blue: 0.52)
    static let cardCorner: CGFloat = 18
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

/// Displays the exact system cursor (including live animated Wait via CGS) while hovering over a view.
struct HoverSlotCursorModifier: ViewModifier {
    let slot: CursorSlotID
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                if hovering && !isHovering {
                    isHovering = true
                    if slot == .wait {
                        CGSCursorBridge.shared.setActiveRegisteredCursor(named: "com.apple.coregraphics.Wait")
                    } else {
                        slot.previewNSCursor.push()
                    }
                } else if !hovering && isHovering {
                    isHovering = false
                    if slot == .wait {
                        NSCursor.arrow.set()
                    } else {
                        NSCursor.pop()
                    }
                }
            }
            .onDisappear {
                if isHovering {
                    isHovering = false
                    if slot == .wait {
                        NSCursor.arrow.set()
                    } else {
                        NSCursor.pop()
                    }
                }
            }
    }
}

extension View {
    func hoverSlotCursor(_ slot: CursorSlotID) -> some View {
        modifier(HoverSlotCursorModifier(slot: slot))
    }
}

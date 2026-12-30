import AppKit
import SwiftUI
import TalonCore

final class HUDModel: ObservableObject {
    @Published var actions: [PadAction] = []
    @Published var zone: Zone?
    @Published var highlight: Int?
    @Published var volume: Double = 0
    @Published var brightness: Double = 0
    @Published var media: MediaCommand?
}

/// A map of the trackpad, shown near the bottom of the screen while the trigger is held.
/// It never takes clicks or keyboard focus.
final class HUDController {
    let model = HUDModel()
    private let panel: NSPanel

    init() {
        let size = NSSize(width: 460, height: 290)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: HUDView(model: model))
    }

    func show() {
        guard !panel.isVisible else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.minY + 60))
        }
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

private struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Array(model.actions.enumerated()), id: \.offset) { i, action in
                    cell(action.label, action.symbol, lit: model.zone == .top && model.highlight == i)
                }
            }
            .frame(height: 56)
            HStack(spacing: 8) {
                slider("sun.max.fill", model.brightness, active: model.zone == .left)
                VStack(spacing: 8) {
                    Spacer()
                    HStack(spacing: 6) {
                        cell(nil, "backward.fill", lit: model.media == .previous)
                        cell(nil, "playpause.fill", lit: model.media == .playPause)
                        cell(nil, "forward.fill", lit: model.media == .next)
                    }
                    .frame(height: 44)
                    .opacity(model.zone == nil || model.zone == .bottom ? 1 : 0.45)
                }
                slider("speaker.wave.2.fill", model.volume, active: model.zone == .right)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
        .foregroundStyle(.white)
    }

    private func cell(_ label: String?, _ symbol: String, lit: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium))
            if let label {
                Text(label).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(lit ? Color.accentColor : Color.white.opacity(0.09)))
    }

    private func slider(_ symbol: String, _ value: Double, active: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.09))
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(active ? 0.9 : 0.35))
                    .frame(height: max(0, geo.size.height * value))
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(value > 0.12 ? Color.black : Color.white)
                    .padding(.bottom, 8)
            }
        }
        .frame(width: 44)
    }
}

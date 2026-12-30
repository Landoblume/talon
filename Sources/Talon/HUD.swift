import AppKit
import SwiftUI
import TalonCore

final class HUDModel: ObservableObject {
    @Published var actions: [PadAction] = []
    @Published var layout = ZoneLayout()
    @Published var flicks = false
    @Published var zone: Zone?
    @Published var highlight: Int?
    @Published var volume: Double = 0
    @Published var brightness: Double = 0
    @Published var media: MediaCommand?
    /// Where your fingers are, so you can see how far you are from an edge.
    @Published var fingers: [TouchPoint] = []
}

/// A map of the trackpad, drawn to the pad's own proportions, shown while the trigger is held.
/// It never takes clicks or keyboard focus.
final class HUDController {
    let model = HUDModel()
    private let panel: NSPanel

    var isVisible: Bool { panel.isVisible }

    init() {
        let size = NSSize(width: 500, height: 330)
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

    func show(at position: MapPosition) {
        guard !panel.isVisible else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            let size = panel.frame.size
            let margin: CGFloat = 40
            var origin = NSPoint(x: area.midX - size.width / 2, y: area.minY + margin)
            switch position {
            case .bottomCenter: break
            case .bottomLeft: origin.x = area.minX + margin
            case .bottomRight: origin.x = area.maxX - size.width - margin
            case .topCenter: origin.y = area.maxY - size.height - margin
            case .center: origin.y = area.midY - size.height / 2
            }
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

private struct HUDView: View {
    @ObservedObject var model: HUDModel
    private let gap: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let side = model.layout.side * w
            let strip = model.layout.strip * h
            ZStack(alignment: .topLeading) {
                HStack(spacing: gap) {
                    ForEach(Array(model.actions.enumerated()), id: \.offset) { i, action in
                        cell(action.label, action.symbol, lit: model.zone == .top && model.highlight == i)
                    }
                }
                .frame(width: w, height: strip - gap)

                slider("sun.max.fill", model.brightness, active: model.zone == .left)
                    .frame(width: side - gap, height: h - strip)
                    .offset(y: strip)
                slider("speaker.wave.2.fill", model.volume, active: model.zone == .right)
                    .frame(width: side - gap, height: h - strip)
                    .offset(x: w - side + gap, y: strip)

                HStack(spacing: gap) {
                    cell(nil, "backward.fill", lit: model.media == .previous)
                    cell(nil, "playpause.fill", lit: model.media == .playPause)
                    cell(nil, "forward.fill", lit: model.media == .next)
                }
                .frame(width: w - side * 2, height: strip - gap)
                .offset(x: side, y: h - strip + gap)

                if model.flicks {
                    HStack(spacing: 18) {
                        Image(systemName: "rectangle.lefthalf.filled")
                        Image(systemName: "rectangle.fill")
                        Image(systemName: "rectangle.righthalf.filled")
                    }
                    .font(.system(size: 20))
                    .opacity(model.zone == .center ? 0.9 : 0.3)
                    .frame(width: w - side * 2, height: h - strip * 2)
                    .offset(x: side, y: strip)
                }

                ForEach(model.fingers, id: \.id) { finger in
                    Circle()
                        .fill(Color.accentColor.opacity(0.85))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5))
                        .frame(width: 18, height: 18)
                        .position(x: finger.x * w, y: (1 - finger.y) * h)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
        .foregroundStyle(.white)
    }

    private func cell(_ label: String?, _ symbol: String, lit: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
            if let label {
                Text(label).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 11).fill(lit ? Color.accentColor : Color.white.opacity(0.09)))
    }

    private func slider(_ symbol: String, _ value: Double, active: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.09))
                RoundedRectangle(cornerRadius: 11)
                    .fill(Color.white.opacity(active ? 0.9 : 0.35))
                    .frame(height: max(0, geo.size.height * value))
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(value > 0.12 ? Color.black : Color.white)
                    .padding(.bottom, 8)
            }
        }
    }
}

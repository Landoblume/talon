import AppKit
import SwiftUI
import TalonCore

/// Two fingers as opposite corners: the front window takes that rectangle of the screen.
final class StretchFeature: PadFeature {
    let id = "stretch"
    let title = "Stretch a window"
    let blurb = "Hold the key and put two fingers on the pad as opposite corners. Lift, and the front window takes that shape."

    private var tracker = StretchTracker()
    private let model = StretchModel()
    private lazy var overlay = OverlayPanel(size: NSSize(width: 800, height: 600)) { [model] in
        StretchView(model: model)
    }
    /// The usable area of the screen the stretch began on, so a preview and its window agree.
    private var area: NSRect?

    func stop() { apply(tracker.cancel()) }

    func armedChanged(_ armed: Bool) {
        if !armed { apply(tracker.cancel()) }
    }

    func touches(_ touches: [TouchPoint]) -> Bool {
        apply(tracker.frame(touches, at: ProcessInfo.processInfo.systemUptime))
        return tracker.isHolding
    }

    private func apply(_ state: StretchTracker.State) {
        switch state {
        case .idle:
            break
        case .preview(let rect):
            if area == nil {
                area = OverlayPanel<StretchView>.screen?.visibleFrame
                if let area { overlay.show(frame: area) }
            }
            if rect != model.rect {
                model.rect = rect
                if Settings.shared.haptics { Haptics.tick() }
            }
        case .commit(let rect):
            if let area, Windows.setFrontWindowFrame(rect.frame(in: area)), Settings.shared.haptics {
                Haptics.play(.firm)
            }
            dismiss()
        case .cancelled:
            dismiss()
        }
    }

    private func dismiss() {
        guard area != nil else { return }
        overlay.hide()
        area = nil
        model.rect = nil
    }
}

private final class StretchModel: ObservableObject {
    @Published var rect: GridRect?
}

/// Covers the screen's usable area and draws the rectangle the window is about to take.
private struct StretchView: View {
    @ObservedObject var model: StretchModel

    var body: some View {
        GeometryReader { geo in
            if let rect = model.rect {
                // SwiftUI counts from the top, the grid from the bottom.
                let area = CGRect(origin: .zero, size: geo.size)
                let box = rect.frame(in: area)
                // Too small stays gray, to show that lifting now does nothing.
                let color = rect.isLargeEnough ? Color.accentColor : Color.white.opacity(0.5)
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.14))
                    RoundedRectangle(cornerRadius: 12).strokeBorder(color, lineWidth: 3)
                    Text(rect.isLargeEnough ? rect.sizeLabel : "Too small")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.86)))
                }
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: geo.size.height - box.midY)
            }
        }
    }
}

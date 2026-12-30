import AppKit
import SwiftUI
import TalonCore

/// Weighs things on the trackpad. Hold the trigger, pick Scale, rest a finger on the pad,
/// then set the object on it. See `ScaleReading` for the method and its limits.
final class ScaleFeature: PadFeature {
    let id = "scale"
    let title = "Weigh things on the trackpad"
    let blurb = "A party trick: hold the trigger, pick Scale, rest one finger on the pad, then set something on it. "
        + "It is roughly right and not to be trusted for anything that matters."

    let actions = [PadAction(id: "scale.weigh", label: "Scale", symbol: "scalemass")]

    private static let size = NSSize(width: 360, height: 200)
    private let model = ScaleModel()
    private lazy var overlay = OverlayPanel<ScaleView>(size: Self.size) { ScaleView(model: model) }
    private var reading = ScaleReading()
    private var active = false

    var isExclusive: Bool { active }

    func perform(_ actionID: String) {
        guard actionID == "scale.weigh" else { return }
        begin()
    }

    func armedChanged(_ armed: Bool) {
        if !armed { end() }
    }

    func stop() { end() }

    func touches(_ touches: [TouchPoint]) -> Bool {
        guard active else { return false }
        let before = reading.state
        reading.feed(pressure: touches.first?.pressure, at: ProcessInfo.processInfo.systemUptime)
        model.state = reading.state
        model.grams = reading.grams
        // One tick when the reading goes still, so the user knows it is safe to set the object on.
        if before != .ready, reading.state == .ready { Haptics.tick() }
        return true
    }

    private func begin() {
        active = true
        reading = ScaleReading()
        model.state = .empty
        model.grams = 0
        guard let area = OverlayPanel<ScaleView>.screen?.visibleFrame else { return }
        let origin = NSPoint(x: area.midX - Self.size.width / 2, y: area.midY - Self.size.height / 2)
        overlay.show(frame: NSRect(origin: origin, size: Self.size))
    }

    private func end() {
        active = false
        reading = ScaleReading()
        overlay.hide()
    }
}

final class ScaleModel: ObservableObject {
    @Published var state: ScaleReading.State = .empty
    @Published var grams = 0
}

private struct ScaleView: View {
    @ObservedObject var model: ScaleModel

    private var hint: String {
        switch model.state {
        case .empty: return "Rest one finger on the pad"
        case .settling: return "Hold still…"
        case .ready: return "Now set it on the pad"
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(model.grams)")
                    .font(.system(size: 80, weight: .semibold, design: .rounded).monospacedDigit())
                Text("g")
                    .font(.system(size: 36, weight: .medium, design: .rounded))
                    .opacity(0.7)
            }
            Text(hint)
                .font(.system(size: 14, weight: .medium))
                .opacity(0.7)
        }
        .frame(width: 360, height: 200)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
        .foregroundStyle(.white)
    }
}

import AppKit
import SwiftUI
import TalonCore

/// "Autograph": pick Sign on the top strip, draw with your finger, let go of the key, and the
/// drawing is pasted where you were typing. The drawing is never saved to disk or logged.
final class InkFeature: PadFeature {
    let id = "ink"
    let title = "Sign with your finger"
    let blurb = "Pick Sign on the top strip, then write on the trackpad while holding the key. "
        + "Let go and your signature is pasted."
    let actions = [PadAction(id: "ink.sign", label: "Sign", symbol: "signature")]

    /// The canvas has roughly the trackpad's proportions, so shapes are not stretched.
    private static let size = NSSize(width: 640, height: 400)
    private let model = InkModel(size: InkFeature.size)
    private lazy var overlay = OverlayPanel(size: Self.size) { [model] in InkView(model: model) }
    private(set) var isExclusive = false

    func perform(_ actionID: String) {
        guard actionID == "ink.sign" else { return }
        model.drawing = InkDrawing(width: Self.size.width, height: Self.size.height)
        isExclusive = true
        let area = OverlayPanel<InkView>.screen?.visibleFrame
        overlay.showCentered(above: max(0, ((area?.height ?? Self.size.height) - Self.size.height) / 2))
    }

    func touches(_ touches: [TouchPoint]) -> Bool {
        guard isExclusive else { return false }
        model.drawing.frame(touches)
        return true
    }

    func armedChanged(_ armed: Bool) {
        guard !armed, isExclusive else { return }
        let drawing = model.drawing
        leave()
        guard !drawing.isEmpty else { return }
        // A moment for the key state to settle, then see why the mode ended.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            // Still holding the key means another key joined it: that is a shortcut, not
            // "I am done signing", so nothing should be pasted on top of it.
            let flags = CGEventSource.flagsState(.hidSystemState).rawValue
            guard !Settings.shared.trigger.isHeld(flags: flags), Self.copy(drawing) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                Keys.press(9, [.maskCommand]) // ⌘V
                Haptics.play(.firm)
            }
        }
    }

    func stop() { leave() }

    private func leave() {
        guard isExclusive else { return }
        isExclusive = false
        overlay.hide()
        model.drawing = InkDrawing(width: Self.size.width, height: Self.size.height)
    }

    /// Puts the ink on the clipboard as a see-through picture. False if it could not be made.
    private static func copy(_ drawing: InkDrawing) -> Bool {
        guard let image = render(drawing), let png = image.representation(using: .png, properties: [:]) else {
            return false
        }
        let pasteboard = NSPasteboard.general
        // A signature should stay on this Mac, not travel to your other devices.
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        if let tiff = image.tiffRepresentation { item.setData(tiff, forType: .tiff) }
        // The usual marker that asks clipboard history apps not to keep this.
        item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        return pasteboard.writeObjects([item])
    }

    /// Black ink on nothing, at 2x, cropped to what was drawn.
    private static func render(_ drawing: InkDrawing) -> NSBitmapImageRep? {
        let scale = 2.0
        guard let box = drawing.bounds(margin: 8),
              let context = CGContext(data: nil,
                                      width: Int((box.width * scale).rounded(.up)),
                                      height: Int((box.height * scale).rounded(.up)),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.setLineCap(.round)
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        for stroke in drawing.strokes {
            let path = stroke.path()
            if path.count == 1, let dot = path.first {
                context.fillEllipse(in: CGRect(x: dot.x - dot.width / 2, y: dot.y - dot.width / 2,
                                               width: dot.width, height: dot.width))
            }
            // Short pieces, each with its own width, joined by their round ends.
            for (a, b) in zip(path, path.dropFirst()) {
                context.setLineWidth((a.width + b.width) / 2)
                context.strokeLineSegments(between: [CGPoint(x: a.x, y: a.y), CGPoint(x: b.x, y: b.y)])
            }
        }
        guard let made = context.makeImage() else { return nil }
        let image = NSBitmapImageRep(cgImage: made)
        // Half the pixel size in points, so it pastes at the size it was drawn and stays sharp.
        image.size = NSSize(width: Double(made.width) / scale, height: Double(made.height) / scale)
        return image
    }
}

private final class InkModel: ObservableObject {
    @Published var drawing: InkDrawing

    init(size: NSSize) {
        drawing = InkDrawing(width: size.width, height: size.height)
    }
}

private struct InkView: View {
    @ObservedObject var model: InkModel

    var body: some View {
        Canvas { context, size in
            let baseline = size.height * 0.7
            var line = Path()
            line.move(to: CGPoint(x: 48, y: baseline))
            line.addLine(to: CGPoint(x: size.width - 48, y: baseline))
            context.stroke(line, with: .color(.white.opacity(0.2)), lineWidth: 1)

            for stroke in model.drawing.strokes {
                // The drawing counts up from the bottom; the screen counts down from the top.
                let path = stroke.path().map { (point: CGPoint(x: $0.x, y: size.height - $0.y), width: $0.width) }
                if path.count == 1, let dot = path.first {
                    let box = CGRect(x: dot.point.x - dot.width / 2, y: dot.point.y - dot.width / 2,
                                     width: dot.width, height: dot.width)
                    context.fill(Path(ellipseIn: box), with: .color(.white))
                }
                for (a, b) in zip(path, path.dropFirst()) {
                    var piece = Path()
                    piece.move(to: a.point)
                    piece.addLine(to: b.point)
                    context.stroke(piece, with: .color(.white),
                                   style: StrokeStyle(lineWidth: (a.width + b.width) / 2, lineCap: .round))
                }
            }
        }
        .overlay(alignment: .bottom) {
            Text("Sign, then let go of the key. Three fingers clears.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.bottom, 14)
        }
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
    }
}

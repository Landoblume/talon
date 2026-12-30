import AppKit
import SwiftUI
import TalonCore

/// The last few things you copied, one slide away: pick Clipboard on the strip, slide down to
/// an older entry, lift to paste it. The history stays in memory and is never written or logged.
final class ClipboardFeature: PadFeature {
    let id = "clip"
    let title = "Clipboard history"
    let blurb = "Pick Clipboard on the top strip, then slide down to an earlier copy and lift to paste it. "
        + "Kept in memory only, and password managers are skipped."
    let actions = [PadAction(id: "clip.history", label: "Clipboard", symbol: "doc.on.clipboard")]

    /// Password managers put these on secrets and on short-lived copies.
    private static let privateTypes = [
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
    ]

    private var history = ClipHistory()
    private var timer: Timer?
    private var lastChange = 0
    /// Set while the list is open.
    private var slide: ClipSlide?
    /// The list as it was when opened, so a copy made meanwhile cannot shift it under the finger.
    private var shown: [String] = []
    private let model = ClipModel()
    private lazy var panel = OverlayPanel(size: NSSize(width: 520, height: 296)) { [model] in
        ClipList(model: model)
    }

    var isExclusive: Bool { slide != nil }

    func start() {
        timer?.invalidate()
        lastChange = NSPasteboard.general.changeCount
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
        // Common modes, so copies are still seen while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        close()
        history.clear()
    }

    func perform(_ actionID: String) {
        guard actionID == "clip.history" else { return }
        poll() // Something copied in the last half second belongs in the list.
        shown = history.items
        slide = ClipSlide(count: shown.count)
        model.lines = shown.map(ClipHistory.preview)
        update()
        panel.showCentered()
    }

    /// Either way the key moved, the list is over: letting go cancels without pasting.
    func armedChanged(_ armed: Bool) { close() }

    func touches(_ touches: [TouchPoint]) -> Bool {
        guard let event = slide?.frame(touches) else { return slide != nil }
        switch event {
        case .moved:
            update()
            if Settings.shared.haptics { Haptics.tick() }
            return true
        case .commit(let index):
            let text = shown[index]
            close()
            paste(text)
            return false
        }
    }

    private func update() {
        guard let slide else { return }
        model.selected = slide.selected
        model.visible = slide.visible
    }

    private func close() {
        guard slide != nil else { return }
        slide = nil
        shown = []
        model.lines = []
        panel.hide()
    }

    private func poll() {
        let board = NSPasteboard.general
        guard timer != nil, board.changeCount != lastChange else { return }
        lastChange = board.changeCount
        // Check the marks before reading, so a secret is never even read.
        let types = board.types ?? []
        guard !Self.privateTypes.contains(where: types.contains),
              let text = board.string(forType: .string) else { return }
        history.add(text)
    }

    private func paste(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        // Our own change, not a new copy.
        lastChange = board.changeCount
        // A moment for the front app to see the new contents.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            Keys.press(9, [.maskCommand]) // ⌘V
            if Settings.shared.haptics { Haptics.play(.firm) }
        }
    }
}

private final class ClipModel: ObservableObject {
    @Published var lines: [String] = []
    @Published var selected = 0
    @Published var visible = 0..<0
}

private struct ClipList: View {
    @ObservedObject var model: ClipModel

    var body: some View {
        VStack(spacing: 2) {
            if model.lines.isEmpty {
                Text("Nothing copied yet")
                    .font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("\(model.selected + 1) of \(model.lines.count)")
                    .font(.system(size: 11, weight: .medium))
                    .opacity(0.6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 10)
                ForEach(Array(model.visible.clamped(to: model.lines.indices)), id: \.self) { i in
                    Text(model.lines[i])
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 11)
                            .fill(i == model.selected ? Color.accentColor : Color.clear))
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
        .foregroundStyle(.white)
    }
}

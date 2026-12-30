import AppKit
import SwiftUI
import TalonCore

/// A keyboard shortcut cheat sheet: pick Shortcuts on the top strip, read, slide sideways for
/// more pages, let go of the key to put it away. It opens on the page for the app in front.
final class ShortcutsFeature: PadFeature {
    let id = "keys"
    let title = "Shortcut cheat sheet"
    let blurb = "Pick Shortcuts on the top strip to see the handy macOS shortcuts. Slide left or right for more pages. "
        + "Let go of the key to put it away."
    let actions = [PadAction(id: "keys.show", label: "Shortcuts", symbol: "keyboard")]

    private static let size = NSSize(width: 640, height: 560)
    private let model = ShortcutsModel()
    private lazy var overlay = OverlayPanel(size: Self.size) { [model] in ShortcutsView(model: model) }
    private var slide: PageSlide?

    var isExclusive: Bool { slide != nil }

    func perform(_ actionID: String) {
        guard actionID == "keys.show" else { return }
        let start = ShortcutSheet.startPage(forBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        slide = PageSlide(count: ShortcutSheet.pages.count, page: start)
        model.page = start
        guard let area = OverlayPanel<ShortcutsView>.screen?.visibleFrame else { return }
        overlay.show(frame: NSRect(x: area.midX - Self.size.width / 2, y: area.midY - Self.size.height / 2,
                                   width: Self.size.width, height: Self.size.height))
    }

    func touches(_ touches: [TouchPoint]) -> Bool {
        guard slide != nil else { return false }
        if slide?.frame(touches) == true, let page = slide?.page {
            model.page = page
            if Settings.shared.haptics { Haptics.tick() }
        }
        return true
    }

    func armedChanged(_ armed: Bool) {
        if !armed { close() }
    }

    func stop() { close() }

    private func close() {
        guard slide != nil else { return }
        slide = nil
        overlay.hide()
    }
}

private final class ShortcutsModel: ObservableObject {
    @Published var page = 0
}

private struct ShortcutsView: View {
    @ObservedObject var model: ShortcutsModel

    var body: some View {
        let pages = ShortcutSheet.pages
        let page = pages[min(max(0, model.page), pages.count - 1)]
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(page.title).font(.system(size: 20, weight: .semibold))
                Spacer()
                HStack(spacing: 5) {
                    ForEach(pages.indices, id: \.self) { i in
                        Circle()
                            .fill(i == model.page ? Color.accentColor : Color.white.opacity(0.25))
                            .frame(width: 7, height: 7)
                    }
                }
            }
            .padding(.bottom, 14)

            ForEach(Array(page.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 16) {
                    Text(row.keys)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.11)))
                        .frame(width: 220, alignment: .leading)
                    Text(row.does).font(.system(size: 14)).opacity(0.9)
                    Spacer(minLength: 0)
                }
                .frame(height: 32)
            }
            Spacer(minLength: 0)
            Text("Slide left or right for more  ·  \(model.page + 1) of \(pages.count)")
                .font(.system(size: 11, weight: .medium))
                .opacity(0.5)
        }
        .padding(22)
        .frame(width: 640, height: 560)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
        .foregroundStyle(.white)
    }
}

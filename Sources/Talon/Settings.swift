import Foundation
import SwiftUI
import TalonCore

final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled"); changed() } }
    @Published var trigger: TriggerKey { didSet { defaults.set(trigger.rawValue, forKey: "trigger"); changed() } }
    /// 0.7...1.6, multiplies the size of every edge zone.
    @Published var edgeScale: Double { didSet { defaults.set(edgeScale, forKey: "edgeScale"); changed() } }
    /// Action ids for the top strip, left to right.
    @Published var slots: [String] { didSet { defaults.set(slots, forKey: "slots"); changed() } }
    @Published private(set) var custom: [PadAction] = ActionCatalog.loadCustom()

    var onChange: (() -> Void)?

    private init() {
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true
        trigger = TriggerKey(rawValue: defaults.string(forKey: "trigger") ?? "") ?? .rightCommand
        edgeScale = defaults.object(forKey: "edgeScale") as? Double ?? 1
        slots = defaults.stringArray(forKey: "slots") ?? ActionCatalog.defaultSlots
    }

    var catalog: [PadAction] { ActionCatalog.builtIn + custom }

    /// The strip as shown: slots whose action no longer exists are skipped.
    var actions: [PadAction] {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return slots.compactMap { byID[$0] }
    }

    func reloadCustom() {
        custom = ActionCatalog.loadCustom()
        changed()
    }

    private func changed() { onChange?() }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Talon is on", isOn: $settings.enabled)
                Picker("Hold this key", selection: $settings.trigger) {
                    ForEach(TriggerKey.allCases) { Text($0.label).tag($0) }
                }
                Slider(value: $settings.edgeScale, in: 0.7...1.6) { Text("Edge size") }
            }
            Section("Top strip") {
                ForEach(settings.slots.indices, id: \.self) { i in
                    Picker("Slot \(i + 1)", selection: $settings.slots[i]) {
                        ForEach(settings.catalog) { Label($0.label, systemImage: $0.symbol).tag($0.id) }
                    }
                }
                HStack {
                    Button("Add slot") { settings.slots.append(ActionCatalog.builtIn[0].id) }
                        .disabled(settings.slots.count >= 8)
                    Button("Remove last") { settings.slots.removeLast() }
                        .disabled(settings.slots.count <= 2)
                }
            }
            Section("Your own actions") {
                Text("Add shell commands in ~/.config/talon/actions.json, then reload. See the README for the format.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Reload (\(settings.custom.count) loaded)") { settings.reloadCustom() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 520)
    }
}

import AppKit
import Foundation
import SwiftUI
import TalonCore

enum MapPosition: String, CaseIterable, Identifiable {
    case bottomCenter, bottomLeft, bottomRight, topCenter, center

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bottomCenter: return "Bottom center"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        case .topCenter: return "Top center"
        case .center: return "Middle of the screen"
        }
    }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    /// The strip used by every app that has none of its own.
    static let defaultProfile = ""
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { save(enabled, "enabled") } }
    @Published var trigger: TriggerKey { didSet { save(trigger.rawValue, "trigger") } }
    /// 0.7...1.6, multiplies the size of every edge zone.
    @Published var edgeScale: Double { didSet { save(edgeScale, "edgeScale") } }
    @Published var showMap: Bool { didSet { save(showMap, "showMap") } }
    @Published var mapPosition: MapPosition { didSet { save(mapPosition.rawValue, "mapPosition") } }
    @Published var haptics: Bool { didSet { save(haptics, "haptics") } }
    @Published var flicks: Bool { didSet { save(flicks, "flicks") } }
    @Published var claudeHome: ClaudeHome { didSet { save(claudeHome.rawValue, "claudeHome") } }
    /// The folder a new session starts in. Empty means your home folder.
    @Published var claudeFolder: String { didSet { save(claudeFolder, "claudeFolder") } }
    /// Action ids for the top strip, left to right, by app bundle id. "" is the default strip.
    @Published var strips: [String: [String]] { didSet { save(strips, "strips") } }
    /// Display names for the apps in `strips`.
    @Published var appNames: [String: String] { didSet { save(appNames, "appNames") } }
    @Published private(set) var custom: [PadAction] = ActionCatalog.loadCustom()

    var onChange: (() -> Void)?

    private init() {
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true
        trigger = TriggerKey(rawValue: defaults.string(forKey: "trigger") ?? "") ?? .rightCommand
        edgeScale = defaults.object(forKey: "edgeScale") as? Double ?? 1
        showMap = defaults.object(forKey: "showMap") as? Bool ?? true
        mapPosition = MapPosition(rawValue: defaults.string(forKey: "mapPosition") ?? "") ?? .bottomCenter
        haptics = defaults.object(forKey: "haptics") as? Bool ?? true
        flicks = defaults.bool(forKey: "flicks")
        claudeHome = ClaudeHome(rawValue: defaults.string(forKey: "claudeHome") ?? "") ?? .auto
        claudeFolder = defaults.string(forKey: "claudeFolder") ?? ""
        if let saved = defaults.dictionary(forKey: "strips") as? [String: [String]] {
            var strips = saved
            // One time: show the newer actions on a strip that was saved before they existed.
            let saw = defaults.integer(forKey: "stripsVersion")
            var main = strips[Self.defaultProfile] ?? ActionCatalog.defaultSlots
            for (version, ids) in ActionCatalog.laterSlots.sorted(by: { $0.key < $1.key }) where version > saw {
                for id in ids where !main.contains(id) && main.count < 8 { main.append(id) }
            }
            strips[Self.defaultProfile] = main
            self.strips = strips
            appNames = defaults.dictionary(forKey: "appNames") as? [String: String] ?? [:]
        } else {
            // First run: terminals start with the Claude Code strip.
            var first = [Self.defaultProfile: ActionCatalog.defaultSlots]
            for app in ActionCatalog.terminalApps.keys { first[app] = ActionCatalog.terminalSlots }
            strips = first
            appNames = ActionCatalog.terminalApps
        }
        defaults.set(ActionCatalog.stripsVersion, forKey: "stripsVersion")
        defaults.set(strips, forKey: "strips")
    }

    var catalog: [PadAction] { ActionCatalog.builtIn + FeatureRegistry.actions + custom }

    /// The strip for the app in front. Slots whose action no longer exists are skipped.
    func actions(for bundleID: String?) -> [PadAction] {
        let ids = bundleID.flatMap { strips[$0] } ?? strips[Self.defaultProfile] ?? ActionCatalog.defaultSlots
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return ids.compactMap { byID[$0] }
    }

    func reloadCustom() {
        custom = ActionCatalog.loadCustom()
        onChange?()
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @State private var profile = Settings.defaultProfile

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            strip.tabItem { Label("Top strip", systemImage: "rectangle.split.3x1") }
            features.tabItem { Label("Features", systemImage: "sparkles") }
            claude.tabItem { Label("Claude Code", systemImage: "terminal") }
        }
        .frame(width: 480, height: 540)
    }

    private var general: some View {
        Form {
            Section {
                Toggle("Talon is on", isOn: $settings.enabled)
                Picker("Hold this key", selection: $settings.trigger) {
                    ForEach(TriggerKey.allCases) { Text($0.label).tag($0) }
                }
                Slider(value: $settings.edgeScale, in: 0.7...1.6) { Text("Edge size") }
            }
            Section("Trackpad map") {
                Toggle("Show a map of the trackpad while the key is held", isOn: $settings.showMap)
                Picker("Where", selection: $settings.mapPosition) {
                    ForEach(MapPosition.allCases) { Text($0.label).tag($0) }
                }
                .disabled(!settings.showMap)
            }
            Section("Feel") {
                Toggle("Click in the trackpad as you slide", isOn: $settings.haptics)
            }
            Section("Windows") {
                Toggle("Flick in the middle of the pad to move the window", isOn: $settings.flicks)
                Text("Left and right snap to half the screen, up fills it, down centers it. While the key is held, the middle of the pad stops moving the pointer.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var features: some View {
        Form {
            ForEach(FeatureRegistry.all, id: \.id) { feature in
                Section {
                    Toggle(feature.title, isOn: Binding(
                        get: { FeatureRegistry.isOn(feature) },
                        set: { FeatureRegistry.setOn(feature, $0); settings.objectWillChange.send() }
                    ))
                    Text(feature.blurb).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var claude: some View {
        Form {
            Section("The New Claude action") {
                Picker("Open it in", selection: $settings.claudeHome) {
                    ForEach(ClaudeHome.allCases) { Text($0.label).tag($0) }
                }
                HStack {
                    Text("Start in")
                    Spacer()
                    Text(settings.claudeFolder.isEmpty ? "Home folder" : settings.claudeFolder)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Button("Choose…") { chooseFolder() }
                }
                Text("VS Code and Cursor get a new terminal tab in the window you have open. With no folder chosen, the session starts in that window's project folder.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { settings.claudeFolder = url.path }
    }

    private var slots: Binding<[String]> {
        Binding(get: { settings.strips[profile] ?? [] }, set: { settings.strips[profile] = $0 })
    }

    private var strip: some View {
        Form {
            Section {
                Picker("Strip for", selection: $profile) {
                    Text("Every other app").tag(Settings.defaultProfile)
                    ForEach(settings.strips.keys.filter { !$0.isEmpty }.sorted(), id: \.self) {
                        Text(settings.appNames[$0] ?? $0).tag($0)
                    }
                }
                HStack {
                    Button("Add an app…") { addApp() }
                    Button("Remove this app's strip") {
                        let gone = profile
                        profile = Settings.defaultProfile
                        settings.strips[gone] = nil
                    }
                    .disabled(profile.isEmpty)
                }
            }
            Section("Slots, left to right") {
                ForEach(slots.wrappedValue.indices, id: \.self) { i in
                    Picker("Slot \(i + 1)", selection: slots[i]) {
                        ForEach(settings.catalog) { Label($0.label, systemImage: $0.symbol).tag($0.id) }
                    }
                }
                HStack {
                    Button("Add slot") { slots.wrappedValue.append(ActionCatalog.builtIn[0].id) }
                        .disabled(slots.wrappedValue.count >= 8)
                    Button("Remove last") { slots.wrappedValue.removeLast() }
                        .disabled(slots.wrappedValue.count <= 2)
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
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if settings.strips[id] == nil {
            settings.strips[id] = settings.strips[Settings.defaultProfile] ?? ActionCatalog.defaultSlots
        }
        settings.appNames[id] = url.deletingPathExtension().lastPathComponent
        profile = id
    }
}

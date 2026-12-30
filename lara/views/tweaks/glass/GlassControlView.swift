//
//  GlassControlView.swift
//  Glasser
//
//  Glasser's main screen: one place to tune the Liquid Glass materials the
//  app can reach on iOS 26/27.
//
//  What is adjustable, and how:
//   - Per-element glass recipes (Dock, Control Center background, Control
//     Center buttons, app folders, search backdrop) are edited through
//     CoreMaterial's override recipe bundle in SpringBoard's memory, the
//     same mechanism as SpringBoard Tools. Edge-to-edge blur, tint/opacity
//     and dimming are scaled relative to Apple's stock recipe, so anything
//     left at stock stays byte-for-byte Apple's.
//   - Global Liquid Glass switches verified for iOS 27 (reflections,
//     refraction, borders, classic Dock bar) are written to preferences.
//   - Elements that are not included are never touched.
//   - Recipe changes live in SpringBoard's memory until respring; the
//     global switches persist until Reset to Defaults.
//

import SwiftUI

private let glassControlConfigKey = "GlasserGlassControlConfig"

// listSectionSpacing is iOS 17+; the app target deploys to iOS 16.
private extension View {
    @ViewBuilder
    func glasserListSectionSpacing() -> some View {
        if #available(iOS 17.0, *) {
            self.listSectionSpacing(16)
        } else {
            self
        }
    }
}

// MARK: - Model

struct GlassElementState: Identifiable, Equatable {
    let id: String
    let title: String
    let icon: String
    let experimental: Bool
    var included = true
    var custom = false
    var blur = 100.0
    var transparency = 100.0
    var dimming = 0.0
}

struct GlassControlConfig: Equatable {
    var blur = 100.0
    var transparency = 100.0
    var dimming = 0.0
    var reflections = true
    var refraction = true
    var borders = true
    var dockDisabler = false
    var elements: [GlassElementState] = GlassControlConfig.defaultElements

    static let defaultElements: [GlassElementState] = [
        GlassElementState(id: "dock", title: "Dock", icon: "dock.rectangle", experimental: false),
        GlassElementState(id: "ccBackground", title: "Control Center Background", icon: "square.on.square", experimental: false),
        GlassElementState(id: "ccButtons", title: "Control Center Buttons", icon: "switch.2", experimental: false),
        GlassElementState(id: "folders", title: "App Folders", icon: "folder", experimental: false),
        GlassElementState(id: "appLibrary", title: "App Library", icon: "square.grid.2x2", experimental: false),
        GlassElementState(id: "searchPill", title: "Search Pill", icon: "magnifyingglass", experimental: true),
    ]

    init() {}

    init(dictionary: [String: Any]) {
        let g = dictionary["global"] as? [String: Any] ?? [:]
        blur = Self.pct(g["blur"], 100)
        transparency = Self.pct(g["transparency"], 100)
        dimming = Self.pct(g["dimming"], 0)
        reflections = Self.flag(g["reflections"], true)
        refraction = Self.flag(g["refraction"], true)
        borders = Self.flag(g["borders"], true)
        dockDisabler = Self.flag(dictionary["dockDisabler"], false)
        // Per-element tolerance: one malformed element must not discard
        // the rest of the saved config.
        let saved = dictionary["elements"] as? [String: Any] ?? [:]
        elements = Self.defaultElements.map { base in
            var e = base
            if let c = saved[base.id] as? [String: Any] {
                e.included = Self.flag(c["included"], e.included)
                e.custom = Self.flag(c["custom"], e.custom)
                e.blur = Self.pct(c["blur"], e.blur)
                e.transparency = Self.pct(c["transparency"], e.transparency)
                e.dimming = Self.pct(c["dimming"], e.dimming)
            }
            return e
        }
    }

    static func flag(_ v: Any?, _ fallback: Bool) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        return fallback
    }

    static func pct(_ v: Any?, _ fallback: Double) -> Double {
        let d: Double
        if let n = v as? NSNumber {
            d = n.doubleValue
        } else if let n = v as? Double {
            d = n
        } else {
            d = fallback
        }
        return min(max(d.isFinite ? d : fallback, 0), 100)
    }

    func dictionary() -> [String: Any] {
        var els: [String: Any] = [:]
        for e in elements {
            els[e.id] = [
                "included": e.included,
                "custom": e.custom,
                "blur": e.blur,
                "transparency": e.transparency,
                "dimming": e.dimming,
            ]
        }
        return [
            "global": [
                "blur": blur,
                "transparency": transparency,
                "dimming": dimming,
                "reflections": reflections,
                "refraction": refraction,
                "borders": borders,
            ],
            "elements": els,
            "dockDisabler": dockDisabler,
        ]
    }

    /// Effective (blur, transparency, dimming) for one element.
    func effective(_ id: String) -> (blur: Double, transparency: Double, dimming: Double) {
        guard let e = elements.first(where: { $0.id == id }) else {
            return (blur, transparency, dimming)
        }
        guard e.included else { return (100, 100, 0) }
        if e.custom { return (e.blur, e.transparency, e.dimming) }
        return (blur, transparency, dimming)
    }

    /// The Dock's Liquid Glass style has to be switched to the classic frosted
    /// bar before recipe edits can change it on iOS 26/27.
    var dockNeedsClassicBar: Bool {
        if dockDisabler { return true }
        guard let d = elements.first(where: { $0.id == "dock" }), d.included else { return false }
        let e = effective("dock")
        return e.blur < 99.5 || e.transparency < 99.5 || e.dimming > 0.5
    }

    /// Global preference keys. nil value = remove the key (Apple default).
    func globalPreferenceChanges() -> [String: Any?] {
        var c: [String: Any?] = [:]
        let off: Any? = true
        c.updateValue(reflections ? nil : off, forKey: "SBDisableSpecularEverywhere")
        c.updateValue(reflections ? nil : off, forKey: "SBDisableSpecularEverywhereUsingLSSAssertion")
        c.updateValue(refraction ? nil : off, forKey: "SolariumDisableOuterRefraction")
        if borders {
            c.updateValue(nil, forKey: "UISolariumFloatingContentViewUnfocusedBorderOpacity")
        } else {
            c.updateValue(NSNumber(value: 0.0), forKey: "UISolariumFloatingContentViewUnfocusedBorderOpacity")
        }
        c.updateValue(dockNeedsClassicBar ? true : nil, forKey: "SBDisableGlassDock")
        return c
    }
}

enum GlassPresetID: String, CaseIterable, Identifiable {
    case stock, minimalGlass, classic, ios26Beta1

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stock: return "Stock"
        case .minimalGlass: return "Minimal Glass"
        case .classic: return "Classic (iOS 18-inspired)"
        case .ios26Beta1: return "iOS 26 Beta 1"
        }
    }

    var blurb: String {
        switch self {
        case .stock: return "Apple's recipes and preferences, nothing changed."
        case .minimalGlass: return "Lighter blur, less shine and fewer reflections everywhere."
        case .classic: return "Frosted, more opaque surfaces with a soft dim."
        case .ios26Beta1: return "Barely blurred Control Center background, stock elsewhere."
        }
    }

    var icon: String {
        switch self {
        case .stock: return "arrow.uturn.backward.circle"
        case .minimalGlass: return "circle.dotted"
        case .classic: return "square.stack.3d.up"
        case .ios26Beta1: return "clock.arrow.circlepath"
        }
    }
}

extension GlassControlConfig {
    mutating func apply(_ preset: GlassPresetID) {
        self = GlassControlConfig()
        func customize(_ id: String, blur b: Double, transparency t: Double, dimming d: Double) {
            guard let i = elements.firstIndex(where: { $0.id == id }) else { return }
            elements[i].custom = true
            elements[i].blur = b
            elements[i].transparency = t
            elements[i].dimming = d
        }
        switch preset {
        case .stock:
            break
        case .minimalGlass:
            blur = 35
            transparency = 90
            dimming = 0
            reflections = false
            refraction = false
            borders = true
            customize("dock", blur: 30, transparency: 88, dimming: 0)
            customize("ccBackground", blur: 25, transparency: 92, dimming: 0)
            customize("ccButtons", blur: 30, transparency: 92, dimming: 0)
            customize("folders", blur: 35, transparency: 90, dimming: 0)
            customize("appLibrary", blur: 35, transparency: 90, dimming: 0)
            customize("searchPill", blur: 25, transparency: 90, dimming: 0)
        case .classic:
            blur = 75
            transparency = 30
            dimming = 20
            reflections = false
            refraction = false
            borders = true
            customize("dock", blur: 75, transparency: 25, dimming: 12)
            customize("ccBackground", blur: 75, transparency: 30, dimming: 20)
            customize("ccButtons", blur: 70, transparency: 30, dimming: 12)
            customize("folders", blur: 75, transparency: 30, dimming: 15)
            customize("appLibrary", blur: 75, transparency: 30, dimming: 15)
            customize("searchPill", blur: 70, transparency: 35, dimming: 10)
        case .ios26Beta1:
            blur = 85
            transparency = 100
            dimming = 0
            reflections = true
            refraction = true
            borders = true
            customize("ccBackground", blur: 8, transparency: 100, dimming: 0)
        }
    }
}

// MARK: - View

/// Claude Duet orange-line accent (terracotta #D97757), single accent color.
private let glasserAccent = Color(red: 0.851, green: 0.467, blue: 0.341)

struct GlassControlView: View {
    @ObservedObject var mgr: laramgr
    @State private var config = GlassControlConfig()
    @State private var running = false
    @State private var status = ""
    @State private var loaded = false
    @State private var fetchingProfile = false
    @State private var profileFetchFailed = false
    @State private var showLogs = false
    @State private var applyGeneration = 0
    @State private var watchdog: DispatchWorkItem?
    @AppStorage("GlasserDockClassicHintShown") private var dockClassicHintShown = false

    var body: some View {
        List {
            headerSection
            setupSection

            Section(header: HeaderLabel(text: "Preview", icon: "eye"),
                    footer: Text("Preview is approximate; refraction is not shown.")) {
                GlassLivePreview(config: config)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            Section(header: HeaderLabel(text: "Presets", icon: "wand.and.stars"),
                    footer: Text("Presets only fill in the controls below. Tap Apply to use one.")) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                                    GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(GlassPresetID.allCases) { preset in
                        Button {
                            config.apply(preset)
                            status = String(format: L("Preset selected: %@. Tap Apply Glass Control."), L(preset.title))
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Image(systemName: preset.icon)
                                        .foregroundColor(glasserAccent)
                                    Spacer()
                                    if isPresetActive(preset) {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(glasserAccent)
                                    }
                                }
                                Text(L(preset.title))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text(L(preset.blurb))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                            .padding(12)
                            .background(isPresetActive(preset)
                                        ? glasserAccent.opacity(0.10)
                                        : Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isPresetActive(preset)
                                              ? glasserAccent.opacity(0.55)
                                              : Color.primary.opacity(0.08), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            Section(header: HeaderLabel(text: "Appearance", icon: "circle.lefthalf.filled"),
                    footer: Text("100% transparency is stock glass; lower is more opaque. Dimming adds a dark overlay.")) {
                GlassPercentSlider(title: "Background Blur", icon: "aqi.medium", value: $config.blur)
                GlassPercentSlider(title: "Transparency", icon: "circle.lefthalf.filled", value: $config.transparency)
                GlassPercentSlider(title: "Background Dimming", icon: "moon.fill", value: $config.dimming)
                Toggle(L("Reflections"), isOn: $config.reflections)
                Toggle(L("Glass Borders"), isOn: $config.borders)
                Toggle(L("Refraction (Experimental)"), isOn: $config.refraction)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text(L("Refraction is experimental: it has no visible effect on some iOS versions. Reflections and Borders are verified on iOS 27."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section(header: HeaderLabel(text: "Individual Controls", icon: "slider.horizontal.3"),
                    footer: Text("Off leaves an element at stock. Custom gives it its own values.")) {
                ForEach($config.elements) { $element in
                    GlassElementEditor(element: $element, summary: summary(for: element))
                }
            }

            Section(header: HeaderLabel(text: "Dock Background", icon: "dock.rectangle"),
                    footer: Text("Hides the Dock background, icons stay visible. Dock changes need a respring, then Apply again.")) {
                Toggle(L("Dock Background Disabler"), isOn: $config.dockDisabler)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text(L("Known issue: on some versions the Dock background only turns grey instead of hiding."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section(header: HeaderLabel(text: "About", icon: "info.circle")) {
                NavigationLink {
                    CreditsView()
                } label: {
                    Label(L("Credits"), systemImage: "heart.fill")
                }
            }
        }
        .disabled(running)
        .listStyle(.insetGrouped)
        .tint(glasserAccent)
        .navigationTitle("Glasser")
        .navigationBarTitleDisplayMode(.inline)
        .glasserListSectionSpacing()
        .safeAreaInset(edge: .bottom) { applyBar }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showLogs = true
                } label: {
                    Image(systemName: "terminal")
                }
                .accessibilityLabel(L("Logs"))
            }
        }
        .sheet(isPresented: $showLogs) {
            LogsView(logger: globallogger)
        }
        .onAppear {
            CyanideHomeRuntime.bootstrap()
            loadConfig()
            prepareProfileIfNeeded()
        }
    }

    // MARK: Header

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Liquid Glass"))
                    .font(.system(.title, design: .serif).weight(.semibold))
                Rectangle()
                    .fill(glasserAccent)
                    .frame(width: 40, height: 2)
                Text(L("Tune Dock, Control Center and folders"))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 4)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        }
    }

    // MARK: Apply bar

    private var applyBar: some View {
        VStack(spacing: 8) {
            Text(status.isEmpty ? L("Recipes last until respring; style switches persist until reset.") : status)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
            Button {
                apply(reset: false)
            } label: {
                HStack(spacing: 8) {
                    if running { ProgressView().tint(.white) }
                    Label(L("Apply Glass Control"), systemImage: "paintbrush")
                        .font(.body.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundColor(.white)
                .background(glasserAccent.opacity((!mgr.rcready || running) ? 0.4 : 1))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(!mgr.rcready || running)
            HStack(spacing: 16) {
                Button {
                    apply(reset: true)
                } label: {
                    Label(L("Reset to Defaults"), systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .font(.subheadline.weight(.semibold))
                .disabled(running || !mgr.rcready)
                Button {
                    mgr.respring()
                } label: {
                    Label(L("Respring"), systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .font(.subheadline.weight(.semibold))
                .disabled(running || !mgr.dsready)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
        }
    }

    /// Selected state is derived from the live config, so manual edits
    /// clear the checkmark instead of leaving a stale preset highlighted.
    private func isPresetActive(_ preset: GlassPresetID) -> Bool {
        var candidate = GlassControlConfig()
        candidate.apply(preset)
        return candidate == config
    }

    private func summary(for element: GlassElementState) -> String {
        if element.id == "dock" && config.dockDisabler {
            return L("Dock background hidden below; sliders still apply to the bar")
        }
        guard element.included else { return L("Not applied") }
        guard element.custom else { return L("Follows Appearance") }
        return String(format: L("Blur %d%% · Transparency %d%% · Dimming %d%%"),
                      Int(element.blur.rounded()), Int(element.transparency.rounded()), Int(element.dimming.rounded()))
    }

    // MARK: Setup

    @ViewBuilder
    private var setupSection: some View {
        if mgr.rcready {
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text(L("Ready — SpringBoard RemoteCall is connected"))
                        .font(.subheadline)
                    Spacer()
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }
        } else {
        Section(header: HeaderLabel(text: "Setup", icon: "bolt.fill"),
                footer: Text("Run the exploit, then initialize RemoteCall on SpringBoard. Needed once per launch; respring or reboot requires running it again.")) {
            Group {
                if mgr.dsrunning {
                    HStack {
                        Text(String(format: L("Running exploit… %d%%"), Int(mgr.dsprogress * 100)))
                        Spacer()
                        ProgressView()
                    }
                } else if mgr.rcrunning {
                    HStack {
                        Text(L("Initializing RemoteCall…"))
                        Spacer()
                        ProgressView()
                    }
                } else {
                    Label(mgr.dsready ? L("Exploit ready — RemoteCall not initialized") : L("Exploit not running"),
                          systemImage: mgr.dsready ? "checkmark.circle" : "circle")
                        .foregroundColor(.secondary)
                }

                if fetchingProfile && !mgr.profileReady {
                    HStack {
                        Text(L("Fetching Signed Profile..."))
                        Spacer()
                        ProgressView()
                    }
                } else if !mgr.profileReady && !mgr.dsrunning && !mgr.dsready {
                    Text(L("Unsupported device or iOS build: no signed profile available"))
                        .font(.footnote)
                        .foregroundColor(.red)
                    Text(String(format: "%@ / %@", String(cString: lara_profile_current_machine()), String(cString: lara_profile_current_build())))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .monospaced()
                    Button {
                        prepareProfileIfNeeded()
                    } label: {
                        if fetchingProfile {
                            HStack { Text(L("Fetching Signed Profile...")); ProgressView() }
                        } else {
                            Text(L("Fetch Signed Profile"))
                        }
                    }
                    .disabled(fetchingProfile)
                }

                Button {
                    offsets_init()
                    mgr.profileReady = lara_profile_ready()
                    mgr.run()
                } label: {
                    Label((mgr.dsattempted && mgr.dsfailed) ? L("Retry Exploit") : L("Run Exploit"),
                          systemImage: "bolt.fill")
                }
                .disabled(mgr.dsready || mgr.dsrunning || isdebugged() || !mgr.profileReady)

                if mgr.dsfailed || mgr.rcfailed || profileFetchFailed {
                    HStack(spacing: 8) {
                        Text(L("Setup failed. Check the log for the reason."))
                            .font(.footnote)
                            .foregroundColor(.red)
                        Spacer()
                        Button(L("Logs")) { showLogs = true }
                    }
                }

                if mgr.dsready && !mgr.rcready {
                    Button {
                        mgr.rcinit(process: "SpringBoard", migbypass: false) { success in
                            if success {
                                mgr.logmsg("rc init succeeded!")
                            } else {
                                mgr.rcfailed = true
                            }
                        }
                    } label: {
                        Label(L("Initialize RemoteCall"), systemImage: "syringe")
                    }
                    .disabled(mgr.rcrunning || isdebugged())
                }
            }
        }
        }
    }

    private func prepareProfileIfNeeded() {
        guard !mgr.profileReady, !fetchingProfile, !mgr.dsrunning, !mgr.dsready else { return }
        fetchingProfile = true
        profileFetchFailed = false
        RemoteProfileUpdater.shared.refreshProfile { ok, _ in
            DispatchQueue.main.async {
                offsets_init()
                mgr.profileReady = lara_profile_ready()
                fetchingProfile = false
                profileFetchFailed = !ok && !mgr.profileReady
                print("[profileui] fetch result=\(ok ? 1 : 0) ready=\(mgr.profileReady ? 1 : 0)")
                fflush(stdout)
            }
        }
    }

    private func loadConfig() {
        guard !loaded else { return }
        loaded = true
        if let dict = UserDefaults.standard.dictionary(forKey: glassControlConfigKey) {
            config = GlassControlConfig(dictionary: dict)
        }
    }

    private func apply(reset: Bool) {
        guard !running else { return }
        guard mgr.rcready else {
            status = L("Not ready — finish Setup first.")
            return
        }
        running = true
        applyGeneration += 1
        let generation = applyGeneration
        status = L("Applying Glass Control…")

        // The bridge reads the saved config, so stage the target there, but
        // keep the on-screen config untouched until success; on failure the
        // previously saved config is restored.
        let target = reset ? GlassControlConfig() : config
        let previousSaved = UserDefaults.standard.dictionary(forKey: glassControlConfigKey)
        if reset {
            UserDefaults.standard.removeObject(forKey: glassControlConfigKey)
        } else {
            UserDefaults.standard.set(target.dictionary(), forKey: glassControlConfigKey)
        }
        UserDefaults.standard.synchronize()

        let changes = target.globalPreferenceChanges()
        let glassKeys = Array(changes.keys)
        let needsDockBar = target.dockNeedsClassicBar
        let resetFlag = reset
        let mgrRef = mgr
        let showDockHint = needsDockBar && !dockClassicHintShown

        // Watchdog: never leave the page locked in "running".
        watchdog?.cancel()
        let item = DispatchWorkItem {
            guard self.running, self.applyGeneration == generation else { return }
            self.running = false
            self.status = L("Apply timed out. Check logs; the result may still land.")
        }
        watchdog = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 90, execute: item)

        DispatchQueue.global(qos: .userInitiated).async {
            let store = PreferenceStore.shared
            // Mirror to both domains like the autorun path: iOS 27 reads
            // the SB* switches from .GlobalPreferences, older releases and
            // the Dock classic-bar switch also consult com.apple.springboard.
            // Each write read-back verifies inside PreferenceStore.
            let prefsResult: PreferenceWriteResult
            if resetFlag {
                let restored = store.restore(keys: glassKeys,
                                             domains: [.globalPreferences, .springboard],
                                             mgr: mgrRef)
                prefsResult = PreferenceWriteResult(ok: restored.ok, message: restored.message)
            } else {
                let global = store.write(changes: changes, to: .globalPreferences, mgr: mgrRef, saveOriginals: true)
                let springboard = store.write(changes: changes, to: .springboard, mgr: mgrRef, saveOriginals: true)
                prefsResult = PreferenceWriteResult(
                    ok: global.ok && springboard.ok,
                    message: [global, springboard].filter { !$0.ok }.map(\.message).joined(separator: "; "))
            }
            if prefsResult.ok {
                lara_flush_cfprefsd()
                store.flushPreferencesDaemon(for: .globalPreferences)
                store.flushPreferencesDaemon(for: .springboard)
            }

            DispatchQueue.main.async {
                var bridgeWhy = ""
                CyanideHomeRuntime.runSpringBoard(mgrRef, name: "Glass Control") {
                    var why = [CChar](repeating: 0, count: 512)
                    let ok = ch_glass_apply_saved(&why, why.count)
                    if !ok { bridgeWhy = String(cString: why) }
                    return ok
                } completion: { ok in
                    // Single exit point: status is always written here.
                    guard generation == self.applyGeneration else { return }
                    self.watchdog?.cancel()
                    self.running = false
                    if ok {
                        self.config = target
                        if resetFlag {
                            UserDefaults.standard.removeObject(forKey: glassControlConfigKey)
                            UserDefaults.standard.synchronize()
                            self.dockClassicHintShown = false
                        }
                        var msg = resetFlag
                            ? L("Glass Control reset to Apple's defaults. Respring if anything still looks changed.")
                            : L("Glass Control applied.")
                        msg += " " + (prefsResult.ok
                            ? L("Preferences written and verified.")
                            : L("Preferences: ") + prefsResult.message)
                        if showDockHint {
                            self.dockClassicHintShown = true
                            msg += " " + L("Dock: respring to load the classic blur bar, then tap Apply again.")
                        } else if target.reflections == false || target.refraction == false || target.borders == false {
                            msg += " " + L("Respring to refresh the system-wide Glass style switches.")
                        }
                        self.status = msg
                    } else {
                        // Roll the staged config back; on-screen config was
                        // never changed.
                        if let previousSaved {
                            UserDefaults.standard.set(previousSaved, forKey: glassControlConfigKey)
                        } else {
                            UserDefaults.standard.removeObject(forKey: glassControlConfigKey)
                        }
                        UserDefaults.standard.synchronize()
                        var msg = bridgeWhy.isEmpty ? L("Apply failed. Check logs.") : bridgeWhy
                        if !prefsResult.ok {
                            msg += " " + L("Preferences: ") + prefsResult.message
                        } else {
                            msg += " " + L("Preferences were written; recipes were not applied.")
                        }
                        self.status = msg
                    }
                }
            }
        }
    }

}

// MARK: - Controls

private struct GlassPercentSlider: View {
    let title: String
    var icon: String = ""
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if !icon.isEmpty {
                    Image(systemName: icon)
                        .font(.subheadline)
                        .frame(width: 20)
                        .foregroundColor(glasserAccent)
                }
                Text(L(title))
                    .font(.subheadline)
                Spacer()
                Text("\(Int(value.rounded()))%")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                    .frame(width: 48, alignment: .trailing)
            }
            Slider(value: $value, in: 0...100, step: 1)
        }
        .padding(.vertical, 2)
    }
}

private struct GlassElementEditor: View {
    @Binding var element: GlassElementState
    let summary: String

    var body: some View {
        DisclosureGroup {
            Toggle(L("Apply"), isOn: $element.included)
            if element.included {
                Toggle(L("Custom settings"), isOn: $element.custom)
                if element.custom {
                    GlassPercentSlider(title: "Blur", value: $element.blur)
                    GlassPercentSlider(title: "Transparency", value: $element.transparency)
                    GlassPercentSlider(title: "Dimming", value: $element.dimming)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: element.icon)
                    .frame(width: 24)
                    .foregroundColor(glasserAccent)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(L(element.title))
                            .font(.headline)
                        if element.experimental {
                            Text(L("EXPERIMENTAL"))
                                .font(.caption2)
                                .fontWeight(.semibold)
                                .foregroundColor(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                    Text(summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

// MARK: - Live preview

private struct GlassLivePreview: View {
    let config: GlassControlConfig
    @Environment(\.colorScheme) private var colorScheme

    // Muted warm icon colors, no saturated clash.
    private let iconColors: [Color] = [
        Color(red: 0.851, green: 0.467, blue: 0.341),
        Color(red: 0.780, green: 0.659, blue: 0.478),
        Color(red: 0.545, green: 0.616, blue: 0.522),
        Color(red: 0.478, green: 0.545, blue: 0.616),
    ]
    private let dockIcons = ["phone.fill", "safari.fill", "message.fill", "music.note"]

    var body: some View {
        let panel = config.effective("ccBackground")
        let dock = config.effective("dock")
        let panelWhite = (1 - panel.transparency / 100) * 0.85
        let panelDim = panel.dimming / 100 * 0.6
        let dockWhite = (1 - dock.transparency / 100) * 0.85
        let dockDim = dock.dimming / 100 * 0.6
        let dark = colorScheme == .dark

        return ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.165, green: 0.129, blue: 0.110),
                       Color(red: 0.090, green: 0.075, blue: 0.063)]
                    : [Color(red: 0.957, green: 0.918, blue: 0.859),
                       Color(red: 0.875, green: 0.796, blue: 0.698)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(
                colors: [glasserAccent.opacity(dark ? 0.30 : 0.20), .clear],
                startPoint: .topTrailing, endPoint: .center)
            orangeLines(dark: dark)

            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Control Center"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(dark ? .white.opacity(0.75) : .black.opacity(0.70))
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(Color.white.opacity(panelWhite)))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(Color.black.opacity(panelDim)))
                            .overlay(
                                config.reflections
                                    ? LinearGradient(colors: [.white.opacity(0.32), .clear,
                                                              glasserAccent.opacity(0.10)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing)
                                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                    : nil
                            )
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(config.borders
                                              ? LinearGradient(colors: [.white.opacity(0.65),
                                                                        .white.opacity(0.12)],
                                                               startPoint: .topLeading,
                                                               endPoint: .bottomTrailing)
                                              : LinearGradient(colors: [.clear], startPoint: .top,
                                                               endPoint: .bottom),
                                              lineWidth: 1))
                        HStack(spacing: 16) {
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    miniButton("wifi", active: true, dark: dark)
                                    miniButton("antenna.radiowaves.left.and.right", dark: dark)
                                }
                                HStack(spacing: 8) {
                                    miniButton("moon.fill", dark: dark)
                                    miniButton("airplane", dark: dark)
                                }
                            }
                            Spacer()
                            pillSlider("sun.max.fill", fill: 0.7, dark: dark)
                            pillSlider("speaker.wave.2.fill", fill: 0.45, dark: dark)
                        }
                        .padding(16)
                        .blur(radius: panel.blur / 100 * 2)
                    }
                    .frame(height: 104)
                }

                HStack(spacing: 16) {
                    ForEach(0..<4, id: \.self) { i in
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [iconColors[i],
                                                              iconColors[i].opacity(0.72)],
                                                     startPoint: .top, endPoint: .bottom))
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                                     startPoint: .top, endPoint: .center))
                            Image(systemName: dockIcons[i])
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 44, height: 44)
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .blur(radius: config.dockDisabler ? 0 : dock.blur / 100 * 1.5)
                .background {
                    if !config.dockDisabler {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color.white.opacity(dockWhite)))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color.black.opacity(dockDim)))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(config.borders ? Color.white.opacity(0.45) : Color.clear,
                                              lineWidth: 1))
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    }
                }
            }
            .padding(16)
        }
        .frame(height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .accessibilityLabel(L("Glass Control preview"))
    }

    /// Restrained static orange-line accent, a few thin curves only.
    private func orangeLines(dark: Bool) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Path { path in
                        let y = h * (0.10 + 0.09 * CGFloat(i))
                        path.move(to: CGPoint(x: w * 0.55, y: y + 24))
                        path.addQuadCurve(to: CGPoint(x: w + 8, y: y - 16),
                                          control: CGPoint(x: w * 0.82, y: y + 28))
                    }
                    .stroke(glasserAccent.opacity(dark ? 0.38 - 0.10 * Double(i)
                                                       : 0.30 - 0.08 * Double(i)),
                            lineWidth: 1.5)
                }
                Path { path in
                    path.move(to: CGPoint(x: -8, y: h * 0.92))
                    path.addQuadCurve(to: CGPoint(x: w * 0.38, y: h * 0.78),
                                      control: CGPoint(x: w * 0.16, y: h * 0.98))
                }
                .stroke(glasserAccent.opacity(dark ? 0.22 : 0.18), lineWidth: 1.5)
            }
        }
    }

    private func miniButton(_ systemName: String, active: Bool = false, dark: Bool) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(active || dark ? .white : .black.opacity(0.72))
            .frame(width: 40, height: 40)
            .background(active ? glasserAccent
                               : (dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08)))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(dark ? 0.18 : 0.35),
                                           lineWidth: 0.5))
    }

    private func pillSlider(_ systemName: String, fill: Double, dark: Bool) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(dark ? Color.white.opacity(0.30) : Color.white.opacity(0.55))
                .frame(height: 88 * fill)
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(dark ? .white : .black.opacity(0.72))
                .padding(.bottom, 8)
        }
        .frame(width: 36, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

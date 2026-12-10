import MacWinKit
import SwiftUI

let sikarugirReleases = "https://github.com/Sikarugir-App"  // the project; Creator downloads come from its Creator repository
let repoURL = "https://github.com/Framor81/MacWin"
let reportURL = repoURL + "/issues/new?template=compatibility.yml"
let discussionsURL = repoURL + "/discussions"
let accent = Color(red: 0.42, green: 0.45, blue: 1.0)

enum Page: String, CaseIterable, Identifiable {
    case library = "Library", check = "Will It Run?", setup = "Setup", settings = "Settings", about = "About"
    var id: Self { self }  // List selection matches rows by id, so it must be the Page itself
    var icon: String { ["Library": "square.grid.2x2.fill", "Will It Run?": "sparkle.magnifyingglass", "Setup": "checklist", "Settings": "gearshape", "About": "info.circle"][rawValue]! }
}

@main
struct MacWinApp: App {
    @State private var model = AppModel()
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue

    var body: some Scene {
        Window("MacWin", id: "main") {
            RootView(model: model).frame(minWidth: 860, minHeight: 580).tint(accent)
                // Set the whole app's appearance through AppKit: SwiftUI's preferredColorScheme doesn't
                // reliably go back to the system setting, which left black text on navy.
                .onChange(of: appearance, initial: true) { NSApp.appearance = Appearance(rawValue: appearance)?.nsAppearance }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { model.checkForUpdates() }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.page = .settings }.keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) {
                Button("Add a Game…") { model.addingGame = true }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!model.steamReady)
            }
            CommandMenu("Game") {
                Button("Game Settings…") { model.settingsItem = model.selected }
                    .keyboardShortcut("i", modifiers: .command)
                    .disabled(model.selected?.installed != true)
                Button("Diagnose…") { if let item = model.selected { model.diagnose(item) } }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.selected?.installed != true)
            }
            CommandMenu("Steam") {
                Button("Open Windows Steam") { model.openSteamWindow() }.disabled(!model.steamReady)
                Button("Stop Everything") { model.stopEverything() }.keyboardShortcut(".", modifiers: .command)
                    .disabled(model.wineAction != nil)
                Button("Restart Steam") { model.restartWine() }.keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(!model.steamReady || model.wineAction != nil)
                Divider()
                Button("Use Existing Wrapper…") { model.useExistingWrapper() }
            }
            CommandGroup(replacing: .help) {
                Button("Tutorial: Add a Game and Change Settings…") { model.open(repoURL + "/blob/main/docs/add-a-game.md") }
                Button("Open My Profiles Folder") { model.openProfilesFolder() }
                Divider()
                Button("Release Notes") { model.open(releaseNotesURL(MacWinKit.version)) }
                Button("Show Logs in Finder") { model.showLogs() }
                Button("Report a Problem…") { model.reportProblem(nil) }
                Button("Report a Result…") { model.open(reportURL) }
                Button("Suggest a Game…") { model.suggestGame() }
                Button("Feedback & Ideas…") { model.open(discussionsURL) }
                Button("Check a Controller…") { model.checkingController = true }
                Button("MacWin on GitHub") { model.open(repoURL) }
            }
        }

        // MacWin's files: a window of its own, so it can be moved and resized.
        Window("MacWin's Files", id: "files") {
            FilesWindow(model: model).background(SurfaceStyle())
        }
        .defaultSize(width: 680, height: 600)
        .windowResizability(.contentMinSize)
    }
}

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    var sidebar: some View {
        List(Page.allCases, selection: $model.page) { page in
            Label(page.rawValue, systemImage: page.icon)
                .badge(page == .setup && !model.steamReady ? Text("!") : nil)
        }
        .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
        .scrollContentBackground(colorScheme == .dark ? .hidden : .automatic)
        .background(colorScheme == .dark ? Navy.sidebar : Color.clear)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Button { model.open(discussionsURL) } label: {
                    Label("Feedback & Ideas", systemImage: "bubble.left.and.bubble.right")
                }
                .buttonStyle(GlowButtonStyle())
                .help("Ask questions, share ideas and tell us how MacWin works for you, on GitHub Discussions")
                SteamStatusCard(model: model)
            }
            .padding(12)
        }
    }

    @ViewBuilder var page: some View {
        switch model.page ?? .library {
        case .library: LibraryView(model: model, goToSetup: { model.page = .setup })
        case .check: WillItRunView(model: model)
        case .setup: SetupView(model: model)
        case .settings: SettingsView(model: model)
        case .about: AboutView(model: model)
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            page.frame(maxWidth: .infinity, maxHeight: .infinity).background(SurfaceStyle())
        }
        .onChange(of: model.loaded) { if !model.steamReady { model.page = .setup } }
        .alert("Something went wrong", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
            Button("Show Logs") { model.showLogs(); model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
        .alert("\(model.stuckGame?.profile.name ?? "The game") didn't start",
               isPresented: Binding(get: { model.stuckGame != nil }, set: { if !$0 { model.stuckGame = nil } })) {
            Button("Restart Steam") { model.stuckGame = nil; model.restartWine() }
            Button("Report a Problem") { let game = model.stuckGame?.profile; model.stuckGame = nil; model.reportProblem(game) }
            Button("Not Now", role: .cancel) { model.stuckGame = nil }
        } message: {
            Text("Wine can get stuck, for example after a game closes badly. Restarting it quits Steam and any games, then opens Steam again. Then click Play.")
        }
        .alert(suggestTitle, isPresented: Binding(get: { model.suggestion != nil }, set: { if !$0 { model.suggestion = nil } }),
               presenting: model.suggestion) { suggestion in
            Button(suggestion.antiCheat == nil ? "Suggest" : "Suggest Anyway") { model.openGameRequest(suggestion) }
            Button("Cancel", role: .cancel) {}
        } message: { suggestion in
            if let name = suggestion.name, let found = suggestion.antiCheat {
                Text("Anti-cheat doesn't run under Wine on a Mac, so \(name) most likely can't be supported. Ask anyway if it only uses \(found) online.")
            } else {
                Text("Games with anti-cheat, such as Easy Anti-Cheat, BattlEye or Vanguard, almost never run on a Mac, so MacWin can't support them. Check the game's Steam page first. Your request opens on GitHub, where others can vote for it.")
            }
        }
        .sheet(isPresented: Binding(get: { model.showingUpdate }, set: { model.showingUpdate = $0 })) {
            UpdateSheet(model: model).background(SurfaceStyle())
        }
        .sheet(isPresented: Binding(get: { model.checkingController }, set: { model.checkingController = $0 })) {
            ControllerSheet().background(SurfaceStyle())
        }
        .sheet(isPresented: Binding(get: { model.addingGame }, set: { model.addingGame = $0 })) {
            AddGameSheet(model: model).background(SurfaceStyle())
        }
        .sheet(item: Binding(get: { model.diagnosing }, set: { if $0 == nil { model.stopDiagnosis() } else { model.diagnosing = $0 } })) { item in
            DiagnoseSheet(model: model, item: item).background(SurfaceStyle())
        }
        .sheet(item: Binding(get: { model.settingsItem }, set: { model.settingsItem = $0 })) { item in
            GameSettingsSheet(model: model, item: item).background(SurfaceStyle())
        }
        .sheet(item: Binding(get: { model.fixesGame.map(FixesSheet.Item.init) }, set: { model.fixesGame = $0?.profile })) { item in
            FixesSheet(profile: item.profile, prefixID: model.prefixID).background(SurfaceStyle())
        }
    }
}

extension RootView {
    var suggestTitle: String {
        guard let name = model.suggestion?.name else { return "Suggest a game" }
        if let found = model.suggestion?.antiCheat { return "\(name) uses \(found)" }
        return "Ask for \(name) to be supported?"
    }
}

/// Bottom of the sidebar: is Windows Steam open and signed in?
struct SteamStatusCard: View {
    let model: AppModel

    var color: Color {
        switch model.steam {
        case .signedIn: return .green
        case .waitingForSignIn: return .orange
        case .closed: return .secondary
        case .notSetUp: return .red
        }
    }

    var detail: String {
        switch model.steam {
        case .signedIn: return "Ready to play"
        case .waitingForSignIn: return "Sign in in the Steam window"
        case .closed: return "Opens and signs in when you play"
        case .notSetUp: return "Finish Setup first"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 8, height: 8)
                    .shadow(color: color.opacity(0.8), radius: model.steam == .signedIn ? 4 : 0)
                    .animation(.easeInOut(duration: 0.3), value: model.steam)
                Text(model.steam.label).font(.callout.weight(.semibold))
            }
            if let action = model.wineAction {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(action.message).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(model.steamNotice ?? detail).font(.caption).foregroundStyle(.secondary)
            }
            if model.steam == .closed || model.steam == .waitingForSignIn {
                Button(model.steam == .closed ? "Open Steam" : "Show Steam") { model.openSteamWindow() }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// A quiet sidebar link that lights up under the pointer: it glows in the accent color and its icon grows,
/// so it reads as something to click.
struct GlowButtonStyle: ButtonStyle {
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(GlowLabelStyle(lit: hovering, reduceMotion: reduceMotion))
            .foregroundStyle(hovering ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(accent.opacity(hovering ? 0.22 : 0))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(hovering ? 0.7 : 0), lineWidth: 1))
                    .shadow(color: accent.opacity(hovering ? 0.6 : 0), radius: hovering ? 10 : 0)
            }
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

private struct GlowLabelStyle: LabelStyle {
    let lit: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .foregroundStyle(lit ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                .scaleEffect(lit && !reduceMotion ? 1.15 : 1)
                .rotationEffect(.degrees(lit && !reduceMotion ? -8 : 0))
            configuration.title
        }
    }
}

/// A rounded label like "Works" or "Untested".
struct Pill: View {
    let text: String
    var color: Color = .secondary
    var onDark = false  // over artwork: a dark glass capsule, so white text stays readable on any art
    var dot = false     // a colored dot before the text, e.g. "● Running" (VoiceOver reads only the text)
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 5) {
            if dot { Circle().fill(color).frame(width: 6, height: 6).accessibilityHidden(true) }
            Text(text)
        }
        .font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
        // On light backgrounds a light green on pale green is hard to read, so the text is darkened there.
        .foregroundStyle(onDark ? .white : color)
        .brightness(onDark || scheme == .dark ? 0 : -0.3)
        .background {
            if onDark {
                Capsule().fill(.black.opacity(0.55)).overlay(Capsule().strokeBorder(color.opacity(0.9), lineWidth: 1.5))
            } else {
                Capsule().fill(color.opacity(0.15))
            }
        }
    }
}

extension Rating {
    var color: Color {
        switch self {
        case .works: return .green
        case .worksWithTip: return .teal
        case .untested: return .orange
        case .antiCheat, .broken: return .red
        }
    }
}

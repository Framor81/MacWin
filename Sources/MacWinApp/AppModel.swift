import AppKit
import Foundation
import MacWinKit
import Observation

let startSteamEarlyKey = "startSteamWhenMacWinOpens"

enum CheckState: Equatable {
    var isOK: Bool { if case .ok = self { return true } else { return false } }
    case ok(String)
    case needed(String)
    case checking
}

/// Windows Steam's sign-in state, read from the wrapper (never from your account).
enum SteamState: Equatable {
    case notSetUp, closed, waitingForSignIn, signedIn

    var label: String {
        switch self {
        case .notSetUp: return "Steam not set up"
        case .closed: return "Steam closed"
        case .waitingForSignIn: return "Not signed in"
        case .signedIn: return "Signed in to Steam"
        }
    }
}

/// How well a game runs, in the same four words everywhere: the cards, the game's page and Game Settings.
enum Rating {
    case works, worksWithTip, untested, antiCheat, broken

    init(_ profile: GameProfile?) {
        switch profile?.status?["rating"]?.string {
        case "works": self = .works
        // MacWin applies a game's settings itself, so only a tip players must follow is worth a different word.
        case "tweaks-required": self = profile?.notes.isEmpty == false ? .worksWithTip : .works
        case "broken": self = .broken
        default: self = .untested
        }
    }

    var label: String {
        switch self {
        case .works: return "Works"
        case .worksWithTip: return "Works with a tip"
        case .untested: return "Untested"
        case .antiCheat: return "Anti-cheat"
        case .broken: return "Doesn't work"
        }
    }
}

/// One game in the library: a profiled game, or any other game installed in Windows Steam.
struct LibraryItem: Identifiable, Equatable {
    let profile: GameProfile
    let tested: Bool
    var installed: Bool
    var cover: URL?
    var hero: URL?
    var installDir: URL?
    var logo: URL?
    /// Anti-cheat found in an untested game's folder, such as "Easy Anti-Cheat": it most likely won't start.
    var antiCheat: String?
    var lastPlayed: Date?
    var id: String { profile.id }
    var rating: Rating { tested ? Rating(profile) : antiCheat != nil ? .antiCheat : .untested }

    static func == (a: LibraryItem, b: LibraryItem) -> Bool {
        // Compare the whole profile too, so an edited profile shows up without a restart.
        a.id == b.id && a.installed == b.installed && a.cover == b.cover && a.installDir == b.installDir && a.hero == b.hero && a.logo == b.logo
            && a.antiCheat == b.antiCheat && a.lastPlayed == b.lastPlayed
            && a.profile.toJSON() == b.profile.toJSON()
    }
}

/// Everything the window shows. Slow work runs off the main thread; results come back on it.
@Observable final class AppModel {
    // MACWIN_PREFIX and MACWIN_SETUP_NAME let a second, separate setup run (for demos and testing).
    let prefixID = ProcessInfo.processInfo.environment["MACWIN_PREFIX"].flatMap { (try? validatePrefixID($0)) == nil ? nil : $0 } ?? defaultPrefixID
    let setupName = ProcessInfo.processInfo.environment["MACWIN_SETUP_NAME"] ?? "MacWin Steam"
    let paths = AppPaths()

    var sikarugir: CheckState = .checking
    var steamInstalled: CheckState = .checking
    var steamReady = false
    var loaded = false  // the first status check has finished
    var steam: SteamState = .closed
    var rosetta: CheckState = .checking
    var library: [LibraryItem] = []
    var selection: String?
    var status: [String: String] = [:]  // game id → what it's doing
    var busy: Set<String> = []
    var running: [String: [Int32]] = [:]  // game id → its Wine processes
    var launching: [String: Date] = [:]   // Play was clicked; waiting for the game to appear
    var runningSince: [String: Date] = [:]  // when each running game appeared
    private var goneSince: [String: Date] = [:]  // a running game disappeared; confirmed gone after a few seconds
    private(set) var stopping: Set<String> = []  // being closed on purpose: shows "Closing…", and no "closed after N seconds" help
    var wineAction: WineAction?  // Stop Everything or Restart Steam at work; their buttons wait while it's set
    var failure: [String: String] = [:]     // game id → it closed soon after starting
    var trying: [String: String] = [:]      // game id → graphics layer being tried just this once
    var graphicsInUse: [String: GraphicsInUse] = [:]  // what the running game really uses
    var preflight: [PreflightIssue] = preflightIssues()  // Apple silicon, disk space, macOS; refreshed on each check
    var diagnosing: LibraryItem?            // the Diagnose sheet is open for this game
    var diagnosisSteps: [CheckStep] = []
    var diagnosisVerdict: String?
    var diagnosisText = ""
    private var diagnosisTask: Task<Void, Never>?

    var settingUp = false
    var setupStep = 0
    var setupLines: [String] = []
    var error: String?
    var fixesGame: GameProfile?
    var profileProblems: [ProfileProblem] = []
    var settingsItem: LibraryItem?  // the game whose Game Settings sheet is open
    var addingGame = false  // the Add a Game sheet is open
    var page: Page? = .library  // the sidebar page; menus switch it too
    var steamNotice: String?  // shown under Steam's status while MacWin fixes something
    var stuckGame: LibraryItem?  // a game that was started but never appeared; offers Restart Steam

    private var refreshing = false
    private var timer: Timer?

    /// The chosen game, or else the one played most recently.
    var selected: LibraryItem? {
        library.first { $0.id == selection }
            ?? library.filter(\.installed).max { ($0.lastPlayed ?? .distantPast, $1.profile.name) < ($1.lastPlayed ?? .distantPast, $0.profile.name) }
            ?? library.first
    }
    var setupComplete: Bool { steamReady && sikarugir != .checking }

    init() {
        checkRosetta()
        refresh()
        // Re-check on its own, so signing in or finishing Creator shows up without a click.
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        DispatchQueue.global().async {
            let files = (try? findSikarugirFiles()) != nil
            let prefix = try? prefixStatus(self.prefixID, self.paths)
            let ready = prefix?.ready ?? false
            var steam = SteamState.notSetUp
            if let prefix, ready {
                steam = !steamRunning(prefix.path) ? .closed : steamSignedIn(prefix.path) ? .signedIn : .waitingForSignIn
            }
            let problems = loadAllProfiles().problems
            let library = ready ? self.loadLibrary(prefix!.path) : loadProfiles().map {
                LibraryItem(profile: $0, tested: true, installed: false)
            }
            var running: [String: [Int32]] = [:]
            if let prefix, ready {
                let dirs = library.compactMap(\.installDir)
                let pids = runningGames(prefix: prefix.path, installDirs: dirs)
                for item in library { if let dir = item.installDir, let found = pids[dir] { running[item.id] = found } }
            }
            DispatchQueue.main.async {
                // Once Steam is set up, missing or too-old Sikarugir files only matter for repairs, so say so.
                // Assign only what changed: every assignment redraws the views that read it, every 3 seconds.
                self.update(\.sikarugir, files ? .ok("Ready. Free, open-source Wine from Sikarugir.")
                    : ready ? .needed("The engine's files are missing or too old for D3DMetal. Download fetches the tested ones; Settings → Repair does too.")
                    : .needed("The free engine that runs Windows programs, about 250 MB from Sikarugir's official GitHub."))
                self.update(\.steamReady, ready)
                self.update(\.steamInstalled, ready ? .ok("Installed. It's the real Steam app, for Windows.")
                    : .needed("Not set up yet. Set Up builds it and opens Steam so you can sign in."))
                self.update(\.steam, steam)
                self.update(\.library, library)
                self.update(\.running, running)
                self.update(\.profileProblems, problems)
                for id in running.keys {
                    if self.launching[id] != nil { self.launching[id] = nil }
                    if self.status[id] != nil { self.status[id] = nil }
                }
                self.noticeExits(running)
                for id in running.keys where !self.graphicsChecked.contains(id) {
                    self.graphicsChecked.insert(id)
                    self.checkGraphics(id)
                }
                for (id, started) in self.launching where Date().timeIntervalSince(started) > 120 {
                    self.launching[id] = nil
                    self.status[id] = "It didn't start. Restart Steam (Steam menu), then click Play again."
                    if self.stuckGame == nil { self.stuckGame = self.library.first { $0.id == id } }
                }
                self.update(\.loaded, true)
                if !ready { self.update(\.preflight, preflightIssues()) }
                if steam == .signedIn && self.steamNotice == "Starting Steam in the background…" { self.steamNotice = nil }
                self.ensureGraphicsIfNeeded()
                self.startSteamEarlyIfWanted()
                self.refreshing = false
            }
        }
    }

    /// Set a value only if it changed, so the 3-second refresh doesn't redraw views for nothing.
    private func update<Value: Equatable>(_ key: ReferenceWritableKeyPath<AppModel, Value>, _ value: Value) {
        if self[keyPath: key] != value { self[keyPath: key] = value }
    }

    /// Anti-cheat per game folder, so the 3-second refresh doesn't search every game's files again. "" means none.
    private let antiCheatFound = NSCache<NSURL, NSString>()

    private func antiCheat(in dir: URL) -> String? {
        if let known = antiCheatFound.object(forKey: dir as NSURL) { return known.length == 0 ? nil : known as String }
        let found = detectAntiCheat(in: dir)
        antiCheatFound.setObject((found ?? "") as NSString, forKey: dir as NSURL)
        return found
    }

    private func loadLibrary(_ prefix: URL) -> [LibraryItem] {
        let profiles = loadProfiles()
        let profiled = Set(profiles.map(\.primaryAppID))
        func item(_ profile: GameProfile, tested: Bool) -> LibraryItem {
            let id = profile.primaryAppID
            let app = try? appStatus(prefix: prefix, appID: id)
            // Steam records when it started a game; MacWin also records its own Play clicks, for games started directly.
            let played = [app?.manifest?.lastPlayed, UserDefaults.standard.object(forKey: "lastPlayed.\(profile.id)") as? Date].compactMap { $0 }.max()
            return LibraryItem(profile: profile, tested: tested, installed: app?.installed ?? false,
                               cover: artwork(prefix: prefix, appID: id, .cover), hero: artwork(prefix: prefix, appID: id, .hero),
                               installDir: app?.installDir,
                               logo: artwork(prefix: prefix, appID: id, .logo),
                               antiCheat: tested ? nil : app?.installDir.flatMap(antiCheat(in:)),
                               lastPlayed: played)
        }
        let others = installedGames(prefix: prefix).filter { !profiled.contains($0.appID) }
            .map { item(untestedProfile(appID: $0.appID, name: $0.name), tested: false) }
        return (profiles.map { item($0, tested: true) } + others)
            .sorted { ($0.installed ? 0 : 1, $0.profile.name) < ($1.installed ? 0 : 1, $1.profile.name) }
    }

    // MARK: actions

    func setUp(name wrapperName: String? = nil, keepLines: Bool = false) {
        settingUp = true
        setupStep = 0
        if !keepLines { setupLines = [] }
        let name = wrapperName ?? setupName, prefixID = self.prefixID, paths = self.paths
        work {
            let finished = try runSetup(name: name, prefixID: prefixID, paths: paths) { event in
                DispatchQueue.main.async {
                    switch event {
                    case let .step(n, title): self.setupStep = n; self.setupLines.append(title)
                    case let .result(text): self.setupLines[self.setupLines.count - 1] += ": " + tildePaths(text)
                    case let .note(text): self.setupLines.append(tildePaths(text))
                    }
                }
            }
            DispatchQueue.main.async {
                self.setupLines.append(finished.replacingOccurrences(of: "run `macwin launch run <game>`", with: "open the Library and click Play"))
            }
        } done: { _ in self.settingUp = false }
    }

    /// Make sure Windows Steam is open and signed in, then start the game.
    /// `tryRenderer` starts the game with another graphics layer just this once, without saving it.
    func play(_ base: GameProfile, tryRenderer: String? = nil) {
        let game = tryRenderer.map { base.with(renderer: $0) } ?? base
        UserDefaults.standard.set(Date(), forKey: "lastPlayed.\(game.id)")  // for Recently Played
        trying[game.id] = tryRenderer
        failure[game.id] = nil
        graphicsInUse[game.id] = nil
        graphicsChecked.remove(game.id)
        graphicsWarning[game.id] = nil
        busy.insert(game.id)
        launching[game.id] = Date()
        status[game.id] = steam == .signedIn ? nil : "Opening Steam. Sign in there to continue…"
        if steam != .signedIn { bringSteamForward(after: 4) }
        let prefixID = self.prefixID, paths = self.paths
        let otherGameRunning = !running.isEmpty
        work {
            // Steam can keep running after its window process dies. Games then fail to start, or misbehave
            // (its overlay still hooks the mouse). With no game running, restart Steam before playing.
            func stage(_ text: String) { DispatchQueue.main.async { self.status[game.id] = text } }
            stage("Checking the graphics files…")
            let w = try wrapper(prefixID: prefixID, paths: paths)
            let prefix = w.prefix
            if let renderer = game.renderer, !rendererComplete(w.app, renderer) {
                DispatchQueue.main.async { self.status[game.id] = "Getting the graphics files this game needs…" }
                let (_, missing) = try repairRenderersDownloadingIfNeeded(w.app) { line in
                    DispatchQueue.main.async { self.status[game.id] = line }
                }
                if missing.contains(renderer) {
                    throw MacWinError("Couldn't get \(renderer), the graphics layer this game needs. Use Report a Problem in the game's ⋯ menu so we can look.")
                }
            }
            if !otherGameRunning && steamRunning(prefix) && !steamUIRunning() {
                DispatchQueue.main.async { self.status[game.id] = "Steam stopped responding. Restarting it first…" }
                _ = try stopPrefix(prefixID, paths: paths, wait: 2)
            }
            stage(steamSignedIn(prefix) ? "Steam is ready…" : "Starting Steam. Sign in there if it asks…")
            try signIn(prefixID: prefixID, paths: paths, timeout: 600)
            stage("Starting \(game.name)…")
            let result = try launchProfile(game, prefixID: prefixID, paths: paths, say: { _ in })
            if let blocker = result.summary.blockers.first { throw MacWinError(blocker) }
        } done: { ok in
            self.busy.remove(game.id)
            self.launching[game.id] = ok ? Date() : nil  // the 2-minute wait for the game starts now
            if ok { self.status[game.id] = nil }
        }
    }

    /// Close just this game (not Steam): ask politely, then force it after a few seconds.
    func stop(_ game: GameProfile) {
        guard let pids = running[game.id] else { return }
        stopping.insert(game.id)
        busy.insert(game.id)
        status[game.id] = "Closing…"
        work {
            pids.forEach { kill($0, SIGTERM) }
            Thread.sleep(forTimeInterval: 3)
            pids.forEach { kill($0, SIGKILL) }
        } done: { _ in
            self.busy.remove(game.id)
            self.status[game.id] = nil
        }
    }

    func install(_ game: GameProfile) {
        busy.insert(game.id)
        status[game.id] = "Opening Steam…"
        let prefixID = self.prefixID, paths = self.paths
        work {
            try openSteam(prefixID: prefixID, paths: paths, url: "steam://install/\(game.primaryAppID)")
        } done: { ok in
            self.busy.remove(game.id)
            self.status[game.id] = ok ? "Confirm the install in Steam. Play appears here when it's done." : nil
        }
    }

    /// Open Windows Steam, by default at its main window; `steam://open/games` opens the library.
    func openSteamWindow(_ url: String = "steam://open/main") {
        let prefixID = self.prefixID, paths = self.paths
        let gameRunning = !running.isEmpty
        steamNotice = nil
        var restarted = false
        work {
            let prefix = try wrapper(prefixID: prefixID, paths: paths).prefix
            if steamRunning(prefix) && !steamUIRunning() {
                // Steam is running without its window process, so it can't show a window. Restart it.
                if gameRunning { throw MacWinError("Steam's window stopped working. Quit your game, then open Steam again to restart it.") }
                DispatchQueue.main.async { self.steamNotice = "Restarting Steam. Its window opens in about a minute…" }
                _ = try stopPrefix(prefixID, paths: paths, wait: 2)
                restarted = true
            }
            try openSteam(prefixID: prefixID, paths: paths, url: url)
        } done: { ok in
            guard ok else { self.steamNotice = nil; return }
            self.bringSteamForward(after: restarted ? 60 : 1.5)
            if restarted { DispatchQueue.main.asyncAfter(deadline: .now() + 60) { self.steamNotice = nil } }
        }
    }

    /// Wine's windows belong to separate background processes; bring this wrapper's to the front.
    func bringSteamForward(after delay: TimeInterval) {
        guard let app = try? wrapper(prefixID: prefixID, paths: paths).app else { return }
        let wine = (app / "Contents/SharedSupport/wine").path
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            for running in NSWorkspace.shared.runningApplications where running.executableURL?.path.hasPrefix(wine) == true {
                running.activate()
            }
        }
    }

    /// Stop every Wine process (Steam and games) and start Steam again. This clears the stuck state that
    /// sometimes keeps games from starting, for example after a game closed badly.
    func restartWine() {
        let names = library.filter { running[$0.id] != nil }.map(\.profile.name)
        if !names.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Restart Steam?"
            alert.informativeText = "This quits \(names.joined(separator: " and ")). Save your game first."
            alert.addButton(withTitle: "Restart Steam")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        guard wineAction == nil else { return }
        let prefixID = self.prefixID, paths = self.paths
        closingAllGames()
        wineAction = .restarting(names.isEmpty ? "Restarting Steam…" : "Closing \(names.joined(separator: " and ")) and restarting Steam…")
        steamNotice = nil
        launching = [:]
        status = [:]
        work {
            let result = try stopPrefix(prefixID, paths: paths, wait: 2)
            if !result.stubborn.isEmpty { throw MacWinError("Some Wine processes wouldn't quit. Restart your Mac, then try again.") }
            DispatchQueue.main.async { self.wineAction = .restarting("Starting Steam again…") }
            try signIn(prefixID: prefixID, paths: paths, timeout: 300)
        } done: { ok in
            self.wineAction = nil
            self.steamNotice = ok ? "Steam restarted. Ready to play." : nil
            if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if self.steamNotice == "Steam restarted. Ready to play." { self.steamNotice = nil } } }
        }
    }

    func stopEverything() {
        guard wineAction == nil else { return }
        closingAllGames()
        wineAction = .stopping(running.isEmpty ? "Stopping Steam…" : "Closing every game and Steam…")
        let prefixID = self.prefixID, paths = self.paths
        work { _ = try stopPrefix(prefixID, paths: paths) } done: { ok in
            self.wineAction = nil
            self.status = [:]
            guard ok else { return }
            self.steamNotice = "Stopped Steam and every game."
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                if self.steamNotice == "Stopped Steam and every game." { self.steamNotice = nil }
            }
        }
    }

    func useExistingWrapper() {
        let panel = NSOpenPanel()
        panel.message = "Choose a Sikarugir wrapper that has Windows Steam installed."
        panel.directoryURL = wrappersDir
        panel.allowedContentTypes = [.applicationBundle]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard findWindowsSteam(sikarugirPrefixPath(url)) != nil else {
            error = "\(url.lastPathComponent) doesn't have Windows Steam installed. Use Set Up instead."
            return
        }
        do { try attachSikarugirWrapper(prefixID, wrapper: url, paths) } catch { self.error = "\(error)" }
        refresh()
    }

    var installingSikarugir: String?  // progress while MacWin downloads Sikarugir's template and engine
    var installingRosetta = false
    var repairMessage: String?  // what Settings' Repair did, or is doing
    var repairing = false
    var repairSteps: [CheckStep] = []  // Repair's checks, as they run and what each found
    var update: UpdateState = .checking
    var showingUpdate = false

    /// Open a GitHub issue filled in with what helps diagnose a problem (personal details removed).
    /// Suggest a Game: first a word about anti-cheat (the alert), then GitHub's request form.
    var suggestion: Suggestion?
    struct Suggestion: Identifiable {
        var name: String?
        var appID: Int?
        var antiCheat: String?
        var id: String { "\(appID ?? 0)" }
    }

    func suggestGame(_ item: LibraryItem? = nil) {
        suggestion = Suggestion(name: item?.profile.name, appID: item?.profile.primaryAppID, antiCheat: item?.antiCheat)
    }

    func suggestGame(name: String, appID: Int, antiCheat: String?) {
        suggestion = Suggestion(name: name, appID: appID, antiCheat: antiCheat)
    }

    func openGameRequest(_ game: Suggestion) {
        var fields = [("template", "game_request.yml")]
        if let name = game.name, let appID = game.appID {
            fields += [("title", "[Request] \(name)"), ("game", "\(name), https://store.steampowered.com/app/\(appID)/")]
            if let found = game.antiCheat { fields.append(("tried", "MacWin says it uses \(found).")) }
        }
        var url = URLComponents(string: repoURL + "/issues/new")!
        url.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) }
        NSWorkspace.shared.open(url.url!)
    }

    var checkingController = false  // the Controller check sheet is open

    func reportProblem(_ game: GameProfile?) {
        let prefixID = self.prefixID, paths = self.paths, steam = self.steam.label
        DispatchQueue.global().async {
            let url = problemReportURL(game: game, steam: steam, prefixID: prefixID, paths: paths)
            DispatchQueue.main.async { NSWorkspace.shared.open(url) }
        }
    }

    private var checkedGraphics = false
    private var graphicsChecked: Set<String> = []  // games whose current run has been checked
    var graphicsWarning: [String: String] = [:]    // game id → the game isn't using the layer it should

    /// A few seconds after a game appears, see which graphics layer it's really using. If it isn't the one its
    /// settings ask for (most often: D3DMetal didn't load and Wine fell back to its own graphics), say so.
    func checkGraphics(_ id: String) {
        guard let base = library.first(where: { $0.id == id })?.profile else { return }
        let profile = trying[id].map { base.with(renderer: $0) } ?? base
        let paths = self.paths
        DispatchQueue.main.asyncAfter(deadline: .now() + graphicsCheckDelay) {
            guard let pids = self.running[id] else { return }
            DispatchQueue.global().async {
                let inUse = MacWinKit.graphicsInUse(pids: pids)
                guard inUse != .unknown else { return }
                saveGraphicsInUse(inUse, profileID: id, paths: paths)
                DispatchQueue.main.async { self.graphicsInUse[id] = inUse }
                let warning = graphicsProblem(expected: GraphicsInUse(renderer: profile.renderer), used: inUse)
                DispatchQueue.main.async { self.graphicsWarning[id] = warning }
            }
        }
    }

    /// Once per launch: if the wrapper's graphics layers (D3DMetal, DXMT, DXVK) are missing or only empty
    /// placeholders, get them in the background, downloading Sikarugir's tested files when needed.
    func ensureGraphicsIfNeeded() {
        guard !checkedGraphics, steamReady, !repairing else { return }
        checkedGraphics = true
        let prefixID = self.prefixID, paths = self.paths
        DispatchQueue.global().async {
            guard let app = try? wrapper(prefixID: prefixID, paths: paths).app,
                  neededRenderers.contains(where: { !rendererComplete(app, $0) }) else { return }
            DispatchQueue.main.async { self.repairing = true; self.steamNotice = "Getting graphics files…" }
            let result = try? repairRenderersDownloadingIfNeeded(app) { line in
                DispatchQueue.main.async { self.steamNotice = line }
            }
            DispatchQueue.main.async {
                self.repairing = false
                let ok = result?.stillMissing.isEmpty == true
                self.steamNotice = ok ? "Graphics files ready." : "Couldn't get all graphics files. Settings → Repair to try again."
                self.repairMessage = ok ? "Restored automatically when MacWin opened." : nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                    if self.steamNotice == "Graphics files ready." { self.steamNotice = nil }
                }
            }
        }
    }

    private var triedEarlySteam = false

    /// With Settings → Start Steam when MacWin opens, start Windows Steam in the background once, so the
    /// first Play doesn't wait for it. Nothing happens if Steam is already running or isn't set up.
    func startSteamEarlyIfWanted() {
        guard !triedEarlySteam, UserDefaults.standard.bool(forKey: startSteamEarlyKey), steamReady else { return }
        triedEarlySteam = true
        guard steam == .closed else { return }
        let prefixID = self.prefixID, paths = self.paths
        steamNotice = "Starting Steam in the background…"
        work {
            let w = try wrapper(prefixID: prefixID, paths: paths)
            _ = try spawnDetached([wineBinary(w.app).path, w.steamExe.path, "-silent"],
                                  env: steamEnv(w.app, prefix: w.prefix).dictionary, cwd: w.prefix, log: paths.logs / "steam-open.log")
        } done: { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
                if self.steamNotice == "Starting Steam in the background…" { self.steamNotice = nil }
            }
        }
    }

    func checkForUpdates() {
        update = .checking
        showingUpdate = true
        DispatchQueue.global().async {
            let state: UpdateState
            do {
                let release = try latestAppRelease()
                state = isNewer(release.version, than: MacWinKit.version) ? .available(release) : .upToDate
            } catch { state = .failed("\(error)") }
            DispatchQueue.main.async { self.update = state }
        }
    }

    /// Download the release, check it, swap it in for this copy of MacWin, and start the new one.
    func installUpdate(_ release: AppRelease) {
        update = .installing("Downloading MacWin \(release.version)…")
        let current = Bundle.main.bundleURL
        DispatchQueue.global().async {
            do {
                let app = try downloadUpdate(release) { written in
                    DispatchQueue.main.async { self.update = .installing("Downloading… \(written / 1_000) of \(release.size / 1_000) KB") }
                }
                DispatchQueue.main.async { self.update = .installing("Installing…") }
                try MacWinKit.installUpdate(app, replacing: current)
                // Open the new copy once this one has quit.
                let pid = ProcessInfo.processInfo.processIdentifier
                _ = try spawnDetached(["/bin/sh", "-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", current.path],
                                      env: [:], cwd: URL(fileURLWithPath: "/"), log: URL(fileURLWithPath: "/dev/null"))
                // macOS won't quit while a sheet is open, so close it first; exit if quitting is still refused.
                DispatchQueue.main.async {
                    self.showingUpdate = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { exit(0) }
                }
            } catch {
                DispatchQueue.main.async { self.update = .failed("\(error)") }
            }
        }
    }

    /// Restore any graphics layer (D3DMetal, DXMT, DXVK) missing from the wrapper.
    /// One click that checks the whole chain and fixes what's wrong, right here: Rosetta, Sikarugir's files,
    /// Windows Steam, its graphics layers, the Wine engine's version, and a Steam that stopped responding.
    /// Each check shows in Settings as it runs, with what it found. It only points elsewhere if something
    /// truly can't be fixed (for example, no internet).
    func repairWrapper() {
        repairing = true
        repairMessage = nil
        repairSteps = CheckStep.make(RepairCheck.self)
        let prefixID = self.prefixID, paths = self.paths, gameRunning = !running.isEmpty, ready = steamReady
        DispatchQueue.global().async {
            var current = RepairCheck.rosetta
            func set(_ check: RepairCheck, _ state: CheckStep.State, _ detail: String) {
                let index = check.rawValue
                DispatchQueue.main.async {
                    guard index < self.repairSteps.count else { return }
                    self.repairSteps[index].state = state
                    self.repairSteps[index].detail = detail
                }
            }
            /// Start a check. The short pause lets each line be read; the checks themselves are real.
            func begin(_ check: RepairCheck, _ detail: String) { current = check; set(check, .checking, detail); Thread.sleep(forTimeInterval: 0.35) }
            func say(_ line: String) { set(current, .checking, line) }
            let names = ["d3dmetal": "D3DMetal", "dxmt": "DXMT", "dxvk": "DXVK"]
            func list(_ ids: [String]) -> String { ids.map { names[$0] ?? $0 }.joined(separator: ", ") }
            var fixed: [String] = []
            var message: String
            var mismatch: String?
            do {
                begin(.rosetta, "Checking Rosetta, which runs Windows Steam's Intel code…")
                if rosettaInstalled() == false {
                    say("Installing Rosetta. macOS asks for your password…")
                    try MacWinKit.installRosetta()
                    fixed.append("installed Rosetta")
                    set(.rosetta, .fixed, "Installed")
                } else { set(.rosetta, .ok, "Installed") }

                begin(.sikarugirFiles, "Checking Sikarugir's template and Wine engine downloads…")
                let missingFiles = missingSikarugirFiles()
                if !missingFiles.isEmpty {
                    try downloadSikarugirFiles(say: say)
                    fixed.append("downloaded Sikarugir's files")
                    set(.sikarugirFiles, .fixed, "Downloaded the tested template and engine")
                } else if let found = try? findSikarugirFiles() {
                    set(.sikarugirFiles, .ok, "\(found.template.deletingPathExtension().lastPathComponent) and \(found.engine.lastPathComponent.replacingOccurrences(of: ".tar.xz", with: "")) are there")
                } else { set(.sikarugirFiles, .ok, "Template and engine are there") }

                begin(.windowsSteam, "Checking the Windows Steam wrapper…")
                guard ready else {
                    set(.windowsSteam, .problem, "Not set up yet. Opening Setup to finish it.")
                    // No working Windows Steam yet: finish setup, which also checks the graphics layers.
                    DispatchQueue.main.async {
                        self.repairing = false
                        self.repairMessage = "Windows Steam wasn't set up, so Repair is finishing setup."
                        self.page = .setup
                        self.setUp()
                    }
                    return
                }
                let w = try wrapper(prefixID: prefixID, paths: paths)
                set(.windowsSteam, .ok, "\(w.app.lastPathComponent), with Steam installed")

                begin(.wineEngine, "Checking the Wine engine's files and starting it…")
                let engine = checkEngine(w.app)
                if let problem = engine.problem {
                    guard !gameRunning else {
                        throw MacWinError("The Wine engine is broken (\(problem)). Close your game, then click Repair again to replace it.")
                    }
                    say("Broken: \(problem). Replacing it with the tested engine…")
                    _ = try stopPrefix(prefixID, paths: paths, wait: 2)
                    let archive = try testedEngineArchive(say: say)
                    try replaceEngine(w.app, archive: archive, say: say)
                    if let still = checkEngine(w.app).problem { throw MacWinError("The new Wine engine doesn't start either: \(still)") }
                    fixed.append("replaced the broken Wine engine")
                    set(.wineEngine, .fixed, "Was broken (\(problem)). Replaced with the tested engine; Steam and your games stayed.")
                } else {
                    let version = wrapperVersions(w.app).engine.map(shortEngine) ?? "unknown version"
                    let tested = version == shortEngine(testedEngineVersion)
                    set(.wineEngine, tested ? .ok : .problem, "Starts (\(engine.version ?? "wine")). Version \(version)"
                        + (tested ? ", the tested one" : ", not the tested \(shortEngine(testedEngineVersion))"))
                }

                begin(.graphicsLayers, "Checking D3DMetal, DXMT and DXVK…")
                let (repaired, missing) = try repairRenderersDownloadingIfNeeded(w.app, say: say)
                let layers = neededRenderers.map { (names[$0] ?? $0) + (rendererComplete(w.app, $0) ? " ok" : " missing") }.joined(separator: ", ")
                // Old fixes that put another layer's files in a game's folder override these, so undo them.
                let undone = loadProfiles().flatMap { profile in
                    undoRetiredFixes(profile, prefixID: prefixID, paths: paths).map { "\(profile.name): \($0)" }
                }
                if !undone.isEmpty { fixed.append("undid \(undone.count) old fix\(undone.count == 1 ? "" : "es") that overrode the graphics layers") }
                let undoneText = undone.isEmpty ? "" : " Undid: " + undone.joined(separator: "; ") + "."
                if !missing.isEmpty { set(.graphicsLayers, .problem, layers + undoneText) }
                else if !repaired.isEmpty { fixed.append("restored \(list(repaired))"); set(.graphicsLayers, .fixed, "Restored \(list(repaired)). " + layers + undoneText) }
                else { set(.graphicsLayers, undone.isEmpty ? .ok : .fixed, layers + undoneText) }

                begin(.testedVersions, "Comparing the template, Wine engine and D3DMetal with the tested versions…")
                let versions = wrapperVersions(w.app)
                mismatch = versions.difference
                if let mismatch { set(.testedVersions, .problem, mismatch) }
                else { set(.testedVersions, .ok, "Template \(testedTemplateVersion), Wine \(shortEngine(testedEngineVersion)), D3DMetal \(testedD3DMetalVersion): the tested set") }

                begin(.steamResponding, "Checking that Steam is responding…")
                if !gameRunning && steamRunning(w.prefix) && !steamUIRunning() {
                    say("Steam stopped responding. Restarting it…")
                    _ = try stopPrefix(prefixID, paths: paths, wait: 2)
                    fixed.append("restarted Steam, which had stopped responding")
                    set(.steamResponding, .fixed, "Restarted Steam, which had stopped responding")
                } else if steamRunning(w.prefix) { set(.steamResponding, .ok, "Running and responding") }
                else { set(.steamResponding, .ok, "Not running. It opens when you play.") }

                if !missing.isEmpty {
                    message = "Couldn't restore \(list(missing)), even after downloading it. Please use Report a Problem below so we can look."
                } else if let mismatch {
                    message = "Your Windows Steam isn't on the tested versions (\(mismatch)). Fresh Setup rebuilds it and keeps your games."
                } else if fixed.isEmpty {
                    message = "All \(RepairCheck.allCases.count) checks passed. Nothing needed fixing."
                } else {
                    let summary = fixed.joined(separator: ", ")
                    message = "Fixed: " + summary.prefix(1).uppercased() + summary.dropFirst() + "."
                }
            } catch {
                set(current, .problem, "\(error)")
                message = "Repair stopped: \(error) Click Repair to try again."
            }
            DispatchQueue.main.async {
                self.repairing = false
                self.repairMessage = message
                self.checkRosetta()
                self.refresh()
                // An untested Wine engine or template can stop graphics working even with every file in place.
                if let mismatch {
                    let alert = NSAlert()
                    alert.messageText = "Rebuild with the tested versions?"
                    alert.informativeText = "Your Windows Steam uses \(mismatch). Games are tested with the other versions. "
                        + "Repair can rebuild the wrapper, Wine engine and graphics layers (about 250 MB to download). "
                        + "Your Windows Steam install, sign-in and games are kept."
                    alert.addButton(withTitle: "Rebuild")
                    alert.addButton(withTitle: "Not Now")
                    if alert.runModal() == .alertFirstButtonReturn { self.freshSetup(confirm: false, keepSteam: true) }
                }
            }
        }
    }

    /// Games MacWin is about to close (Stop Everything, Restart Steam, Fresh Setup, Uninstall) aren't failures.
    private func closingAllGames() { stopping.formUnion(running.keys) }

    /// A game that closes within 45 seconds of appearing usually failed while starting, though someone may also
    /// have quit it, so the message only states what happened. Wait a few seconds before deciding, since some
    /// games restart themselves once.
    private func noticeExits(_ running: [String: [Int32]]) {
        let now = Date()
        for id in running.keys {
            if runningSince[id] == nil { runningSince[id] = now }
            goneSince[id] = nil
        }
        for (id, started) in runningSince where running[id] == nil {
            guard let gone = goneSince[id] else { goneSince[id] = now; continue }
            guard now.timeIntervalSince(gone) >= 5 else { continue }
            runningSince[id] = nil
            goneSince[id] = nil
            graphicsInUse[id] = nil
            if stopping.remove(id) != nil { trying[id] = nil; continue }
            let lasted = Int(gone.timeIntervalSince(started))
            if lasted < 45, let item = library.first(where: { $0.id == id }) {
                let layer = GraphicsInUse(renderer: trying[id] ?? item.profile.renderer).rawValue
                failure[id] = "\(item.profile.name) closed \(max(lasted, 1)) seconds after starting, using \(layer)."
            }
            trying[id] = nil
        }
    }

    /// The graphics layer to suggest trying when a game fails with its own.
    func alternativeRenderer(_ profile: GameProfile) -> String { (trying[profile.id] ?? profile.renderer) == "d3dmetal" ? "dxmt" : "d3dmetal" }

    /// Keep the graphics layer that was tried just this once, in Game Settings.
    func keepTriedRenderer(_ item: LibraryItem) {
        guard let renderer = trying[item.id] else { return }
        var draft = item.tested ? ProfileDraft(item.profile)
            : ProfileDraft(appID: item.profile.primaryAppID, name: item.profile.name, programs: programs(for: item.profile))
        draft.renderer = renderer
        do { try saveSettings(draft, play: false); trying[item.id] = nil } catch { self.error = "\(error)" }
    }

    /// Diagnose: check a game's settings, files and Wine, start it, and watch which graphics layer it uses and
    /// whether it stays open. Ends with a plain verdict and a summary to paste into Discord.
    func diagnose(_ item: LibraryItem) {
        diagnosisTask?.cancel()  // one Diagnose at a time: a new one replaces the old
        diagnosing = item
        diagnosisVerdict = nil
        diagnosisText = ""
        diagnosisSteps = CheckStep.make(DiagnoseCheck.self)
        let game = item.profile, id = item.id, prefixID = self.prefixID, paths = self.paths
        diagnosisTask = Task { @MainActor in
            var lines: [DiagnosisLine] = []
            var verdict: String?
            // Cancelled (the sheet closed, or another Diagnose started): the next step never begins, and work
            // already under way when it happened shows nothing, since a new Diagnose may own the checklist by then.
            func begin(_ check: DiagnoseCheck, _ detail: String) async throws {
                try Task.checkCancellation()
                let i = check.rawValue
                diagnosisSteps[i].state = .checking
                diagnosisSteps[i].detail = detail
                try? await Task.sleep(for: .milliseconds(300))
            }
            func done(_ check: DiagnoseCheck, _ ok: Bool?, _ detail: String, fix: String? = nil) {
                guard !Task.isCancelled else { return }
                let i = check.rawValue
                diagnosisSteps[i].state = ok == true ? .ok : ok == false ? .problem : .info
                diagnosisSteps[i].detail = detail
                lines.append(DiagnosisLine(ok: ok, title: diagnosisSteps[i].title, detail: detail))
                if ok == false, verdict == nil { verdict = fix }
            }
            func background<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T { await Task.detached { body() }.value }
            func finish(_ setup: String) {
                guard !Task.isCancelled else { return }
                for i in diagnosisSteps.indices where diagnosisSteps[i].state == .waiting { diagnosisSteps[i].state = .info; diagnosisSteps[i].detail = "Skipped" }
                let text = verdict ?? "Everything checked out: the right graphics layer loaded and the game stayed open. If something still goes wrong in game, copy this and share it."
                diagnosisVerdict = text
                diagnosisText = MacWinKit.diagnosisText(game: game.name, lines: lines, verdict: text, setup: setup)
            }

            do {
                try await begin(.settings, "Reading this game's settings…")
                guard let w = await background({ try? wrapper(prefixID: prefixID, paths: paths) }) else {
                    done(.settings, false, "Windows Steam isn't set up.", fix: "Finish Setup first.")
                    return finish("no wrapper")
                }
                let setup = await background { wrapperDescription(w.app) }
                let program = game.defaultExecutable.flatMap { rel in item.installDir.map { $0 / rel } }
                let expected = GraphicsInUse(renderer: game.renderer)
                let settings = "\(expected.rawValue), " + (game.defaultExecutable.map { "starts \($0)" } ?? "starts through Steam")
                    + (hasOwnSettings(id) ? " (your own Game Settings)" : " (MacWin's settings)")
                if let program, !program.exists {
                    done(.settings, false, settings + ". Its program is missing.",
                         fix: "The game's program isn't where its settings say. Pick it again in Game Settings, or verify the game's files in Steam.")
                } else { done(.settings, true, settings) }

                try await begin(.graphicsFiles, "Checking the graphics layer's files…")
                if let renderer = game.renderer {
                    let ok = await background { () -> Bool in
                        rendererComplete(w.app, renderer)
                            || (try? repairRenderersDownloadingIfNeeded(w.app, say: { _ in }))?.stillMissing.contains(renderer) == false
                    }
                    done(.graphicsFiles, ok, ok ? "\(expected.rawValue)'s files are all there" : "\(expected.rawValue)'s files are missing, even after downloading",
                         fix: "\(expected.rawValue) is missing from your wrapper. Run Repair in Settings; if it can't restore it, Fresh Setup.")
                } else { done(.graphicsFiles, nil, "Uses Wine's own graphics, nothing to check") }

                try await begin(.gameFolder, "Looking for graphics files next to the game…")
                let undone = await background { undoRetiredFixes(game, prefixID: prefixID, paths: paths) }
                let stray = program.map(appLocalGraphicsDLLs) ?? []
                if !stray.isEmpty {
                    done(.gameFolder, false, stray.joined(separator: ", ") + " next to the game load instead of \(expected.rawValue)",
                         fix: "\(stray.joined(separator: ", ")) in the game's folder override \(expected.rawValue). They usually come from a mod or an old fix: "
                            + "move them out of the folder (⋯ → Show Game Folder), or verify the game's files in Steam.")
                } else {
                    done(.gameFolder, true, undone.isEmpty ? "No stray graphics files" : "Undid an old fix that overrode the graphics: " + undone.joined(separator: "; "))
                }

                try await begin(.wineEngine, "Starting Wine to check the engine…")
                let engine = await background { checkEngine(w.app).problem }
                let versions = await background { wrapperVersions(w.app) }
                if let engine {
                    done(.wineEngine, false, engine, fix: "Wine itself is broken. Run Repair in Settings; it replaces the engine and keeps your games.")
                } else if let difference = versions.difference {
                    done(.wineEngine, false, "Works, but not the tested set: \(difference)",
                         fix: "Your Windows Steam isn't on the versions games are tested with. Run Repair and choose Rebuild; it keeps your games.")
                } else { done(.wineEngine, true, "Wine \(shortEngine(testedEngineVersion)) starts; tested versions") }

                try await begin(.start, running[id] != nil ? "Already running" : "Starting the game. It opens in its own window…")
                try Task.checkCancellation()
                if running[id] == nil {
                    play(game)
                    let start = Date()
                    while running[id] == nil && Date().timeIntervalSince(start) < 150 && !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        if launching[id] == nil && !busy.contains(id) && running[id] == nil && Date().timeIntervalSince(start) > 5 { break }
                    }
                }
                try Task.checkCancellation()
                guard let appeared = runningSince[id] ?? (running[id] != nil ? Date() : nil) else {
                    let errors = await background { logErrors(latestLogPath(id, paths)) }
                    done(.start, false, "The game didn't start" + (errors.isEmpty ? "" : ". Wine said: " + errors.joined(separator: " | ")),
                         fix: "The game never opened. Try Restart Steam, then Play. If it still doesn't open, share this diagnosis.")
                    return finish(setup)
                }
                done(.start, true, "Started")

                try await begin(.graphicsInUse, "Waiting a few seconds, then checking which graphics layer it loaded…")
                while Date().timeIntervalSince(appeared) < graphicsCheckDelay, running[id] != nil, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
                try Task.checkCancellation()
                if let pids = running[id] {
                    let inUse = await background { MacWinKit.graphicsInUse(pids: pids) }
                    saveGraphicsInUse(inUse, profileID: id, paths: paths)
                    graphicsInUse[id] = inUse
                    if let problem = graphicsProblem(expected: expected, used: inUse) {
                        done(.graphicsInUse, false, "\(inUse.rawValue), not \(expected.rawValue)", fix: problem)
                    } else {
                        done(.graphicsInUse, inUse == .unknown ? nil : true, inUse == .unknown ? "Couldn't tell" : inUse.rawValue)
                    }
                } else { done(.graphicsInUse, nil, "The game closed before it could be checked") }

                try await begin(.staysOpen, "Watching for 20 seconds…")
                while Date().timeIntervalSince(appeared) < 32, running[id] != nil, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
                try Task.checkCancellation()
                if running[id] != nil {
                    done(.staysOpen, true, "Still running after 30 seconds")
                } else {
                    let errors = await background { logErrors(latestLogPath(id, paths)) }
                    done(.staysOpen, false, "Closed after about \(Int(Date().timeIntervalSince(appeared))) seconds" + (errors.isEmpty ? "" : ". Wine said: " + errors.joined(separator: " | ")),
                         fix: "The game closed while starting. Try Restart Steam, then Play; then try \(GraphicsInUse(renderer: alternativeRenderer(game)).rawValue) from the message on the game's page. Share this diagnosis if neither works.")
                }
                finish(setup)
            } catch {}  // only cancellation is thrown
        }
    }

    /// Closing the Diagnose sheet stops it: a game it hasn't started yet isn't started. One already running stays open.
    func stopDiagnosis() {
        diagnosisTask?.cancel()
        diagnosisTask = nil
        diagnosing = nil
    }

    /// Fresh Setup: rebuild the wrapper, Wine engine and graphics layers from Sikarugir's tested files.
    /// The Windows Steam install (sign-in and games) is kept unless the person chooses to reinstall it.
    func freshSetup(confirm: Bool = true, keepSteam fixedChoice: Bool? = nil) {
        guard !repairing, !settingUp else { return }  // never two jobs rebuilding the same wrapper at once
        var keepSteam = fixedChoice ?? true
        if confirm {
            let alert = NSAlert()
            alert.messageText = "Start a fresh setup?"
            alert.informativeText = """
            MacWin rebuilds Windows Steam's wrapper, Wine engine and graphics layers with the tested versions, \
            downloading Sikarugir's files again (about 250 MB). The old ones go to the Trash.

            Your Windows Steam install, sign-in and games are kept, unless you choose to reinstall Steam too.
            """
            alert.addButton(withTitle: "Fresh Setup")
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Also Reinstall Steam")
            switch alert.runModal() {
            case .alertFirstButtonReturn: keepSteam = true
            case .alertThirdButtonReturn: keepSteam = false
            default: return
            }
        }
        let prefixID = self.prefixID, paths = self.paths
        closingAllGames()
        page = .setup
        settingUp = true
        setupLines = ["Fresh setup" + (keepSteam ? ", keeping your Windows Steam and games" : ", reinstalling Steam")]
        func say(_ line: String) { DispatchQueue.main.async { self.setupLines.append(tildePaths(line)) } }
        DispatchQueue.global().async {
            var downloaded = false
            do {
                // Download first: if it fails, the old wrapper and files are still in place and still work.
                var lastProgress = Date.distantPast
                let fresh = try downloadFreshTestedFiles { line in
                    // The download reports often; show a line about every two seconds.
                    if Date().timeIntervalSince(lastProgress) < 2 { return }
                    lastProgress = Date()
                    say(line)
                }
                downloaded = true
                let name = try prepareFreshSetup(prefixID: prefixID, paths: paths, keepSteam: keepSteam, replacement: fresh, say: say)
                DispatchQueue.main.async { self.refresh(); self.setUp(name: name, keepLines: true) }
            } catch {
                DispatchQueue.main.async {
                    self.settingUp = false
                    self.setupLines.append("Fresh setup stopped: \(error) " + (downloaded
                        ? "Your Windows Steam install is kept; click Set Up to continue."
                        : "Nothing was changed: your wrapper, Steam and games are as they were."))
                    self.refresh()
                }
            }
        }
    }

    /// Uninstall: remove everything MacWin added, including the app. Steam games are kept unless the person
    /// chooses to delete them too. Everything goes to the Trash.
    func uninstall() {
        guard !repairing, !settingUp else { return }  // wait for Repair or Setup to finish first
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Uninstall MacWin?"
        var keepGames = true
        var removeCustomWrapper = false
        if let custom = customWrapper(prefixID: prefixID, paths: paths) {
            // Not MacWin's to remove unless they say so: they made or attached it, and may use it for more than MacWin.
            alert.informativeText = """
            This removes your Game Settings, logs, preferences and MacWin itself. Everything goes to the Trash.

            Your Windows Steam wrapper, \(custom.lastPathComponent), wasn't made by MacWin, so it stays as it is, \
            with Steam, your sign-in and your games, unless you choose to remove it too. Sikarugir's files stay.
            """
            alert.addButton(withTitle: "Uninstall")
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Also Remove \(custom.lastPathComponent)…")
            switch alert.runModal() {
            case .alertFirstButtonReturn: break
            case .alertThirdButtonReturn:
                let wrapperAlert = NSAlert()
                wrapperAlert.alertStyle = .critical
                wrapperAlert.messageText = "Also remove \(custom.lastPathComponent)?"
                wrapperAlert.informativeText = """
                It holds Windows Steam, your sign-in and your games, and anything else you installed in it. \
                It goes to the Trash with MacWin's files.

                Keep your Steam games and they move to "MacWin Steam Games" in your home folder first, with your saves and workshop items.
                """
                wrapperAlert.addButton(withTitle: "Remove, Keep My Games")
                wrapperAlert.addButton(withTitle: "Cancel")
                wrapperAlert.addButton(withTitle: "Remove Everything")
                switch wrapperAlert.runModal() {
                case .alertFirstButtonReturn: keepGames = true
                case .alertThirdButtonReturn: keepGames = false
                default: return
                }
                removeCustomWrapper = true
            default: return
            }
        } else {
            alert.informativeText = """
            This removes Windows Steam's wrapper (Wine, its graphics layers and Steam), the Sikarugir files MacWin \
            downloaded, your Game Settings, logs, preferences and MacWin itself. Everything goes to the Trash.

            Keep your Steam games and they move to "MacWin Steam Games" in your home folder, with your saves and \
            workshop items; setting MacWin up again puts them all back, so you don't download them twice.
            """
            alert.addButton(withTitle: "Uninstall, Keep My Games")
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Uninstall and Delete Games")
            switch alert.runModal() {
            case .alertFirstButtonReturn: keepGames = true
            case .alertThirdButtonReturn: keepGames = false
            default: return
            }
        }
        let prefixID = self.prefixID, paths = self.paths, app = Bundle.main.bundleURL
        closingAllGames()
        steamNotice = "Uninstalling…"
        DispatchQueue.global().async {
            do {
                let result = try uninstallMacWin(prefixID: prefixID, paths: paths, keepGames: keepGames,
                                                 removeCustomWrapper: removeCustomWrapper, say: { line in
                    DispatchQueue.main.async { self.steamNotice = line }
                })
                if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
                try? moveToTrash(app)
                DispatchQueue.main.async {
                    let done = NSAlert()
                    done.messageText = "MacWin is uninstalled"
                    done.informativeText = (result.leftWrapper.map { "Your Windows Steam wrapper stays at \(tildePaths($0.path)). " } ?? "")
                        + (result.keptGames.map { "Your Steam games and saves are in \(tildePaths($0.path)). " } ?? "")
                        + "Everything else is in the Trash until you empty it."
                    done.runModal()
                    NSApp.terminate(nil)
                }
            } catch {
                DispatchQueue.main.async { self.steamNotice = nil; self.error = "Uninstall stopped: \(error)" }
            }
        }
    }

    func checkRosetta() {
        DispatchQueue.global().async {
            let installed = rosettaInstalled()
            DispatchQueue.main.async {
                self.rosetta = installed == false
                    ? .needed("Apple's translator that Windows programs need. macOS asks for your password to install it.")
                    : .ok("Installed")
            }
        }
    }

    func setUpRosetta() {
        installingRosetta = true
        work { try MacWinKit.installRosetta() } done: { _ in
            self.installingRosetta = false
            self.checkRosetta()
        }
    }

    /// Download Sikarugir's template and Wine engine (the tested versions) from its official GitHub.
    func installSikarugir() {
        installingSikarugir = "Starting the download…"
        work {
            try downloadSikarugirFiles(say: { line in DispatchQueue.main.async { self.installingSikarugir = line } })
        } done: { _ in self.installingSikarugir = nil }
    }

    /// The one Set Up button: Rosetta if it's missing, then the engine if it's missing, then Windows Steam.
    /// Each part shows its progress on its own step; a part that fails stops the rest.
    func setUpEverything() {
        let needsRosetta = rosetta != .ok("Installed"), needsEngine = !sikarugir.isOK
        installingRosetta = needsRosetta
        if needsEngine { installingSikarugir = "Waiting for Rosetta…" }
        work {
            if needsRosetta { try MacWinKit.installRosetta() }
            DispatchQueue.main.async { self.installingRosetta = false; self.checkRosetta() }
            if needsEngine {
                try downloadSikarugirFiles(say: { line in DispatchQueue.main.async { self.installingSikarugir = line } })
            }
        } done: { ok in
            self.installingRosetta = false
            self.installingSikarugir = nil
            if ok { self.setUp() }
        }
    }

    func showGameFolder(_ game: GameProfile) {
        guard let prefix = try? prefixStatus(prefixID, paths).path,
              let dir = try? appStatus(prefix: prefix, appID: game.primaryAppID).installDir else { return }
        NSWorkspace.shared.activateFileViewerSelecting([dir])
    }

    func open(_ link: String) { NSWorkspace.shared.open(URL(string: link)!) }

    /// The programs in a game's folder, best guess first.
    func programs(for game: GameProfile) -> [String] {
        guard let prefix = try? prefixStatus(prefixID, paths).path,
              let dir = try? appStatus(prefix: prefix, appID: game.primaryAppID).installDir else { return [] }
        return findPrograms(in: dir)
    }

    func hasOwnSettings(_ id: String) -> Bool { (userProfileDir(paths) / "\(id).json").exists }

    /// Save Game Settings as a profile in your profiles folder, and optionally start the game.
    func saveSettings(_ draft: ProfileDraft, play: Bool) throws {
        let url = try draft.save(to: userProfileDir(paths))
        let profile = try loadProfileFile(url)
        selection = profile.id
        refresh()
        if play { self.play(profile) }
    }

    func resetSettings(_ id: String) {
        try? FileManager.default.removeItem(at: userProfileDir(paths) / "\(id).json")
        refresh()
    }

    func openProfilesFolder() {
        let dir = userProfileDir(paths)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func showLogs() {
        try? FileManager.default.createDirectory(at: paths.logs, withIntermediateDirectories: true)
        NSWorkspace.shared.open(paths.logs)
    }

    /// Run `body` off the main thread; show its error, then call `done` on the main thread.
    private func work(_ body: @escaping () throws -> Void, done: @escaping (Bool) -> Void) {
        DispatchQueue.global().async {
            var failure: String?
            do { try body() } catch { failure = "\(error)" }
            DispatchQueue.main.async {
                if let failure { self.error = failure }
                done(failure == nil)
                self.refresh()
            }
        }
    }
}

/// Show the home folder as ~, so the setup log doesn't spell out the user's account name.
func tildePaths(_ text: String) -> String { text.replacingOccurrences(of: NSHomeDirectory(), with: "~") }

func wrapper(prefixID: String, paths: AppPaths) throws -> (prefix: URL, steamExe: URL, app: URL) {
    let prefix = try prefixStatus(prefixID, paths)
    guard let steamExe = prefix.steamExe, let app = try readPrefixRecord(prefixPath(prefixID, paths))?.wrapperPath else {
        throw MacWinError("Windows Steam isn't set up yet. Open Setup and click Set Up.")
    }
    return (prefix.path, steamExe, app)
}

func steamEnv(_ app: URL, prefix: URL) -> Env {
    var env = wineEnv(app)
    env["WINEPREFIX"] = prefix.path
    return env
}

/// Start the wrapper's Windows Steam, or hand a steam:// link to the running one.
func openSteam(prefixID: String, paths: AppPaths, url: String?) throws {
    let w = try wrapper(prefixID: prefixID, paths: paths)
    let argv = [wineBinary(w.app).path, w.steamExe.path] + (url.map { [$0] } ?? [])
    _ = try spawnDetached(argv, env: steamEnv(w.app, prefix: w.prefix).dictionary, cwd: w.prefix, log: paths.logs / "steam-open.log")
}

/// Open Windows Steam if needed and wait until it's signed in.
func signIn(prefixID: String, paths: AppPaths, timeout: TimeInterval) throws {
    let w = try wrapper(prefixID: prefixID, paths: paths)
    if steamSignedIn(w.prefix) { return }
    if let blocker = ensureSteamSignedIn(prefix: w.prefix, wine: wineBinary(w.app).path, steamExe: w.steamExe,
                                         launchEnv: steamEnv(w.app, prefix: w.prefix), log: paths.logs / "steam-open.log",
                                         timeout: timeout, say: { _ in }) {
        throw MacWinError(blocker.replacingOccurrences(of: "then launch again", with: "then click Play again"))
    }
}

/// Stop Everything or Restart Steam while it runs, with what to show people.
enum WineAction: Equatable {
    case stopping(String), restarting(String)
    var message: String { switch self { case let .stopping(m), let .restarting(m): return m } }
}

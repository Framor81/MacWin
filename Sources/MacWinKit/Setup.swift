import Darwin
import Foundation

// `macwin setup`: build a Sikarugir wrapper with Windows Steam, ready to sign in.
// Every step checks whether it is already done, so setup can be rerun after a failure.

public let steamInstallerURL = URL(string: "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe")!
let steamProgram = "/Program Files (x86)/Steam/steam.exe"
// Sikarugir rewrites CFBundleIdentifier on first run, so a file marks wrappers setup made.
let marker = "Contents/macwin-setup"
public let sikarugirFiles = FileManager.default.homeDirectoryForCurrentUser / "Library/Application Support/Sikarugir"
public let wrappersDir = FileManager.default.homeDirectoryForCurrentUser / "Applications/Sikarugir"
let openCreator = "Run `macwin sikarugir install` (or click Download on the app's Setup page) to get them, "
    + "then run `macwin setup` again."

public enum SetupEvent: Equatable {
    case step(Int, String)  // a step starts
    case result(String)     // how the step ended
    case note(String)       // anything else worth showing
}

func versionKey(_ name: String) -> [Int] {
    let regex = try! NSRegularExpression(pattern: "\\d+")
    let ns = name as NSString
    return regex.matches(in: name, range: NSRange(location: 0, length: ns.length)).map { Int(ns.substring(with: $0.range)) ?? 0 }
}

func newest(_ urls: [URL]) -> URL? {
    urls.reduce(nil) { best, url in
        guard let best else { return url }
        return versionKey(url.lastPathComponent).lexicographicallyPrecedes(versionKey(best.lastPathComponent)) ||
            versionKey(url.lastPathComponent) == versionKey(best.lastPathComponent) ? best : url
    }
}

func quarantined(_ url: URL) -> Bool { getxattr(url.path, "com.apple.quarantine", nil, 0, 0, 0) >= 0 }

func children(_ dir: URL, where match: (String) -> Bool) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter(match).sorted().map { dir / $0 }
}

/// The graphics layers MacWin's profiles use. Templates older than Sikarugir's 1.0.3 have no D3DMetal.
public let neededRenderers = ["d3dmetal", "dxmt", "dxvk"]

func hasRenderers(_ template: URL) -> Bool {
    neededRenderers.allSatisfy { rendererComplete(template, $0) }
}

/// The template and engine to build from: the versions every game was tested with when they're here,
/// otherwise the newest. A template without the graphics layers above doesn't count.
public func findSikarugirFiles(_ root: URL = sikarugirFiles) throws -> (template: URL, engine: URL) {
    let templates = children(root / "Template") { $0.hasPrefix("Template-") && $0.hasSuffix(".app") }.filter(hasRenderers)
    let engines = children(root / "Engines") { $0.hasSuffix(".tar.xz") }
    let template = templates.first { $0.lastPathComponent == testedTemplate.name + ".app" } ?? newest(templates)
    let engine = engines.first { $0.lastPathComponent == testedEngine.url.lastPathComponent } ?? newest(engines)
    guard let template, let engine else {
        throw MacWinError("Sikarugir's template or Wine engine is missing from \(root.path), or the template is too old "
            + "to include D3DMetal. \(openCreator)")
    }
    for url in [template, engine] where quarantined(url) {
        throw MacWinError("\(url.path) is quarantined by macOS. Open it with Sikarugir Creator first; MacWin won't remove quarantine.")
    }
    return (template, engine)
}

func updatePlist(_ app: URL, _ values: [String: Any]) throws {
    var settings = readPlist(app) ?? [:]
    settings.merge(values) { $1 }
    let data = try PropertyListSerialization.data(fromPropertyList: settings, format: .xml, options: 0)
    try data.write(to: app / "Contents/Info.plist")
}

public func madeBySetup(_ app: URL) -> Bool { (app / marker).isFile }

/// Copy a folder as an APFS clone: instant, and no extra disk until files change.
func cloneTree(_ source: URL, _ target: URL) throws {
    if clonefile(source.path, target.path, 0) == 0 { return }
    try? FileManager.default.removeItem(at: target)
    try FileManager.default.copyItem(at: source, to: target)
}

public func createWrapper(template: URL, engine: URL, app: URL, name: String) throws -> String {
    let fm = FileManager.default
    if app.exists {
        if madeBySetup(app) && wineBinary(app).exists { return "already created" }
        throw MacWinError("\(app.path) already exists and wasn't made by `macwin setup`. Pick another --name, "
            + "or attach it with `macwin prefix attach-sikarugir --wrapper`.")
    }
    // Build beside the final path and rename at the end, so a failed run never leaves a half-made app.
    let partial = app.deletingLastPathComponent() / (app.lastPathComponent + ".macwin-partial")
    if partial.exists { try fm.removeItem(at: partial) }
    try fm.createDirectory(at: app.deletingLastPathComponent(), withIntermediateDirectories: true)
    try cloneTree(template, partial)
    let support = partial / "Contents/SharedSupport"
    // macOS's tar refuses absolute and ".." paths.
    let untar = run(["/usr/bin/tar", "-xJf", engine.path, "-C", support.path])
    guard untar.status == 0 else { throw MacWinError("Could not unpack \(engine.lastPathComponent): \(untar.output)") }
    try fm.moveItem(at: support / "wswine.bundle", to: support / "wine")
    try updatePlist(partial, ["CFBundleName": name])
    try writeText("Created by macwin setup.\n", to: partial / marker)
    try fm.moveItem(at: partial, to: app)
    return "created \(app.path)"
}

func prefixBuilt(_ prefix: URL) -> Bool { ["system.reg", "user.reg", "drive_c/windows"].allSatisfy { (prefix / $0).exists } }

func fileSize(_ url: URL) -> Int { ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? -1 }

public func buildPrefix(app: URL, log: URL, timeout: TimeInterval = 300, poll: TimeInterval = 5) throws -> String {
    let prefix = sikarugirPrefixPath(app)
    if prefixBuilt(prefix) { return "already built" }
    // The launcher builds the prefix in about 20 seconds but never exits, so wait for
    // the registry to be written and settle, then close the launcher ourselves.
    let launcher = try spawnDetached([(app / "Contents/MacOS/Sikarugir").path, "WSS-wineprefixcreate"],
                                     env: [:], cwd: app.deletingLastPathComponent(), log: log)
    let deadline = Date().addingTimeInterval(timeout)
    var lastSize = -1
    var settled = false
    while Date() < deadline {
        Thread.sleep(forTimeInterval: poll)
        let size = prefixBuilt(prefix) ? fileSize(prefix / "system.reg") : -1
        if size > 0 && size == lastSize { settled = true; break }
        lastSize = size
    }
    guard settled else { throw MacWinError("The Wine prefix wasn't built within \(Int(timeout)) seconds. Log: \(log.path)") }
    // The launcher ignores SIGTERM, so follow up with SIGKILL if it is still there.
    killpg(launcher, SIGTERM)
    Thread.sleep(forTimeInterval: 2)
    if kill(launcher, 0) == 0 { killpg(launcher, SIGKILL) }
    return "built"
}

public func validInstaller(_ url: URL) -> Bool {
    let size = fileSize(url)
    guard url.isFile, (1_000_000...20_000_000).contains(size), let handle = try? FileHandle(forReadingFrom: url) else { return false }
    defer { try? handle.close() }
    return handle.readData(ofLength: 2) == Data("MZ".utf8)
}

public func getSteamInstaller(_ installer: URL, download: (URL, URL) throws -> Void = downloadFile) throws -> String {
    if validInstaller(installer) { return "using the saved copy" }
    try FileManager.default.createDirectory(at: installer.deletingLastPathComponent(), withIntermediateDirectories: true)
    let partial = installer.deletingLastPathComponent() / (installer.lastPathComponent + ".part")
    try? FileManager.default.removeItem(at: partial)
    try download(steamInstallerURL, partial)
    guard validInstaller(partial) else {
        try? FileManager.default.removeItem(at: partial)
        throw MacWinError("The download from \(steamInstallerURL.absoluteString) isn't a Windows installer. Try again later.")
    }
    try FileManager.default.moveItem(at: partial, to: installer)
    return "downloaded from Valve to \(installer.path)"
}

/// Blocking HTTPS download (setup is a sequence of steps; nothing else waits on it).
public func downloadFile(_ url: URL, _ destination: URL) throws {
    let done = DispatchSemaphore(value: 0)
    var failure: Error?
    var request = URLRequest(url: url)
    request.timeoutInterval = 60
    URLSession.shared.downloadTask(with: request) { location, response, error in
        defer { done.signal() }
        if let error { failure = error; return }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            failure = MacWinError("Download failed with HTTP \(http.statusCode)."); return
        }
        do { try FileManager.default.moveItem(at: location!, to: destination) } catch { failure = error }
    }.resume()
    done.wait()
    if let failure { throw failure }
}

public func wineEnv(_ app: URL) -> Env {
    var env = Env([("WINEPREFIX", sikarugirPrefixPath(app).path),
                   ("DYLD_FALLBACK_LIBRARY_PATH", (app / "Contents/Frameworks").path), ("WINEDEBUG", "-all")])
    env.update(wrapperSyncEnv(app))
    return env
}

public func installSteam(app: URL, installer: URL, log: URL) throws -> String {
    let prefix = sikarugirPrefixPath(app)
    var result = "already installed"
    if findWindowsSteam(prefix) == nil {
        // Output goes to a file: Wine's wineserver keeps stdout open after the installer exits.
        run([wineBinary(app).path, installer.path, "/S"], env: wineEnv(app).dictionary, cwd: prefix, output: .file(log), timeout: 300)
        guard findWindowsSteam(prefix) != nil else {
            throw MacWinError("Steam's installer finished but steam.exe is missing. Log: \(log.path)")
        }
        result = "installed"
    }
    if readPlist(app)?["Program Name and Path"] as? String != steamProgram {
        try updatePlist(app, ["Program Name and Path": steamProgram])
    }
    return result
}

/// The drive a path is on, when it's an external one (under /Volumes) that isn't connected right now.
public func disconnectedDrive(_ url: URL) -> String? {
    let parts = url.standardizedFileURL.pathComponents  // "/", "Volumes", "<drive>", …
    guard parts.count > 2, parts[1] == "Volumes", !URL(fileURLWithPath: "/Volumes/\(parts[2])").exists else { return nil }
    return parts[2]
}

/// A wrapper on a disconnected drive isn't gone, just out of reach: refuse to replace it, so Setup and Fresh
/// Setup never build an empty Windows Steam over someone's real one.
func requireConnected(_ wrapper: URL) throws {
    if let drive = disconnectedDrive(wrapper) {
        throw MacWinError("Your Windows Steam is on the drive \"\(drive)\", which isn't connected (\(wrapper.path)). "
            + "Connect it, then try again.")
    }
}

/// Setup builds `app` for this prefix. Refuse if the prefix already belongs to another wrapper that still exists.
/// A wrapper that's gone (Fresh Setup moved it to the Trash, or someone deleted it) doesn't count: Setup
/// replaces the stale record, and puts back the Windows Steam install Fresh Setup set aside.
func checkPrefixAvailable(_ prefixID: String, for app: URL, paths: AppPaths) throws {
    guard let record = try readPrefixRecord(prefixPath(prefixID, paths)), let existing = record.wrapperPath,
          existing.standardizedFileURL.path != app.standardizedFileURL.path else { return }
    try requireConnected(existing)
    guard existing.exists else { return }
    if findWindowsSteam(sikarugirPrefixPath(existing)) != nil {
        throw MacWinError("Already set up: prefix '\(prefixID)' uses \(existing.path), which has Windows Steam. "
            + "Launch games with `macwin launch run <game>`. To make a second wrapper, pass --name and --prefix.")
    }
    throw MacWinError("Prefix '\(prefixID)' already uses \(existing.path). Pass another --prefix.")
}

public func runSetup(name: String, prefixID: String, paths: AppPaths = AppPaths(), files: URL = sikarugirFiles,
                     wrappers: URL = wrappersDir, signInTimeout: TimeInterval = 900,
                     report: (SetupEvent) -> Void) throws -> String {
    try validatePrefixID(prefixID)
    // After a Fresh Setup of a wrapper on another drive, rebuild it there, where its Windows Steam waits.
    let kept = keptOnWrappersDrive(paths)
    if let kept { try requireConnected(kept) }
    let wrappers = kept.flatMap { $0.exists ? $0.deletingLastPathComponent() : nil } ?? wrappers
    let app = wrappers / "\(name).app"
    let logs = paths.logs / "setup"
    try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)

    try checkPrefixAvailable(prefixID, for: app, paths: paths)
    report(.step(1, "Sikarugir files"))
    let (template, engine) = try findSikarugirFiles(files)
    report(.result("\(template.lastPathComponent), \(engine.lastPathComponent)"))
    report(.step(2, "Wrapper"))
    report(.result(try createWrapper(template: template, engine: engine, app: app, name: name)))
    if try restoreKeptWindowsSteam(into: app, paths: paths) {
        report(.note("Put back your Windows Steam install, with your sign-in and games."))
    }
    let graphics = repairRenderers(app, files: files)  // the template has them all; this makes sure
    if !graphics.stillMissing.isEmpty {
        report(.note("Graphics layers missing: \(graphics.stillMissing.joined(separator: ", ")). Settings → Repair downloads them."))
    }
    report(.step(3, "Wine prefix"))
    report(.result(try buildPrefix(app: app, log: logs / "\(prefixID)-prefix.log")))
    let installer = paths.appSupport / "installers/SteamSetup.exe"
    report(.step(4, "Steam installer"))
    report(.result(try getSteamInstaller(installer)))
    report(.step(5, "Windows Steam"))
    report(.result(try installSteam(app: app, installer: installer, log: logs / "\(prefixID)-steam-install.log")))
    let restored = try restoreKeptGames(into: sikarugirPrefixPath(app))
    if restored > 0 { report(.note("Moved back \(restored) Steam game\(restored == 1 ? "" : "s") you kept when uninstalling.")) }

    try attachSikarugirWrapper(prefixID, wrapper: app, paths)
    let prefix = sikarugirPrefixPath(app)
    report(.step(6, "Sign in"))
    report(.result(steamSignedIn(prefix) ? "already signed in" : "on its first launch Steam updates itself for a few minutes first."))
    if let blocker = ensureSteamSignedIn(prefix: prefix, wine: wineBinary(app).path, steamExe: findWindowsSteam(prefix)!,
                                         launchEnv: wineEnv(app), log: logs / "\(prefixID)-steam.log",
                                         timeout: signInTimeout, say: { report(.note($0)) }) {
        throw MacWinError("\(blocker) Then run `macwin setup` again to finish.")
    }
    let flag = prefixID == defaultPrefixID ? "" : " --prefix \(prefixID)"
    return "Done. Install your games in Windows Steam, then run `macwin launch run <game>\(flag)`."
}

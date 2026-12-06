import Darwin
import Foundation

public struct Runner: Equatable {
    public let id: String
    public let name: String
    public let path: URL
    public let warnings: [String]
}

/// Sikarugir first, plain Wine as a fallback.
public func discoverRunners() -> [Runner] {
    var runners: [Runner] = []
    let home = FileManager.default.homeDirectoryForCurrentUser
    // Games run with the wrapper's own Wine; Sikarugir counts as present once its files are, with or without Creator.
    if let creator = [URL(fileURLWithPath: "/Applications/Sikarugir Creator.app"), home / "Applications/Sikarugir Creator.app"].first(where: \.exists) {
        runners.append(Runner(id: "sikarugir", name: "Sikarugir", path: creator, warnings: []))
    } else if (try? findSikarugirFiles()) != nil {
        runners.append(Runner(id: "sikarugir", name: "Sikarugir", path: sikarugirFiles, warnings: []))
    }
    if let wine = which("wine") {
        runners.append(Runner(id: "wine", name: "Wine", path: URL(fileURLWithPath: wine), warnings: [
            "Wine Stable may require a manual Gatekeeper approval on macOS.",
            "Use Sikarugir when you want a more Mac-friendly wrapper flow.",
        ]))
    }
    return runners
}

public struct LaunchCommand: Equatable {
    public var env: Env
    public var argv: [String]
    public var cwd: URL
    public var logPath: URL

    public var shellPreview: String {
        let env = env.pairs.map { "\($0.0)=\(shellQuote($0.1))" }.joined(separator: " ")
        let argv = argv.map(shellQuote).joined(separator: " ")
        return "\(env) \(argv)".trimmingCharacters(in: .whitespaces)
    }
}

public struct DryRun {
    public let profile: GameProfile
    public let prefix: PrefixStatus
    public let appStatus: SteamAppStatus?
    public let command: LaunchCommand?
    public let blockers: [String]
    public let warnings: [String]
    public let runnerName: String?
    public var ready: Bool { blockers.isEmpty && command != nil }
}

public func wrapperPath(_ prefixID: String, _ paths: AppPaths) throws -> URL? {
    try readPrefixRecord(prefixPath(prefixID, paths))?.wrapperPath
}

public func wineBinary(_ wrapper: URL) -> URL { wrapper / "Contents/SharedSupport/wine/bin/wine" }

public func rendererPath(_ wrapper: URL, _ renderer: String) -> URL { wrapper / "Contents/Frameworks/renderer" / renderer / "wine" }

/// The files a graphics layer can't work without. Old Sikarugir templates ship empty placeholder folders,
/// so a folder alone doesn't mean the layer is there.
func rendererFiles(_ renderer: String) -> [String] {
    var files = ["wine/x86_64-windows/d3d11.dll"]
    if renderer == "d3dmetal" {
        // DirectX 12 games need d3d12 and dxgi too; old templates can ship those as empty placeholders.
        files += ["wine/x86_64-windows/d3d12.dll", "wine/x86_64-windows/dxgi.dll",
                  "wine/x86_64-unix/d3d11.so", "wine/x86_64-unix/d3d12.so", "wine/x86_64-unix/dxgi.so",
                  "external/libd3dshared.dylib", "external/D3DMetal.framework/D3DMetal"]
    }
    return files
}

/// True when an app (a wrapper or a template) has a working copy of the graphics layer.
public func rendererComplete(_ app: URL, _ renderer: String) -> Bool {
    let base = app / "Contents/Frameworks/renderer" / renderer
    return rendererFiles(renderer).allSatisfy { file in
        let size = (try? FileManager.default.attributesOfItem(atPath: (base / file).resolvingSymlinksInPath().path)[.size] as? Int) ?? 0
        return size > 0
    }
}

/// Mirror the environment Sikarugir's own launcher sets for a renderer.
///
/// WINEDLLPATH_PREPEND puts the renderer's DLLs ahead of Wine's built-in ones.
/// Plain WINEDLLPATH is searched after them, so Wine's wined3d won instead.
public func rendererEnv(_ wrapper: URL?, _ renderer: String?) -> Env {
    guard let wrapper, let renderer else { return Env() }
    let path = rendererPath(wrapper, renderer)
    guard path.exists else { return Env() }
    var env = Env([("WINEDLLPATH_PREPEND", path.path)])
    if renderer == "d3dmetal" {
        let external = path.deletingLastPathComponent() / "external"
        env.update(Env([
            ("CX_D3DMETALPATH", external.path),
            ("CX_APPLEGPTK_LIBD3DSHARED_PATH", (external / "libd3dshared.dylib").path),
            ("CX_APPLEGPT_LIBD3DSHARED_PATH", (external / "libd3dshared.dylib").path),
            ("ROSETTA_ADVERTISE_AVX", "1"),
        ]))
    }
    return env
}

public func readPlist(_ wrapper: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: wrapper / "Contents/Info.plist") else { return nil }
    return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
}

/// Copy the wrapper's esync/msync settings, as Sikarugir's launcher does.
///
/// Wine refuses to share one prefix between processes started with and
/// without msync, so a game launched without it dies while Steam is open.
public func wrapperSyncEnv(_ wrapper: URL) -> Env {
    guard let settings = readPlist(wrapper) else { return Env() }
    return Env(["WINEESYNC", "WINEMSYNC"].compactMap { key in
        let value = settings[key]
        let on = (value as? Bool) == true || (value as? Int) == 1 || (value as? String) == "1"
        return on ? (key, "1") : nil
    })
}

func rendererDyldPath(_ wrapper: URL, _ renderer: String?, fallback: URL) -> String {
    var paths: [URL] = []
    if renderer == "d3dmetal" { paths.append(wrapper / "Contents/Frameworks/renderer/d3dmetal/external") }
    if renderer == "dxmt" { paths.append(wrapper / "Contents/Frameworks/renderer/dxmt/wine/x86_64-unix") }
    paths.append(fallback)
    return paths.map(\.path).joined(separator: ":")
}

public func latestLogPath(_ profileID: String, _ paths: AppPaths) -> URL { paths.logs / profileID / "latest.log" }
public func latestSummaryPath(_ profileID: String, _ paths: AppPaths) -> URL { paths.logs / profileID / "latest.json" }

public func buildDryRun(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(),
                        runners: [Runner]? = nil) throws -> DryRun {
    let prefix = try prefixStatus(prefixID, paths)
    let appID = profile.primaryAppID
    let app = prefix.exists ? try appStatus(prefix: prefix.path, appID: appID) : nil
    var blockers: [String] = []
    let runner = (runners ?? discoverRunners()).first

    if runner == nil { blockers.append("No free runner is installed. Install Sikarugir or Wine.") }
    if !prefix.exists {
        blockers.append("Prefix '\(prefixID)' does not exist.")
    } else if prefix.steamExe == nil {
        blockers.append("Windows Steam is missing inside the prefix.")
    }
    if let app {
        if !app.installed { blockers.append("Steam app \(appID) is not installed inside the prefix.") }
    } else {
        blockers.append("Steam app status cannot be checked until the prefix exists.")
    }
    func result(_ command: LaunchCommand?, _ blockers: [String]) -> DryRun {
        DryRun(profile: profile, prefix: prefix, appStatus: app, command: command, blockers: blockers,
               warnings: runner?.warnings ?? [], runnerName: runner?.name)
    }
    guard blockers.isEmpty, let runner, let steamExe = prefix.steamExe else { return result(nil, blockers) }

    var executable: URL?
    if let relative = profile.defaultExecutable, let dir = app?.installDir {
        executable = dir / relative
        if !executable!.exists { blockers.append("Configured executable is missing: \(executable!.path)") }
    }
    let renderer = profile.renderer
    let wrapper = try wrapperPath(prefixID, paths)
    if let renderer {
        if runner.id != "sikarugir" || wrapper == nil {
            blockers.append("Renderer '\(renderer)' requires a Sikarugir wrapper.")
        } else if !rendererComplete(wrapper!, renderer) {
            blockers.append("The \(renderer) graphics layer is missing from your wrapper. "
                + "Open Settings and click Repair (it downloads what's needed), then click Play again.")
        }
    }
    if !blockers.isEmpty { return result(nil, blockers) }

    let log = latestLogPath(profile.id, paths)
    var command: LaunchCommand
    var env = Env([("WINEPREFIX", prefix.path.path)])
    var program = runner.path.path
    if runner.id == "sikarugir", let wrapper {
        program = wineBinary(wrapper).path
        env["DYLD_FALLBACK_LIBRARY_PATH"] = rendererDyldPath(wrapper, renderer, fallback: wrapper / "Contents/Frameworks")
        env.update(wrapperSyncEnv(wrapper))
        env.update(rendererEnv(wrapper, renderer))
    }
    if let executable {
        env.update(Env([("SteamAppId", String(appID)), ("SteamGameId", String(appID))]))
        command = LaunchCommand(env: env, argv: [program, executable.path] + profile.launchArguments,
                                cwd: executable.deletingLastPathComponent(), logPath: log)
    } else {
        command = LaunchCommand(env: env, argv: [program, steamExe.path, "-applaunch", String(appID)], cwd: prefix.path, logPath: log)
    }
    command.env.update(profile.env)
    return result(command, [])
}

public func formatDryRun(_ result: DryRun) -> String {
    var lines = [
        "Dry-run launch: \(result.profile.name)",
        String(repeating: "=", count: 16 + result.profile.name.count),
        "Profile id: \(result.profile.id)",
        "Prefix: \(result.prefix.path.path)",
        "Prefix ready: \(result.prefix.ready ? "yes" : "no")",
        "Runner: \(result.runnerName ?? "none")",
    ]
    if let app = result.appStatus { lines.append("Steam app installed: \(app.installed ? "yes" : "no")") }
    if !result.blockers.isEmpty {
        lines += ["", "Blockers:"] + result.blockers.map { "- \($0)" }
    }
    if !result.warnings.isEmpty {
        lines += ["", "Runner warnings:"] + result.warnings.map { "- \($0)" }
    }
    if result.blockers.isEmpty, let command = result.command {
        lines += ["", "Command:", command.shellPreview, "Working directory: \(command.cwd.path)", "Log path: \(command.logPath.path)"]
    }
    return lines.joined(separator: "\n")
}

/// Games started directly, not through Steam's -applaunch, need Steam already signed in.
public func needsRunningSteam(_ profile: GameProfile, _ command: LaunchCommand) -> Bool {
    profile.steamRequired && !command.argv.contains("-applaunch")
}

public struct LaunchSummary {
    public let profileID: String
    public let prefixID: String
    public let runner: String
    public let appID: Int
    public let command: [String]
    public let cwd: String
    public let logPath: String
    public let startedAt: String
    public let processID: Int32?
    public let status: String
    public let blockers: [String]

    var json: JSONValue {
        .object([
            ("app_id", .int(appID)), ("blockers", .array(blockers.map(JSONValue.string))),
            ("command", .array(command.map(JSONValue.string))), ("cwd", .string(cwd)), ("log_path", .string(logPath)),
            ("prefix_id", .string(prefixID)), ("process_id", processID.map { .int(Int($0)) } ?? .null),
            ("profile_id", .string(profileID)), ("runner", .string(runner)), ("started_at", .string(startedAt)),
            ("status", .string(status)),
        ])
    }
}

public struct LaunchResult {
    public let dryRun: DryRun
    public let summary: LaunchSummary
    public let summaryPath: URL
}

/// Give a wrapper a graphics layer it lacks by cloning it from a Sikarugir template (instant, no extra disk).
/// Wrappers built from old templates, or made elsewhere, can be missing D3DMetal. Returns whether it's there now.
@discardableResult
public func repairRenderer(_ wrapper: URL, _ renderer: String, files: URL = sikarugirFiles) -> Bool {
    let target = wrapper / "Contents/Frameworks/renderer" / renderer
    if rendererComplete(wrapper, renderer) { return true }
    guard let template = try? findSikarugirFiles(files).template else { return false }
    let source = template / "Contents/Frameworks/renderer" / renderer
    guard rendererComplete(template, renderer) else { return false }
    try? FileManager.default.removeItem(at: target)
    try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard (try? cloneTree(source, target)) != nil else { return false }
    return rendererComplete(wrapper, renderer)
}

/// Check every graphics layer MacWin uses and restore the missing ones from a Sikarugir template.
public func repairRenderers(_ wrapper: URL, files: URL = sikarugirFiles) -> (repaired: [String], stillMissing: [String]) {
    var repaired: [String] = [], stillMissing: [String] = []
    for renderer in neededRenderers where !rendererComplete(wrapper, renderer) {
        if repairRenderer(wrapper, renderer, files: files) { repaired.append(renderer) } else { stillMissing.append(renderer) }
    }
    return (repaired, stillMissing)
}

/// Repair, downloading Sikarugir's tested template first if no template on this Mac has what's missing.
/// (Templates older than 1.0.3, or ones laid out differently, have no D3DMetal for MacWin to copy.)
public func repairRenderersDownloadingIfNeeded(_ wrapper: URL, files: URL = sikarugirFiles,
                                               say: @escaping (String) -> Void = { print($0) }) throws -> (repaired: [String], stillMissing: [String]) {
    let first = repairRenderers(wrapper, files: files)
    guard !first.stillMissing.isEmpty, !missingSikarugirFiles(files).isEmpty else { return first }
    try downloadSikarugirFiles(into: files, say: say)
    let second = repairRenderers(wrapper, files: files)
    return (first.repaired + second.repaired, second.stillMissing)
}

public func launchProfile(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(),
                          runners: [Runner]? = nil, extraEnv: Env = Env(), say: (String) -> Void = { print($0) }) throws -> LaunchResult {
    if let renderer = profile.renderer, let wrapper = try? wrapperPath(prefixID, paths) { repairRenderer(wrapper, renderer) }
    for title in undoRetiredFixes(profile, prefixID: prefixID, paths: paths) { say("Undid \"\(title)\", which stops this game's graphics working.") }
    let dryRun = try buildDryRun(profile, prefixID: prefixID, paths: paths, runners: runners)
    var blockers = dryRun.blockers
    if dryRun.ready, let command = dryRun.command, let steamExe = dryRun.prefix.steamExe, needsRunningSteam(profile, command) {
        if let blocker = ensureSteamSignedIn(prefix: dryRun.prefix.path, wine: command.argv[0], steamExe: steamExe,
                                             launchEnv: command.env, log: command.logPath.deletingLastPathComponent() / "steam.log", say: say) {
            blockers.append(blocker)
        }
    }
    let summaryPath = latestSummaryPath(profile.id, paths)
    try FileManager.default.createDirectory(at: summaryPath.deletingLastPathComponent(), withIntermediateDirectories: true)
    func finish(_ summary: LaunchSummary) throws -> LaunchResult {
        try writeText(summary.json.dumps(), to: summaryPath)
        return LaunchResult(dryRun: dryRun, summary: summary, summaryPath: summaryPath)
    }
    guard blockers.isEmpty, let command = dryRun.command else {
        return try finish(LaunchSummary(profileID: profile.id, prefixID: prefixID, runner: dryRun.runnerName ?? "none",
                                        appID: profile.primaryAppID, command: [], cwd: dryRun.prefix.path.path,
                                        logPath: latestLogPath(profile.id, paths).path, startedAt: utcTimestamp(),
                                        processID: nil, status: "blocked", blockers: blockers))
    }
    var env = command.env
    env.update(extraEnv)
    if let wrapper = try wrapperPath(prefixID, paths), command.argv.first == wineBinary(wrapper).path {
        applyRetina(profile.retina, prefix: dryRun.prefix.path) { setRetinaMode($0, wine: wineBinary(wrapper).path, env: env) }
    }
    let pid = try spawnDetached(command.argv, env: env.dictionary, cwd: command.cwd, log: command.logPath)
    return try finish(LaunchSummary(profileID: profile.id, prefixID: prefixID, runner: dryRun.runnerName ?? "unknown",
                                    appID: profile.primaryAppID, command: command.argv, cwd: command.cwd.path,
                                    logPath: command.logPath.path, startedAt: utcTimestamp(), processID: pid,
                                    status: "started", blockers: []))
}

public func formatLaunchResult(_ result: LaunchResult) -> String {
    let s = result.summary
    var lines = [
        "Launch: \(result.dryRun.profile.name)",
        String(repeating: "=", count: 8 + result.dryRun.profile.name.count),
        "Status: \(s.status)",
        "Runner: \(s.runner)",
        "App id: \(s.appID)",
        "Process id: \(s.processID.map(String.init) ?? "none")",
        "Log: \(s.logPath)",
        "Summary: \(result.summaryPath.path)",
    ]
    if !s.blockers.isEmpty { lines += ["", "Blockers:"] + s.blockers.map { "- \($0)" } }
    return lines.joined(separator: "\n")
}

public struct StopResult {
    public let prefix: PrefixStatus
    public let wineserverCommand: [String]?
    public let terminated: [Int32]
    public let stubborn: [Int32]
    public let errors: [String]
}

/// Every process running the wrapper's Wine. Wine renames its processes to their Windows paths
/// (`C:\\...\\steamwebhelper.exe`), so match the real executable, not the command line.
func wineParentPIDs(_ wine: URL?) -> [Int32] {
    guard let wine else { return [] }
    let wineDir = wine.deletingLastPathComponent().deletingLastPathComponent().path + "/"
    var pids = [pid_t](repeating: 0, count: 8192)
    let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
    var buffer = [CChar](repeating: 0, count: 4096)
    return pids.prefix(max(count, 0)).filter { pid in
        guard pid > 0, pid != getpid(), proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return String(cString: buffer).hasPrefix(wineDir)
    }
}

func signal(_ pids: [Int32], _ sig: Int32) -> [Int32] { pids.filter { kill($0, sig) == 0 } }

/// Stop wineserver and every Wine process of the prefix's wrapper.
public func stopPrefix(_ prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), wait: TimeInterval = 1) throws -> StopResult {
    let prefix = try prefixStatus(prefixID, paths)
    let wrapper = try wrapperPath(prefixID, paths)
    let wine = wrapper.map(wineBinary)
    var command: [String]?
    if let wine, case let server = wine.deletingLastPathComponent() / "wineserver", server.exists {
        command = [server.path, "-k"]
        let env = ["WINEPREFIX": prefix.path.path, "DYLD_FALLBACK_LIBRARY_PATH": (wrapper! / "Contents/Frameworks").path]
        run(command!, env: env, output: .discard, timeout: 10)
    }
    let terminated = signal(wineParentPIDs(wine), SIGTERM)
    Thread.sleep(forTimeInterval: wait)
    let remaining = wineParentPIDs(wine)
    if !remaining.isEmpty {
        _ = signal(remaining, SIGKILL)
        Thread.sleep(forTimeInterval: wait)
    }
    return StopResult(prefix: prefix, wineserverCommand: command, terminated: terminated, stubborn: wineParentPIDs(wine), errors: [])
}

public func formatStopResult(_ result: StopResult) -> String {
    var lines = [
        "Stop prefix: \(result.prefix.id)",
        String(repeating: "=", count: 13 + result.prefix.id.count),
        "Prefix: \(result.prefix.path.path)",
        "Wineserver: \(result.wineserverCommand.map { $0.map(shellQuote).joined(separator: " ") } ?? "unavailable")",
        "Signaled parent wine processes: \(result.terminated.isEmpty ? "none" : result.terminated.map(String.init).joined(separator: ", "))",
    ]
    if result.stubborn.isEmpty {
        lines.append("Still stuck after SIGKILL: none")
    } else {
        lines.append("Still stuck after SIGKILL: \(result.stubborn.map(String.init).joined(separator: ", "))")
        lines.append("These are likely in uninterruptible macOS wait and may require logout or restart.")
    }
    if !result.errors.isEmpty { lines += ["", "Errors:"] + result.errors.map { "- \($0)" } }
    return lines.joined(separator: "\n")
}

import Darwin
import Foundation

// MARK: doctor

public struct Diagnostic: Equatable {
    public let name: String
    public let status: String
    public let detail: String
}

func machine() -> String {
    var info = utsname()
    uname(&info)
    return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
}

public func macOSVersion() -> String {
    let plist = URL(fileURLWithPath: "/System/Library/CoreServices/SystemVersion.plist")
    guard let data = try? Data(contentsOf: plist),
          let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return "unknown" }
    return info["ProductVersion"] as? String ?? "unknown"
}

public func rosettaInstalled() -> Bool? {
    guard machine() == "arm64" else { return nil }
    return run(["/usr/sbin/pkgutil", "--pkg-info", "com.apple.pkg.RosettaUpdateAuto"]).status == 0
}

public func collectDiagnostics() -> [Diagnostic] {
    var diagnostics = [Diagnostic(name: "macOS", status: "info", detail: macOSVersion()),
                       Diagnostic(name: "CPU", status: "info", detail: machine())]
    if let rosetta = rosettaInstalled() {
        diagnostics.append(Diagnostic(name: "Rosetta", status: rosetta ? "ok" : "missing", detail: rosetta ? "installed" : "not installed"))
    }
    let open = which("open") != nil
    diagnostics.append(Diagnostic(name: "open", status: open ? "ok" : "missing",
                                  detail: open ? "macOS app launcher found" : "required macOS command not found"))
    let runners = discoverRunners()
    if let preferred = runners.first {
        diagnostics.append(Diagnostic(name: "Runner", status: "ok",
                                      detail: "\(preferred.name) preferred; detected \(runners.map(\.name).joined(separator: ", "))"))
    } else {
        diagnostics.append(Diagnostic(name: "Runner", status: "missing", detail: "install a free Wine or Sikarugir runner"))
    }
    let roots = findSteamRoots()
    diagnostics.append(roots.isEmpty ? Diagnostic(name: "Steam", status: "missing", detail: "no local Steam root found")
                                     : Diagnostic(name: "Steam", status: "ok", detail: "\(roots.count) likely root found"))
    return diagnostics
}

public func formatDiagnostics(_ diagnostics: [Diagnostic]) -> String {
    (["System doctor", "============="] + diagnostics.map { "\($0.name): \($0.status) (\($0.detail))" }).joined(separator: "\n")
}

public func diagnosticsJSON(_ diagnostics: [Diagnostic]) -> String {
    JSONValue.object([("diagnostics", .array(diagnostics.map {
        .object([("detail", .string($0.detail)), ("name", .string($0.name)), ("status", .string($0.status))])
    }))]).dumps()
}

// MARK: diagnose

let graphicsDLLs: Set<String> = ["d3d9", "d3d10core", "d3d11", "d3d12", "d3d12core", "dxgi", "wined3d", "winemetal"]
let loadedLine = try! NSRegularExpression(pattern: "Loaded L\"([^\"]+)\" at \\S+: (\\w+)")

public struct Diagnosis: Equatable {
    public let renderer: String?
    public let loaded: [String: String]
    public let d3dmetalActive: Bool
    public let wined3dFallback: Bool

    public var verdict: String {
        if wined3dFallback { return "Wine's built-in graphics (wined3d) were used, so the profile's renderer did not load." }
        if loaded.isEmpty { return "No Direct3D DLLs loaded. The game may have exited early, or it uses OpenGL or Vulkan." }
        if renderer == "d3dmetal" {
            return d3dmetalActive ? "D3DMetal loaded and is rendering." : "Direct3D loaded, but D3DMetal never reported activity."
        }
        return "Direct3D loaded without falling back to wined3d."
    }
}

public func analyzeLog(_ text: String, renderer: String?) -> Diagnosis {
    var loaded: [String: String] = [:]
    let ns = text as NSString
    for match in loadedLine.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
        let path = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "\\\\", with: "\\")
        var name = (path.split(separator: "\\").last.map(String.init) ?? path).lowercased()
        if name.hasSuffix(".dll") { name.removeLast(4) }
        if graphicsDLLs.contains(name) { loaded[name] = "\(ns.substring(with: match.range(at: 2)))  \(path)" }
    }
    return Diagnosis(renderer: renderer, loaded: loaded,
                     d3dmetalActive: text.contains("[D3DMetal:") || text.contains("[metal-shaderconverter]"),
                     wined3dFallback: text.contains("wined3d_adapter_create") || loaded["wined3d"] != nil)
}

public func runDiagnose(_ profile: GameProfile, prefixID: String, seconds: TimeInterval,
                        paths: AppPaths = AppPaths()) throws -> (Diagnosis, URL) {
    let result = try launchProfile(profile, prefixID: prefixID, paths: paths, extraEnv: Env([("WINEDEBUG", "+loaddll,-plugplay")]))
    guard result.summary.status == "started" else {
        throw MacWinError("Cannot diagnose: " + result.summary.blockers.joined(separator: "; "))
    }
    Thread.sleep(forTimeInterval: seconds)
    _ = try stopPrefix(prefixID, paths: paths)
    let log = URL(fileURLWithPath: result.summary.logPath)
    return (analyzeLog(readText(log) ?? "", renderer: profile.renderer), log)
}

public func formatDiagnosis(_ name: String, _ diagnosis: Diagnosis, log: URL?) -> String {
    var lines = ["Diagnose: \(name)", "Renderer in profile: \(diagnosis.renderer ?? "none")", "", "Graphics DLLs loaded:"]
    lines += diagnosis.loaded.sorted { $0.key < $1.key }.map { "  " + $0.key.padding(toLength: max(10, $0.key.count), withPad: " ", startingAt: 0) + " " + $0.value }
    if diagnosis.loaded.isEmpty { lines.append("  none") }
    lines += ["", "D3DMetal activity: \(diagnosis.d3dmetalActive ? "yes" : "no")",
              "Fell back to wined3d: \(diagnosis.wined3dFallback ? "yes" : "no")", "", "Verdict: \(diagnosis.verdict)"]
    if let log { lines.append("Log: \(log.path)") }
    return lines.joined(separator: "\n")
}

/// Which graphics layer a running game is really using, read from the libraries mapped into its process.
/// (Wine reports every Direct3D DLL as a "builtin" from system32, so its log can't tell layers apart.)
public enum GraphicsInUse: String, Equatable {
    case d3dmetal = "D3DMetal", dxmt = "DXMT", dxvk = "DXVK"
    case wine = "Wine's own graphics (wined3d)"
    case gameFolder = "graphics files in the game's own folder"
    case unknown = "not checked yet"

    public init(renderer: String?) {
        self = renderer.flatMap { GraphicsInUse(rawValue: ["d3dmetal": "D3DMetal", "dxmt": "DXMT", "dxvk": "DXVK"][$0] ?? "") } ?? .wine
    }
}

/// Look at the files a game's processes have open. `lsof` lists the libraries each one has loaded.
public func graphicsInUse(pids: [Int32], run: ([String]) -> String = { run($0).output }) -> GraphicsInUse {
    var sawWined3d = false
    for pid in pids {
        let files = run(["/usr/sbin/lsof", "-Fn", "-p", String(pid)])
        // Direct3D DLLs loaded from anywhere but Wine's system folders or a layer override the layer.
        let appLocal = files.split(separator: "\n").contains { line in
            let path = line.lowercased()
            return overridingDLLs.contains { path.hasSuffix("/" + $0) }
                && !path.contains("/system32/") && !path.contains("/syswow64/") && !path.contains("/renderer/") && !path.contains("/lib/wine/")
        }
        if appLocal { return .gameFolder }
        if files.contains("/renderer/d3dmetal/") { return .d3dmetal }
        if files.contains("/renderer/dxmt/") { return .dxmt }
        if files.contains("/renderer/dxvk/") { return .dxvk }
        if files.contains("wined3d") { sawWined3d = true }
    }
    return sawWined3d ? .wine : .unknown
}

/// Wait this long after a game appears before checking its graphics: games load their graphics layer while starting.
public let graphicsCheckDelay: TimeInterval = 12

/// What's wrong when a game isn't using the graphics layer its settings ask for, and what to do about it.
/// nil when it is, or when it couldn't be checked.
public func graphicsProblem(expected: GraphicsInUse, used: GraphicsInUse) -> String? {
    switch used {
    case expected, .unknown:
        return nil
    case .wine:
        return "\(expected.rawValue) didn't load, so the game is using Wine's own graphics. Run Repair in Settings "
            + "(and Rebuild if it offers), then play again. Diagnose in the ⋯ menu checks more."
    case .gameFolder:
        return "Graphics files in the game's own folder load instead of \(expected.rawValue). Diagnose in the ⋯ menu names them; "
            + "move them out of the folder, or verify the game's files in Steam."
    default:
        return "The game is using \(used.rawValue) instead of \(expected.rawValue). Check its Game Settings."
    }
}

func graphicsCheckFile(_ profileID: String, _ paths: AppPaths) -> URL { paths.logs / profileID / "graphics.txt" }

/// Remember what the last launch used, for reports. Kept beside the game's launch log.
public func saveGraphicsInUse(_ value: GraphicsInUse, profileID: String, paths: AppPaths = AppPaths()) {
    try? writeText(value.rawValue + "\n", to: graphicsCheckFile(profileID, paths))
}

public func lastGraphicsInUse(profileID: String, paths: AppPaths = AppPaths()) -> GraphicsInUse {
    readText(graphicsCheckFile(profileID, paths)).flatMap { GraphicsInUse(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? .unknown
}

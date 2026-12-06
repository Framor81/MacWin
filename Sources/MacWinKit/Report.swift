import Darwin
import Foundation

/// Report a Problem: a GitHub issue form filled in with what helps diagnose it, with personal details
/// removed. Nothing is sent: the browser opens the form, and the person reviews it and clicks Create.
let issuesNew = "https://github.com/Framor81/MacWin/issues/new"

/// Remove what could identify someone: the home folder, Steam account IDs and email addresses.
public func redact(_ text: String) -> String {
    var out = text.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    let user = NSUserName()
    for (pattern, replacement) in [
        (#"7656119\d{10}"#, "<steam-id>"),                 // SteamID64
        (#"\[U:\d:\d+\]"#, "[U:1:<id>]"),                    // Steam3 account ID
        (#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, "<email>"),
        (#"(?i)users[\\/]+\#(NSRegularExpression.escapedPattern(for: user))\b"#, "users/<you>"),  // C:\users\you inside Wine
    ] {
        out = out.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }
    return out
}

/// The end of a log, minus Wine's routine "fixme" noise, redacted and short enough for a URL.
public func logTail(_ url: URL, lines: Int = 40, maxCharacters: Int = 2500) -> String {
    guard let text = readText(url) else { return "" }
    let useful = text.replacingOccurrences(of: "\0", with: "").split(separator: "\n", omittingEmptySubsequences: true)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { line in
            // Wine's routine fixme and trace lines and MoltenVK's long feature listing say nothing about a problem.
            !line.isEmpty && !line.contains(":fixme:") && !line.contains(":trace:") && !line.hasPrefix("[mvk-info]") && !line.hasPrefix("VK_")
                && !line.hasPrefix("GPU ") && !line.hasPrefix("Read-Write") && !line.hasPrefix("supports the following")
        }
    var tail = redact(useful.suffix(lines).joined(separator: "\n"))
    if tail.count > maxCharacters { tail = "…" + tail.suffix(maxCharacters) }
    return tail
}

/// Everything about how MacWin runs this game: its settings and where they come from, the fixes applied,
/// and which graphics layer it really used last time.
func gameFacts(_ game: GameProfile, settings: String, prefixID: String, paths: AppPaths) -> String {
    let own = (userProfileDir(paths) / "\(game.id).json").exists
    let applied = ((try? planFixes(game, prefixID: prefixID, paths: paths)) ?? []).filter(\.applied).map(\.title)
    let expected = GraphicsInUse(renderer: game.renderer)
    let used = lastGraphicsInUse(profileID: game.id, paths: paths)
    return [
        "Game settings: \(settings) (\(own ? "their own, saved in Game Settings" : "MacWin's built-in settings"))",
        "Fixes applied: \(applied.isEmpty ? "none" : applied.joined(separator: "; "))",
        "Graphics in use at last launch: \(used.rawValue)\(used == .unknown || used == expected ? "" : " (expected \(expected.rawValue))")",
    ].joined(separator: "\n")
}

func newestSetupLog(_ paths: AppPaths) -> URL? {
    let dir = paths.logs / "setup"
    return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
        .filter { $0.pathExtension == "log" }
        .max { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
}

/// What MacWin runs on: the wrapper's Sikarugir template and Wine version.
public func wrapperDescription(_ wrapper: URL?) -> String {
    guard let wrapper else { return "no wrapper" }
    let template = (NSDictionary(contentsOf: wrapper / "Contents/Info.plist")?["CFBundleShortVersionString"] as? String) ?? "?"
    let wine = readText(wrapper / "Contents/SharedSupport/wine/version")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "?"
    let names = ["d3dmetal": "D3DMetal", "dxmt": "DXMT", "dxvk": "DXVK"]
    let layers = neededRenderers.map { (names[$0] ?? $0) + (rendererComplete(wrapper, $0) ? " ok" : " MISSING") }.joined(separator: ", ")
    let versions = wrapperVersions(wrapper)
    return "Sikarugir template \(template), \(wine), D3DMetal \(versions.d3dmetal ?? "missing")"
        + (versions.matchesTested ? " (tested set)" : " (NOT the tested set)") + "; graphics: \(layers)"
}

/// The issue to open. With a game: the compatibility form with its settings and log. Without: the bug form.
public func problemReportURL(game: GameProfile?, steam: String, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(),
                             macOS: String = macOSVersion()) -> URL {
    let wrapper = try? wrapperPath(prefixID, paths)
    let mac = macDescription(macOS: macOS)
    let versions = "MacWin \(version); \(wrapperDescription(wrapper)); Steam: \(steam)"
    var fields: [(String, String)]
    if let game {
        let settings = [
            game.defaultExecutable.map { "starts `\($0)`" } ?? "starts through Steam",
            "graphics: \(game.renderer ?? "Wine's default")",
            game.launchArguments.isEmpty ? nil : "launch options: `\(game.launchArguments.joined(separator: " "))`",
            overlayBlocked(game.env["WINEDLLOVERRIDES"]) ? "Steam overlay off" : nil,
        ].compactMap { $0 }.joined(separator: ", ")
        fields = [
            ("template", "compatibility.yml"), ("title", "[Problem] \(game.name)"),
            // "What happened" stays empty: GitHub resets a prefilled field while people type in it.
            ("game", "\(game.name), \(game.primaryAppID)"), ("environment", mac), ("versions", versions),
            ("logs", gameFacts(game, settings: settings, prefixID: prefixID, paths: paths)
                + "\n\nEnd of the game's log:\n" + logTail(latestLogPath(game.id, paths), lines: 30)),
        ]
    } else {
        fields = [
            ("template", "bug_report.yml"), ("title", "[Problem] "),
            ("environment", "\(mac); \(versions)"),
            ("logs", newestSetupLog(paths).map { logTail($0, lines: 30) } ?? ""),
        ]
    }
    var components = URLComponents(string: issuesNew)!
    components.queryItems = fields.filter { !$0.1.isEmpty }.map { URLQueryItem(name: $0.0, value: $0.1) }
    return components.formURL
}

/// The Mac, as a report needs it: chip, model identifier and memory. Nothing that identifies the person
/// or the specific machine (no serial number or computer name). For example "Apple M4 (Mac16,12), 16 GB memory, macOS 15.7".
public func macDescription(macOS: String = macOSVersion()) -> String {
    var size = 0
    sysctlbyname("hw.model", nil, &size, nil, 0)
    var buffer = [CChar](repeating: 0, count: max(size, 1))
    sysctlbyname("hw.model", &buffer, &size, nil, 0)
    let model = String(cString: buffer)
    var memory: UInt64 = 0
    var length = MemoryLayout<UInt64>.size
    sysctlbyname("hw.memsize", &memory, &length, nil, 0)
    let parts = [
        chipName() + (model.isEmpty ? "" : " (\(model))"),
        memory > 0 ? "\(memory / 1_073_741_824) GB memory" : nil,
        "macOS \(macOS)",
    ]
    return parts.compactMap { $0 }.joined(separator: ", ")
}

extension URLComponents {
    /// URLComponents leaves "+" as is in queries, but web forms read it as a space ("VC++" arrived as "VC  ").
    var formURL: URL {
        var copy = self
        copy.percentEncodedQuery = copy.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return copy.url!
    }
}

import Foundation

// Fresh Setup, Uninstall, and where MacWin keeps things. Anything removed goes to the Trash, so it can be put back.

/// The versions every supported game was tested with.
public let testedTemplateVersion = "1.0.11"
public let testedEngineVersion = "wine sikarugir 10.0 (revision 6)"
public let testedD3DMetalVersion = "3.0"

public struct WrapperVersions: Equatable {
    public let template: String?
    public let engine: String?
    public let d3dmetal: String?

    public var matchesTested: Bool {
        template == testedTemplateVersion && engine == testedEngineVersion && d3dmetal == testedD3DMetalVersion
    }

    /// For people: what differs from the tested set, or nil when nothing does.
    public var difference: String? {
        var parts: [String] = []
        if template != testedTemplateVersion { parts.append("Sikarugir template \(template ?? "unknown") (tested: \(testedTemplateVersion))") }
        if engine != testedEngineVersion { parts.append("Wine engine \(engine.map(shortEngine) ?? "unknown") (tested: \(shortEngine(testedEngineVersion)))") }
        if d3dmetal != testedD3DMetalVersion { parts.append("D3DMetal \(d3dmetal ?? "missing") (tested: \(testedD3DMetalVersion))") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

/// "wine sikarugir 10.0 (revision 6)" → "10.0 revision 6".
public func shortEngine(_ version: String) -> String {
    version.replacingOccurrences(of: "wine sikarugir ", with: "").replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
}

public func wrapperVersions(_ wrapper: URL) -> WrapperVersions {
    func plistValue(_ url: URL, _ key: String) -> String? { NSDictionary(contentsOf: url)?[key] as? String }
    return WrapperVersions(
        template: plistValue(wrapper / "Contents/Info.plist", "CFBundleShortVersionString"),
        engine: readText(wrapper / "Contents/SharedSupport/wine/version")?.trimmingCharacters(in: .whitespacesAndNewlines),
        d3dmetal: plistValue(wrapper / "Contents/Frameworks/renderer/d3dmetal/external/D3DMetal.framework/Resources/Info.plist",
                             "CFBundleShortVersionString"))
}

/// The Wine engine inside a wrapper: its programs and core libraries are there and not empty, and it runs.
/// Returns what's wrong, or nil when it works. (The version is compared separately, in WrapperVersions.)
public func engineProblem(_ wrapper: URL, run runWine: ([String]) -> RunResult = { run($0, timeout: 30) }) -> String? {
    let wine = wrapper / "Contents/SharedSupport/wine"
    let needed = ["bin/wine", "bin/wineserver", "lib/wine/x86_64-unix/ntdll.so", "lib/wine/x86_64-unix/win32u.so",
                  "lib/wine/x86_64-windows/ntdll.dll", "lib/wine/x86_64-windows/kernel32.dll"]
    let broken = needed.filter { fileSize(wine / $0) <= 0 }
    if !broken.isEmpty { return "Missing or empty: " + broken.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") }
    guard FileManager.default.isExecutableFile(atPath: (wine / "bin/wine").path) else { return "The wine program can't run (not executable)" }
    let result = runWine(["/usr/bin/arch", "-x86_64", (wine / "bin/wine").path, "--version"])
    let answer = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard result.status == 0, answer.hasPrefix("wine-") else {
        return "Wine didn't start: " + (answer.isEmpty ? "exit code \(result.status)" : String(answer.prefix(120)))
    }
    return nil
}

/// What `wine --version` says, for showing people ("wine-10.0 (Sikarugir)").
public func engineRuns(_ wrapper: URL) -> String? {
    let out = run(["/usr/bin/arch", "-x86_64", (wrapper / "Contents/SharedSupport/wine/bin/wine").path, "--version"], timeout: 30)
    return out.status == 0 ? out.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
}

/// Swap the wrapper's Wine engine for the one in `archive` (a Sikarugir engine .tar.xz), in place: Windows Steam,
/// the games and the graphics layers stay. Wine must be stopped first. The old engine goes to the Trash.
public func replaceEngine(_ wrapper: URL, archive: URL, remove: (URL) throws -> Void = moveToTrash,
                          say: (String) -> Void = { print($0) }) throws {
    let fm = FileManager.default
    let support = wrapper / "Contents/SharedSupport"
    let work = support / "wine.macwin-new"
    try? fm.removeItem(at: work)
    try fm.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: work) }
    say("Unpacking the tested Wine engine…")
    let untar = run(["/usr/bin/tar", "-xJf", archive.path, "-C", work.path])
    guard untar.status == 0, (work / "wswine.bundle/bin/wine").exists else {
        throw MacWinError("Couldn't unpack \(archive.lastPathComponent): \(untar.output)")
    }
    say("Putting the new Wine engine in place…")
    try remove(support / "wine")
    try fm.moveItem(at: work / "wswine.bundle", to: support / "wine")
}

/// Where Fresh Setup keeps the Windows Steam install (sign-in and games) while it rebuilds everything else.
/// Setup moves it back in; if a Fresh Setup stops partway, the next Setup still finds it here.
public func keptWindowsSteam(_ paths: AppPaths) -> URL { paths.appSupport / "kept-windows-steam" }

/// Where Uninstall puts Steam games someone chose to keep. A later Setup moves them back in.
public func keptGamesFolder() -> URL { URL(fileURLWithPath: NSHomeDirectory()) / "MacWin Steam Games" }

/// Move to the Trash, so it can be put back. Tests pass a plain delete instead.
public func moveToTrash(_ url: URL) throws {
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
}

/// Fresh Setup, before Setup runs again: stop Wine, set the Windows Steam install aside (unless it should be
/// reinstalled too), and move the wrapper and Sikarugir's files to the Trash. Returns the wrapper's name, so
/// Setup rebuilds it in the same place.
public func prepareFreshSetup(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), keepSteam: Bool,
                              files: URL = sikarugirFiles, remove: (URL) throws -> Void = moveToTrash,
                              say: (String) -> Void = { print($0) }) throws -> String {
    let wrapper = try readPrefixRecord(prefixPath(prefixID, paths))?.wrapperPath
    say("Stopping Steam and Wine…")
    _ = try? stopPrefix(prefixID, paths: paths, wait: 2)
    if let wrapper, wrapper.exists {
        let prefix = sikarugirPrefixPath(wrapper)
        if keepSteam, prefixBuilt(prefix) {
            let kept = keptWindowsSteam(paths)
            guard !kept.exists else {
                throw MacWinError("A Windows Steam install from an earlier Fresh Setup is still waiting at \(kept.path). Run Setup to put it back first.")
            }
            say("Setting your Windows Steam, sign-in and games aside…")
            try FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: prefix, to: kept)
        }
        say("Moving the old wrapper to the Trash…")
        try remove(wrapper)
    }
    say("Moving Sikarugir's old files to the Trash…")
    try remove(files / "Template")
    try remove(files / "Engines")
    return wrapper?.deletingPathExtension().lastPathComponent ?? "MacWin Steam"
}

/// During Setup, right after the wrapper is built: put back a Windows Steam install that Fresh Setup set aside.
func restoreKeptWindowsSteam(into app: URL, paths: AppPaths) throws -> Bool {
    let kept = keptWindowsSteam(paths), prefix = sikarugirPrefixPath(app)
    guard kept.exists, !prefixBuilt(prefix) else { return false }
    try? FileManager.default.removeItem(at: prefix)  // the template's empty prefix
    try FileManager.default.moveItem(at: kept, to: prefix)
    return true
}

/// After Steam is installed: move back games that Uninstall kept in ~/MacWin Steam Games.
func restoreKeptGames(into prefix: URL, from kept: URL = keptGamesFolder()) throws -> Int {
    guard kept.exists, let steam = findWindowsSteam(prefix)?.deletingLastPathComponent() else { return 0 }
    let fm = FileManager.default
    let steamapps = steam / "steamapps"
    try fm.createDirectory(at: steamapps / "common", withIntermediateDirectories: true)
    var moved = 0
    for name in (try? fm.contentsOfDirectory(atPath: kept.path)) ?? [] where name.hasPrefix("appmanifest_") {
        let target = steamapps / name
        if !target.exists { try fm.moveItem(at: kept / name, to: target); moved += 1 }
    }
    for name in (try? fm.contentsOfDirectory(atPath: (kept / "common").path)) ?? [] {
        let target = steamapps / "common" / name
        if !target.exists { try fm.moveItem(at: kept / "common" / name, to: target) }
    }
    if ((try? fm.contentsOfDirectory(atPath: (kept / "common").path)) ?? []).isEmpty {
        try? fm.removeItem(at: kept / "common")
    }
    if ((try? fm.contentsOfDirectory(atPath: kept.path)) ?? []).isEmpty { try? fm.removeItem(at: kept) }
    return moved
}

/// Everything MacWin added to this Mac, for Uninstall and for the files list.
public struct MacWinPlace: Equatable {
    public let title: String
    public let detail: String
    public let url: URL
}

public func macwinPlaces(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), app: URL? = nil) -> [MacWinPlace] {
    var places: [MacWinPlace] = []
    if let wrapper = try? wrapperPath(prefixID, paths), wrapper.exists {
        let v = wrapperVersions(wrapper)
        places.append(MacWinPlace(title: "Windows Steam wrapper", detail: "Sikarugir template \(v.template ?? "?"): Wine, Steam and your games", url: wrapper))
        let prefix = sikarugirPrefixPath(wrapper)
        if let steam = findWindowsSteam(prefix)?.deletingLastPathComponent() {
            places.append(MacWinPlace(title: "Your Steam games", detail: "Inside the wrapper", url: steam / "steamapps/common"))
        }
        places.append(MacWinPlace(title: "Wine engine", detail: v.engine.map(shortEngine) ?? "unknown version", url: wrapper / "Contents/SharedSupport/wine"))
        places.append(MacWinPlace(title: "Graphics layers", detail: "D3DMetal \(v.d3dmetal ?? "missing"), DXMT, DXVK", url: wrapper / "Contents/Frameworks/renderer"))
    }
    places.append(MacWinPlace(title: "Sikarugir's files", detail: "The template and Wine engine Setup builds from", url: sikarugirFiles))
    places.append(MacWinPlace(title: "MacWin's data", detail: "Your Game Settings and Steam's installer", url: paths.appSupport))
    places.append(MacWinPlace(title: "Logs", detail: "What happened when games and Steam started", url: paths.logs))
    if keptGamesFolder().exists { places.append(MacWinPlace(title: "Kept Steam games", detail: "From an earlier uninstall", url: keptGamesFolder())) }
    if let app { places.append(MacWinPlace(title: "MacWin", detail: "The app", url: app)) }
    return places.filter { $0.url.exists }
}

/// Remove MacWin's files. With keepGames, Steam's games and their install records move to ~/MacWin Steam Games
/// first. Everything else goes to the Trash. (The app removes itself afterwards.) Returns where games went.
@discardableResult
public func uninstallMacWin(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), keepGames: Bool,
                            keptGames: URL = keptGamesFolder(), files: URL = sikarugirFiles, wrappers: URL = wrappersDir,
                            remove: (URL) throws -> Void = moveToTrash, say: (String) -> Void = { print($0) }) throws -> URL? {
    let fm = FileManager.default
    let wrapper = try? wrapperPath(prefixID, paths)
    say("Stopping Steam and Wine…")
    _ = try? stopPrefix(prefixID, paths: paths, wait: 2)
    var keptAt: URL?
    if keepGames, let wrapper, let steam = findWindowsSteam(sikarugirPrefixPath(wrapper))?.deletingLastPathComponent() {
        let steamapps = steam / "steamapps"
        let kept = keptGames
        try fm.createDirectory(at: kept / "common", withIntermediateDirectories: true)
        say("Moving your Steam games to \(kept.lastPathComponent)…")
        for name in (try? fm.contentsOfDirectory(atPath: steamapps.path)) ?? [] where name.hasPrefix("appmanifest_") {
            if !(kept / name).exists { try fm.moveItem(at: steamapps / name, to: kept / name) }
        }
        for name in (try? fm.contentsOfDirectory(atPath: (steamapps / "common").path)) ?? [] {
            if !(kept / "common" / name).exists { try fm.moveItem(at: steamapps / "common" / name, to: kept / "common" / name) }
        }
        keptAt = kept
    }
    say("Moving MacWin's files to the Trash…")
    if let wrapper { try remove(wrapper) }
    try remove(files / "Template")
    try remove(files / "Engines")
    try remove(paths.appSupport)
    try remove(paths.logs)
    if ((try? fm.contentsOfDirectory(atPath: wrappers.path)) ?? ["x"]).filter({ $0 != ".DS_Store" }).isEmpty { try? remove(wrappers) }
    return keptAt
}

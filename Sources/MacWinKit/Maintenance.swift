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

/// What starting a wrapper's Wine engine showed: its version when it runs, or what's wrong with it.
public struct EngineCheck: Equatable {
    public let version: String?   // what `wine --version` says, such as "wine-10.0 (Sikarugir)"
    public let problem: String?
}

/// Check the Wine engine inside a wrapper: its programs and core libraries are there and not empty, and it
/// starts. (Its version against the tested one is compared separately, in WrapperVersions.)
public func checkEngine(_ wrapper: URL, run runWine: ([String]) -> RunResult = { run($0, timeout: 30) }) -> EngineCheck {
    let wine = wrapper / "Contents/SharedSupport/wine"
    let needed = ["bin/wine", "bin/wineserver", "lib/wine/x86_64-unix/ntdll.so", "lib/wine/x86_64-unix/win32u.so",
                  "lib/wine/x86_64-windows/ntdll.dll", "lib/wine/x86_64-windows/kernel32.dll"]
    let broken = needed.filter { fileSize(wine / $0) <= 0 }
    if !broken.isEmpty {
        return EngineCheck(version: nil, problem: "Missing or empty: " + broken.map { ($0 as NSString).lastPathComponent }.joined(separator: ", "))
    }
    guard FileManager.default.isExecutableFile(atPath: (wine / "bin/wine").path) else {
        return EngineCheck(version: nil, problem: "The wine program can't run (not executable)")
    }
    let result = runWine(["/usr/bin/arch", "-x86_64", (wine / "bin/wine").path, "--version"])
    let answer = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard result.status == 0, answer.hasPrefix("wine-") else {
        return EngineCheck(version: nil, problem: "Wine didn't start: " + (answer.isEmpty ? "exit code \(result.status)" : String(answer.prefix(120))))
    }
    return EngineCheck(version: answer, problem: nil)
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
/// Usually in MacWin's Application Support folder. For a wrapper on another drive it stays on that drive,
/// next to the wrapper, since the games may not fit on the Mac's own disk; a note in Application Support
/// records where. Setup moves it back in; if a Fresh Setup stops partway, the next Setup still finds it.
public func keptWindowsSteam(_ paths: AppPaths) -> URL {
    keptOnWrappersDrive(paths) ?? keptInSupport(paths)
}

private func keptInSupport(_ paths: AppPaths) -> URL { paths.appSupport / "kept-windows-steam" }

/// The folder Fresh Setup kept Windows Steam in on the wrapper's own drive, if it did. Setup rebuilds the
/// wrapper in that folder, so putting Steam back is a rename rather than a copy onto the Mac's disk.
public func keptOnWrappersDrive(_ paths: AppPaths) -> URL? {
    guard let path = try? String(contentsOf: keptNote(paths), encoding: .utf8) else { return nil }
    let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : URL(fileURLWithPath: trimmed)
}

private func keptNote(_ paths: AppPaths) -> URL { paths.appSupport / "kept-windows-steam-location" }

/// Whether two places are on one disk, so moving between them is a rename. A place that doesn't exist yet
/// counts as being on its nearest existing parent's disk.
func onSameDisk(_ a: URL, _ b: URL) -> Bool {
    func volume(_ url: URL) -> NSObject? {
        var url = url
        while !url.exists, url.pathComponents.count > 1 { url = url.deletingLastPathComponent() }
        return try? url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
    }
    guard let first = volume(a), let second = volume(b) else { return false }
    return first.isEqual(second)
}

/// Set a wrapper's Windows Steam install aside for Fresh Setup, on the wrapper's own drive.
func keepWindowsSteam(_ prefix: URL, of wrapper: URL, paths: AppPaths, sameDisk: Bool? = nil) throws {
    let folder = wrapper.deletingLastPathComponent()
    guard !(sameDisk ?? onSameDisk(folder, paths.appSupport)) else {
        return try moveWhole(prefix, to: keptInSupport(paths))
    }
    let kept = folder / "MacWin kept Windows Steam"
    // The note goes first: if the move then stops, nothing is left that MacWin can't find again.
    try FileManager.default.createDirectory(at: paths.appSupport, withIntermediateDirectories: true)
    try kept.path.write(to: keptNote(paths), atomically: true, encoding: .utf8)
    do {
        try moveWhole(prefix, to: kept, sameDisk: true)
    } catch {
        if !kept.exists { try? FileManager.default.removeItem(at: keptNote(paths)) }
        throw error
    }
}

/// Where Uninstall puts Steam games someone chose to keep. A later Setup moves them back in.
public func keptGamesFolder() -> URL { URL(fileURLWithPath: NSHomeDirectory()) / "MacWin Steam Games" }

/// Move to the Trash, so it can be put back. Tests pass a plain delete instead.
public func moveToTrash(_ url: URL) throws {
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
}

/// Fresh Setup, before Setup runs again: stop Wine, set the Windows Steam install aside (unless it should be
/// reinstalled too), and move the wrapper and Sikarugir's files to the Trash. `replacement` holds the new
/// tested files, downloaded and checked before anything was removed (see `downloadFreshTestedFiles`); they go
/// where the old ones were. Returns the wrapper's name, so Setup rebuilds it in the same place.
public func prepareFreshSetup(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), keepSteam: Bool,
                              files: URL = sikarugirFiles, replacement: URL? = nil, remove: (URL) throws -> Void = moveToTrash,
                              say: (String) -> Void = { print($0) }) throws -> String {
    let wrapper = try readPrefixRecord(prefixPath(prefixID, paths))?.wrapperPath
    if let wrapper { try requireConnected(wrapper) }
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
            try keepWindowsSteam(prefix, of: wrapper, paths: paths)
        }
        say("Moving the old wrapper to the Trash…")
        try remove(wrapper)
    }
    say("Moving MacWin's copy of Sikarugir's files to the Trash…")
    try removeTestedFiles(files, remove: remove)
    if let replacement {
        for (new, old) in zip([testedFiles(replacement).template, testedFiles(replacement).engine], [testedFiles(files).template, testedFiles(files).engine]) {
            try FileManager.default.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: new, to: old)
        }
        try? FileManager.default.removeItem(at: replacement)
    }
    return wrapper?.deletingPathExtension().lastPathComponent ?? "MacWin Steam"
}

/// Move a Windows Steam install so that a failure never leaves half of it at `destination`. On one disk
/// this is a rename. Between disks it's copied to a temporary folder first, renamed into place only once
/// complete, and the original deleted only after that; if the copy fails (the disk filled up, the drive
/// was unplugged), the partial copy is deleted and the original is untouched.
func moveWhole(_ source: URL, to destination: URL, sameDisk: Bool? = nil) throws {
    let fm = FileManager.default
    let parent = destination.deletingLastPathComponent()
    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
    if sameDisk ?? onSameDisk(source, parent) {
        try fm.moveItem(at: source, to: destination)
        return
    }
    let partial = parent / (destination.lastPathComponent + ".partial")
    try? fm.removeItem(at: partial)  // left by an earlier copy that stopped; the original was never removed
    do {
        try fm.copyItem(at: source, to: partial)
    } catch {
        try? fm.removeItem(at: partial)
        throw MacWinError("Couldn't move your Windows Steam to \(parent.path) (\(error.localizedDescription)). Nothing was changed: make room there and try again.")
    }
    try fm.moveItem(at: partial, to: destination)
    // The copy is whole, so a failure here mustn't stop the move: what's left goes to the Trash with its wrapper.
    try? fm.removeItem(at: source)
}

/// Remove the tested template and engine MacWin downloaded, and their folders if nothing else is in them.
/// Other templates and engines in Sikarugir's folder belong to Sikarugir or the person, so they stay.
func removeTestedFiles(_ files: URL, remove: (URL) throws -> Void) throws {
    let (template, engine) = testedFiles(files)
    try remove(template)
    try remove(engine)
    removeIfEmpty(files / "Template", remove: remove)
    removeIfEmpty(files / "Engines", remove: remove)
}

/// During Setup, right after the wrapper is built: put back a Windows Steam install that Fresh Setup set aside.
func restoreKeptWindowsSteam(into app: URL, paths: AppPaths) throws -> Bool {
    let kept = keptWindowsSteam(paths), prefix = sikarugirPrefixPath(app)
    guard kept.exists, !prefixBuilt(prefix) else { return false }
    try? FileManager.default.removeItem(at: prefix)  // the template's empty prefix
    try moveWhole(kept, to: prefix)
    try? FileManager.default.removeItem(at: keptNote(paths))
    return true
}

/// Move Steam games between two folders laid out like Steam's `steamapps`: the `appmanifest_*.acf` install
/// records, the game folders in `common/` and workshop items in `workshop/`. Anything already at the
/// destination stays where it is. Returns how many install records moved.
@discardableResult
func moveSteamGames(from source: URL, to destination: URL) throws -> Int {
    let fm = FileManager.default
    func names(_ dir: URL) -> [String] { (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] }
    try fm.createDirectory(at: destination / "common", withIntermediateDirectories: true)
    var moved = 0
    for name in names(source) where name.hasPrefix("appmanifest_") && !(destination / name).exists {
        try fm.moveItem(at: source / name, to: destination / name)
        moved += 1
    }
    for name in names(source / "common") where !(destination / "common" / name).exists {
        try fm.moveItem(at: source / "common" / name, to: destination / "common" / name)
    }
    try mergeMove(from: source / "workshop", to: destination / "workshop")
    return moved
}

/// Where Uninstall keeps saves, inside the kept-games folder: Steam's per-account `userdata` (Steam Cloud's
/// local copies, some games' saves) and the Windows user folders, where most games save (AppData,
/// Documents/My Games, Saved Games).
let keptSteamUserdata = "Saves/Steam userdata", keptWindowsUsers = "Saves/Windows users"

/// Uninstall → Keep My Games: move a prefix's Steam games, workshop items and saves into `kept`.
func keepGamesAndSaves(from prefix: URL, to kept: URL) throws {
    guard let steam = findWindowsSteam(prefix)?.deletingLastPathComponent() else { return }
    try moveSteamGames(from: steam / "steamapps", to: kept)
    try mergeMove(from: steam / "userdata", to: kept / keptSteamUserdata)
    try mergeMove(from: prefix / "drive_c/users", to: kept / keptWindowsUsers)
}

/// Move everything in `source` into `destination`, going into folders both sides have. Anything already at
/// the destination wins and its counterpart stays in `source`. Links are moved as links and never followed:
/// Wine's user folders link to each other, and a followed link could move files from outside the prefix.
func mergeMove(from source: URL, to destination: URL) throws {
    let fm = FileManager.default
    func kind(_ url: URL) -> FileAttributeType? { (try? fm.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType }
    guard kind(source) == .typeDirectory else { return }
    try fm.createDirectory(at: destination, withIntermediateDirectories: true)
    for name in (try? fm.contentsOfDirectory(atPath: source.path)) ?? [] {
        let from = source / name, to = destination / name
        switch (kind(from), kind(to)) {
        case (_, nil): try fm.moveItem(at: from, to: to)
        case (.typeDirectory?, .typeDirectory?): try mergeMove(from: from, to: to)
        case (.typeSymbolicLink?, _): try fm.removeItem(at: from)  // only a link, and the destination has its own
        default: break
        }
    }
    removeIfEmpty(source)
}

/// After Steam is installed: move back the games, workshop items and saves Uninstall kept in ~/MacWin Steam Games.
/// A save the new install already has stays in the kept folder rather than replacing it.
func restoreKeptGames(into prefix: URL, from kept: URL = keptGamesFolder()) throws -> Int {
    guard kept.exists, let steam = findWindowsSteam(prefix)?.deletingLastPathComponent() else { return 0 }
    let moved = try moveSteamGames(from: kept, to: steam / "steamapps")
    try mergeMove(from: kept / keptSteamUserdata, to: steam / "userdata")
    try mergeMove(from: kept / keptWindowsUsers, to: prefix / "drive_c/users")
    for leftover in ["Saves", "common"] { removeIfEmpty(kept / leftover) }
    removeIfEmpty(kept)
    return moved
}

/// Remove a folder only if it can be read and holds nothing but Finder's .DS_Store.
func removeIfEmpty(_ dir: URL, remove: (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }) {
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path),
          names.allSatisfy({ $0 == ".DS_Store" }) else { return }
    try? remove(dir)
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

/// What Uninstall did with the things it doesn't simply trash.
public struct UninstallResult: Equatable {
    /// Where kept Steam games went (~/MacWin Steam Games), if any were moved.
    public let keptGames: URL?
    /// A wrapper MacWin didn't make (attached with Use Existing Wrapper…). It stays, with its Steam and games.
    public let leftWrapper: URL?
}

/// The Windows Steam wrapper MacWin uses, if MacWin's Setup didn't make it. Uninstall leaves such a wrapper,
/// and Sikarugir's files, alone: they're the person's own.
public func customWrapper(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths()) -> URL? {
    guard let wrapper = try? wrapperPath(prefixID, paths), wrapper.exists, !madeBySetup(wrapper) else { return nil }
    return wrapper
}

/// Remove MacWin's files. With keepGames, Steam's games, their install records, workshop items and saves move
/// to ~/MacWin Steam Games first. Everything else goes to the Trash. (The app removes itself afterwards.) A wrapper MacWin didn't make
/// stays where it is, games and all, unless the person chooses `removeCustomWrapper`; Sikarugir's files stay
/// either way, since they came with that wrapper, not from MacWin.
@discardableResult
public func uninstallMacWin(prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), keepGames: Bool,
                            removeCustomWrapper: Bool = false, keptGames: URL = keptGamesFolder(), files: URL = sikarugirFiles, wrappers: URL = wrappersDir,
                            remove: (URL) throws -> Void = moveToTrash, say: (String) -> Void = { print($0) }) throws -> UninstallResult {
    let wrapper = try? wrapperPath(prefixID, paths)
    let custom = customWrapper(prefixID: prefixID, paths: paths)
    say("Stopping Steam and Wine…")
    _ = try? stopPrefix(prefixID, paths: paths, wait: 2)
    var keptAt: URL?
    // Games live in MacWin's wrapper's Steam, or in the Steam install a stopped Fresh Setup set aside.
    let ownWrapper = custom == nil || removeCustomWrapper ? wrapper : nil
    let prefixes = [ownWrapper.map(sikarugirPrefixPath), keptWindowsSteam(paths)].compactMap { $0 }
        .filter { findWindowsSteam($0) != nil }
    if keepGames, !prefixes.isEmpty {
        say("Moving your Steam games and saves to \(keptGames.lastPathComponent)…")
        for prefix in prefixes { try keepGamesAndSaves(from: prefix, to: keptGames) }
        keptAt = keptGames
    }
    say("Moving MacWin's files to the Trash…")
    if let ownWrapper { try remove(ownWrapper) }
    if let kept = keptOnWrappersDrive(paths) { try remove(kept) }  // one kept in Application Support goes with it below
    if custom == nil { try removeTestedFiles(files, remove: remove) }
    try remove(paths.appSupport)
    try remove(paths.logs)
    removeIfEmpty(wrappers, remove: remove)  // ~/Applications/Sikarugir, if MacWin's wrapper was all it held
    return UninstallResult(keptGames: keptAt, leftWrapper: removeCustomWrapper ? nil : custom)
}

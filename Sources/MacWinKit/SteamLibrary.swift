import Foundation

public struct SteamAppManifest: Equatable {
    public let appID: Int
    public let name: String
    public let installDir: String
    public let stateFlags: String
    public let path: URL
    /// When Steam last started the game, if ever.
    public var lastPlayed: Date? = nil
}

public indirect enum ACFValue: Equatable {
    case string(String)
    case object([(String, ACFValue)])

    public static func == (lhs: ACFValue, rhs: ACFValue) -> Bool {
        switch (lhs, rhs) {
        case let (.string(a), .string(b)): return a == b
        case let (.object(a), .object(b)): return a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default: return false
        }
    }

    public subscript(key: String) -> ACFValue? {
        guard case let .object(pairs) = self else { return nil }
        return pairs.last { $0.0 == key }?.1
    }

    public var string: String? { if case let .string(s) = self { return s } else { return nil } }
}

/// Parse Steam's KeyValues text (`.acf` files).
public func parseACF(_ text: String) throws -> ACFValue {
    let tokens = try tokenizeACF(text)
    var index = 0
    func next() throws -> String {
        guard index < tokens.count else { throw MacWinError("Unexpected end of ACF data") }
        defer { index += 1 }
        return tokens[index]
    }
    func value() throws -> ACFValue {
        let token = try next()
        guard token == "{" else { return .string(token) }
        var pairs: [(String, ACFValue)] = []
        while true {
            guard index < tokens.count else { throw MacWinError("Unexpected end of ACF data") }
            if tokens[index] == "}" { index += 1; return .object(pairs) }
            let key = try next()
            pairs.append((key, try value()))
        }
    }
    var result: [(String, ACFValue)] = []
    while index < tokens.count {
        let key = try next()
        result.append((key, try value()))
    }
    return .object(result)
}

func tokenizeACF(_ text: String) throws -> [String] {
    var tokens: [String] = []
    var chars = Array(text)[...]
    while let char = chars.first {
        if char.isWhitespace { chars = chars.dropFirst(); continue }
        if char == "{" || char == "}" { tokens.append(String(char)); chars = chars.dropFirst(); continue }
        guard char == "\"" else { throw MacWinError("Unexpected character in ACF data: '\(char)'") }
        chars = chars.dropFirst()
        var value = ""
        var closed = false
        while let c = chars.first {
            chars = chars.dropFirst()
            if c == "\\" {
                guard let escaped = chars.first else { throw MacWinError("Unexpected escape at end of ACF string") }
                value.append(escaped)
                chars = chars.dropFirst()
            } else if c == "\"" {
                closed = true
                break
            } else {
                value.append(c)
            }
        }
        guard closed else { throw MacWinError("Unterminated ACF string") }
        tokens.append(value)
    }
    return tokens
}

public func loadAppManifest(_ url: URL) throws -> SteamAppManifest {
    guard let text = readText(url) else { throw MacWinError("\(url.path): cannot read") }
    guard let state = try parseACF(text)["AppState"], case .object = state else {
        throw MacWinError("\(url.path): missing AppState object")
    }
    return SteamAppManifest(
        appID: Int(state["appid"]?.string ?? "0") ?? 0,
        name: state["name"]?.string ?? "",
        installDir: state["installdir"]?.string ?? "",
        stateFlags: state["StateFlags"]?.string ?? "",
        path: url,
        lastPlayed: state["LastPlayed"]?.string.flatMap(TimeInterval.init).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
    )
}

public struct SteamAppStatus: Equatable {
    public let appID: Int
    public let manifest: SteamAppManifest?
    public var installed: Bool { manifest != nil }

    /// The game's folder, from its manifest: `steamapps/common/<installdir>`.
    public var installDir: URL? {
        guard let manifest, !manifest.installDir.isEmpty else { return nil }
        return manifest.path.deletingLastPathComponent() / "common" / manifest.installDir
    }
}

public func steamappsPaths(_ prefix: URL) -> [URL] {
    [prefix / "drive_c/Program Files (x86)/Steam/steamapps", prefix / "drive_c/Program Files/Steam/steamapps"]
}

public func appStatus(prefix: URL, appID: Int) throws -> SteamAppStatus {
    for steamapps in steamappsPaths(prefix) {
        let candidate = steamapps / "appmanifest_\(appID).acf"
        if candidate.exists { return SteamAppStatus(appID: appID, manifest: try loadAppManifest(candidate)) }
    }
    return SteamAppStatus(appID: appID, manifest: nil)
}

/// The Mac Steam client's folders, if any (used only by `doctor`).
public func findSteamRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
    [home / "Library/Application Support/Steam", home / ".steam/steam", home / ".local/share/Steam"].filter(\.exists)
}

public func formatSteamApps(prefixID: String, prefix: URL, profiles: [GameProfile]) throws -> String {
    var lines = ["Steam apps: \(prefixID)", String(repeating: "=", count: 12 + prefixID.count)]
    if profiles.isEmpty { lines.append("No profiles found."); return lines.joined(separator: "\n") }
    for profile in profiles {
        lines += ["", profile.name, "Profile: \(profile.id)"]
        for (role, id) in profile.steamAppIDs {
            let status = try appStatus(prefix: prefix, appID: id)
            lines.append("\(role) (\(id)): \(status.installed ? "installed" : "missing")")
            if let manifest = status.manifest {
                lines += ["  Name: \(manifest.name)", "  Install dir: \(manifest.installDir)"]
            }
        }
    }
    return lines.joined(separator: "\n")
}

/// Every game installed in the prefix's Windows Steam, minus Steam's own runtime packages.
public func installedGames(prefix: URL) -> [SteamAppManifest] {
    let tools: Set<Int> = [228980]  // Steamworks Common Redistributables
    return steamappsPaths(prefix).flatMap { dir in
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasPrefix("appmanifest_") && $0.hasSuffix(".acf") }.sorted()
            .compactMap { try? loadAppManifest(dir / $0) }
    }.filter { !tools.contains($0.appID) }
}

public enum Artwork: String {
    case cover = "library_600x900.jpg|library_capsule.jpg"
    case hero = "library_hero.jpg"
    case logo = "logo.png"
}

/// Artwork Windows Steam already cached for a game. Local files only; nothing is downloaded.
public func artwork(prefix: URL, appID: Int, _ kind: Artwork) -> URL? {
    let dir = prefix / "drive_c/Program Files (x86)/Steam/appcache/librarycache/\(appID)"
    let names = kind.rawValue.split(separator: "|").map(String.init)
    guard let files = FileManager.default.enumerator(atPath: dir.path)?.allObjects as? [String] else { return nil }
    for name in names {
        if let match = files.first(where: { ($0 as NSString).lastPathComponent == name }) { return dir / match }
    }
    return nil
}

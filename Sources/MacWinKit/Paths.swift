import Foundation

public let version = "0.2.0.dev0"
public let defaultPrefixID = "steam-main"

public struct AppPaths: Equatable {
    public let appSupport: URL
    public let prefixes: URL
    public let logs: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        appSupport = home / "Library/Application Support/MacWin"
        prefixes = appSupport / "prefixes"
        logs = home / "Library/Logs/MacWin"
    }
}

public let profileDirEnv = "MACWIN_PROFILE_DIR"
let legacyProfileDirEnv = "MACGAMEBRIDGE_PROFILE_DIR"  // Remove after 0.2.

/// Where the game profiles live: an override, the app bundle, or the source checkout.
public func profileDir() -> URL {
    let env = ProcessInfo.processInfo.environment
    if let configured = env[profileDirEnv] ?? env[legacyProfileDirEnv], !configured.isEmpty {
        return URL(fileURLWithPath: (configured as NSString).expandingTildeInPath)
    }
    var candidates: [URL] = []
    if let resources = Bundle.main.resourceURL { candidates.append(resources / "profiles") }
    // The CLI lives in MacWin.app/Contents/Helpers and may be reached through a symlink.
    if let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() {
        candidates.append(executable.deletingLastPathComponent().deletingLastPathComponent() / "Resources/profiles")
    }
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    candidates += [repo / "profiles", repo / "src/macwin/data/profiles"]
    return candidates.first { dir in
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).contains { $0.hasSuffix(".json") }
    } ?? candidates[0]
}

import Darwin
import Foundation

/// A game's settings as a person chooses them in Game Settings. MacWin turns this into a valid profile,
/// so nobody has to write JSON by hand.
public struct ProfileDraft: Equatable {
    public enum Result: String, CaseIterable {
        case notTested = "Untested", works = "Works", worksWithTip = "Works with a tip", broken = "Doesn't work"

        var rating: String {
            switch self {
            case .notTested: return "experimental"
            case .works: return "works"
            case .worksWithTip: return "tweaks-required"
            case .broken: return "broken"
            }
        }
    }

    public var id: String
    public var name: String
    public var appIDs: [(String, Int)]
    /// Path of the program inside the game folder, or nil to start the game through Steam.
    public var program: String?
    /// d3dmetal, dxmt, dxvk, or nil for Wine's built-in graphics.
    public var renderer: String?
    public var arguments: String
    public var tip: String
    public var result: Result
    /// Steam's in-game overlay (Shift+Tab). Off blocks it from loading into the game, which can fix
    /// mouse or keyboard trouble under Wine; Steam's own window still works for invites.
    public var steamOverlay: Bool
    /// Metal's frame-rate overlay (MTL_HUD_ENABLED=1).
    public var fpsOverlay: Bool
    /// The overlay in the top-left corner (MTL_HUD_ALIGNMENT=topleft) instead of Metal's default, top right.
    public var fpsTopLeft: Bool
    /// Full Retina resolution: sharper, slower; some games then show small menus.
    public var retina: Bool
    var env: JSONValue?
    var fixes: [JSONValue]

    public static func == (a: ProfileDraft, b: ProfileDraft) -> Bool {
        a.id == b.id && a.name == b.name && a.appIDs.elementsEqual(b.appIDs, by: { $0 == $1 }) && a.program == b.program
            && a.renderer == b.renderer && a.arguments == b.arguments && a.tip == b.tip && a.result == b.result
            && a.steamOverlay == b.steamOverlay && a.fpsOverlay == b.fpsOverlay && a.fpsTopLeft == b.fpsTopLeft && a.retina == b.retina
    }

    /// Settings for a game MacWin has no profile for yet: start its program with D3DMetal, which most games need.
    public init(appID: Int, name: String, programs: [String]) {
        self.id = ProfileDraft.makeID(name, appID: appID)
        self.name = name
        self.appIDs = [("game", appID)]
        self.program = programs.first
        self.renderer = "d3dmetal"
        self.arguments = ""
        self.tip = ""
        self.result = .notTested
        self.steamOverlay = true
        self.fpsOverlay = false
        self.fpsTopLeft = false
        self.retina = false
        self.env = nil
        self.fixes = []
    }

    /// The current settings of an existing profile.
    public init(_ profile: GameProfile) {
        id = profile.id
        name = profile.name
        appIDs = profile.steamAppIDs
        program = profile.defaultExecutable
        renderer = profile.renderer
        arguments = profile.launchArguments.joined(separator: " ")
        tip = profile.notes.first ?? ""
        switch profile.status?["rating"]?.string {
        case "works": result = .works
        case "tweaks-required": result = tip.isEmpty ? .works : .worksWithTip
        case "broken": result = .broken
        default: result = .notTested
        }
        env = profile.launch?["env"]
        steamOverlay = !overlayBlocked(profile.env["WINEDLLOVERRIDES"])
        fpsOverlay = profile.fpsOverlay
        fpsTopLeft = profile.fpsTopLeft
        retina = profile.retina
        fixes = profile.fixes
    }

    /// "Lethal Company" → lethal-company, "R.E.P.O." → repo.
    public static func makeID(_ name: String, appID: Int) -> String {
        var id = ""
        for c in name.lowercased() {
            if c.isASCII && (c.isLetter || c.isNumber) { id.append(c) }
            else if c == " " || c == "-" || c == "_" || c == ":" { if !id.isEmpty && id.last != "-" { id.append("-") } }
        }
        while id.hasSuffix("-") { id.removeLast() }
        return id.isEmpty ? "steam-\(appID)" : id
    }

    public func profileJSON(hardware: String = chipName(), date: Date = Date()) -> JSONValue {
        let day = ISO8601DateFormatter.string(from: date, timeZone: .current, formatOptions: [.withFullDate])
        var launch: [(String, JSONValue)] = [("steam_required", .bool(true))]
        if let program { launch.append(("default_executable", .string(program))) }
        let args = arguments.split(separator: " ").map { JSONValue.string(String($0)) }
        if !args.isEmpty { launch.append(("arguments", .array(args))) }
        if let renderer { launch.append(("renderer", .string(renderer))) }
        if let env = launchEnv() { launch.append(("env", env)) }
        if retina { launch.append(("retina", .bool(true))) }
        var pairs: [(String, JSONValue)] = [
            ("id", .string(id)), ("name", .string(name)),
            ("steam_app_ids", .object(appIDs.map { ($0.0, .int($0.1)) })),
            ("platform_status", .object([("native_macos", .bool(false)), ("listed_windows_requirement", .string("Windows 10 64-bit"))])),
            ("compatibility", .object([("preferred_backend", .string("sikarugir")), ("graphics", .array(renderer.map { [.string($0)] } ?? []))])),
            ("status", .object([("rating", .string(result.rating)), ("tested_on", .string(day)), ("hardware", .string(hardware))])),
            ("risk_notes", .array(tip.isEmpty ? [] : [.string(tip)])),
            ("launch", .object(launch)),
        ]
        if !fixes.isEmpty { pairs.append(("fixes", .array(fixes))) }
        return .object(pairs)
    }

    /// The profile's env with the overlay setting applied, keeping any other variables it had.
    func launchEnv() -> JSONValue? {
        var pairs = env?.objectPairs ?? []
        let existing = pairs.first { $0.0 == "WINEDLLOVERRIDES" }?.1.string
        pairs.removeAll { ["WINEDLLOVERRIDES", "MTL_HUD_ENABLED", "MTL_HUD_ALIGNMENT"].contains($0.0) }
        if fpsOverlay { pairs.append(("MTL_HUD_ENABLED", .string("1"))) }
        if fpsOverlay && fpsTopLeft { pairs.append(("MTL_HUD_ALIGNMENT", .string("topleft"))) }
        let overrides = withOverlay(existing, blocked: !steamOverlay)
        if !overrides.isEmpty { pairs.append(("WINEDLLOVERRIDES", .string(overrides))) }
        return pairs.isEmpty ? nil : .object(pairs)
    }

    /// Write the profile into your profiles folder, checked the same way MacWin checks every profile.
    @discardableResult
    public func save(to dir: URL = userProfileDir()) throws -> URL {
        let json = profileJSON()
        try validateProfileData(json, "\(id).json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir / "\(id).json"
        try writeText(json.dumps(sortKeys: false) + "\n", to: url)
        return url
    }

    /// The GitHub "Game profile" form, filled in. The person only reviews it and clicks Submit.
    public func shareURL(macOS: String = macOSVersion()) -> URL {
        let start = program.map { "Starts `\($0)` directly" } ?? "Starts through Steam"
        let graphics = renderer.map { "graphics: \($0)" } ?? "graphics: Wine's default"
        let args = (arguments.isEmpty ? "" : ", launch options: `\(arguments)`") + (steamOverlay ? "" : ", Steam overlay off") + (retina ? ", Retina on" : "")
        let fields: [(String, String)] = [
            ("template", "game_profile.yml"),
            ("title", "[Profile] \(name)"),
            ("game", "\(name), \(appIDs.first?.1 ?? 0)"),
            ("profile", profileJSON().dumps(sortKeys: false)),
            ("settings", "\(start), \(graphics)\(args).\(tip.isEmpty ? "" : " Tip: \(tip)")"),
            ("tested", "\(chipName()), macOS \(macOS). Result: \(result.rawValue). Played for: "),
        ]
        var components = URLComponents(string: "https://github.com/Framor81/MacWin/issues/new")!
        components.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components.formURL
    }
}

/// The Mac's chip, such as "Apple M4".
public func chipName() -> String {
    var size = 0
    sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
    var buffer = [CChar](repeating: 0, count: max(size, 1))
    sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
    let name = String(cString: buffer)
    return name.isEmpty ? "Apple Silicon" : name
}

/// The programs in a game folder, best guess first: a Unity game's exe (it sits next to `<Name>_Data`),
/// then an Unreal game's `*-Win64-Shipping.exe`, then the rest, shallowest first.
public func findPrograms(in gameDir: URL) -> [String] {
    let skip = ["crash", "redist", "setup", "install", "launcher", "unins", "helper", "editor", "uploader", "extractor", "dxsetup"]
    let skipDirs: Set<String> = ["tools", "_commonredist", "redist", "__installer", "engine"]
    guard let walker = FileManager.default.enumerator(atPath: gameDir.path) else { return [] }
    var found: [(rank: Int, depth: Int, path: String)] = []
    while let rel = walker.nextObject() as? String {
        let parts = rel.split(separator: "/").map { $0.lowercased() }
        if parts.count > 5 || parts.dropLast().contains(where: skipDirs.contains) {
            if parts.count > 5 { walker.skipDescendants() }
            continue
        }
        let file = parts.last ?? ""
        guard file.hasSuffix(".exe"), !skip.contains(where: file.contains) else { continue }
        let stem = String((rel as NSString).lastPathComponent.dropLast(4))
        let dataDir = gameDir / ((rel as NSString).deletingLastPathComponent) / "\(stem)_Data"
        let rank = dataDir.isDirectory ? 0 : file.hasSuffix("-win64-shipping.exe") ? 1 : 2
        found.append((rank, parts.count, rel))
    }
    return found.sorted { ($0.rank, $0.depth, $0.path) < ($1.rank, $1.depth, $1.path) }.map(\.path)
}

/// Wine DLL override that keeps Steam's overlay out of a game.
let overlayOverride = "gameoverlayrenderer,gameoverlayrenderer64=d"

func overlayBlocked(_ overrides: String?) -> Bool {
    (overrides ?? "").split(separator: ";").contains { $0.trimmingCharacters(in: .whitespaces) == overlayOverride }
}

/// Add or remove the overlay override in a WINEDLLOVERRIDES value, leaving other overrides alone.
func withOverlay(_ overrides: String?, blocked: Bool) -> String {
    var parts = (overrides ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty && $0 != overlayOverride }
    if blocked { parts.append(overlayOverride) }
    return parts.joined(separator: ";")
}

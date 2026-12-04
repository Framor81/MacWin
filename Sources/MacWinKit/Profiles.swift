import Foundation

let fixFields = [("ini-set", ["file", "key", "value"]), ("copy-files", ["from", "to", "files"])]
let fixPathFields = ["file", "from", "to"]
let placeholders: Set<String> = ["{game}", "{prefix}", "{wrapper}", "{documents}"]

public struct GameProfile {
    public let id: String
    public let name: String
    public let steamAppIDs: [(String, Int)]
    public let nativeMacOS: Bool
    public let listedWindowsRequirement: String
    public let preferredBackend: String
    public let graphics: [JSONValue]
    public let riskNotes: [JSONValue]
    public let status: JSONValue?
    public let launch: JSONValue?
    public let fixes: [JSONValue]

    public func appID(_ role: String) -> Int? { steamAppIDs.first { $0.0 == role }?.1 }

    /// The app launched: `base_game`, else `game`, else the first id.
    public var primaryAppID: Int { appID("base_game") ?? appID("game") ?? steamAppIDs[0].1 }

    func launchValue(_ key: String) -> JSONValue? { launch?[key] }
    public var renderer: String? { launchValue("renderer")?.string.flatMap { $0.isEmpty ? nil : $0 } }
    public var defaultExecutable: String? { launchValue("default_executable")?.string.flatMap { $0.isEmpty ? nil : $0 } }
    public var launchArguments: [String] { launchValue("arguments")?.array?.compactMap(\.string) ?? [] }
    public var steamRequired: Bool { launchValue("steam_required")?.truthy ?? true }

    /// Extra environment variables a profile sets, such as WINEDLLOVERRIDES.
    public var env: Env {
        Env((launchValue("env")?.objectPairs ?? []).map { key, value in
            switch value {
            case let .string(s): return (key, s)
            case let .bool(b): return (key, b ? "True" : "False")
            default: return (key, value.dumps())
            }
        })
    }

    public func toJSON() -> String {
        JSONValue.object([
            ("fixes", .array(fixes)), ("graphics", .array(graphics)), ("id", .string(id)),
            ("launch", launch ?? .null), ("listed_windows_requirement", .string(listedWindowsRequirement)),
            ("name", .string(name)), ("native_macos", .bool(nativeMacOS)), ("preferred_backend", .string(preferredBackend)),
            ("risk_notes", .array(riskNotes)), ("status", status ?? .null),
            ("steam_app_ids", .object(steamAppIDs.map { ($0.0, .int($0.1)) })),
        ]).dumps()
    }
}

public func loadProfileFile(_ url: URL) throws -> GameProfile {
    let data: JSONValue
    do {
        data = try JSONValue.parse(Data(contentsOf: url))
    } catch {
        throw MacWinError("\(url.path): this isn't valid JSON (\(error)). Check for a missing comma, quote or bracket.")
    }
    try validateProfileData(data, url.path)
    let platform = data["platform_status"]!
    let compatibility = data["compatibility"]!
    let ids = data["steam_app_ids"]!.objectPairs!.map { ($0.0, $0.1.int!) }
    return GameProfile(
        id: data["id"]!.string ?? "",
        name: data["name"]!.string ?? "",
        steamAppIDs: ids,
        nativeMacOS: platform["native_macos"]!.truthy,
        listedWindowsRequirement: platform["listed_windows_requirement"]!.string ?? "",
        preferredBackend: compatibility["preferred_backend"]!.string ?? "",
        graphics: compatibility["graphics"]!.array ?? [],
        riskNotes: data["risk_notes"]?.array ?? [],
        status: data["status"],
        launch: data["launch"],
        fixes: data["fixes"]?.array ?? []
    )
}

/// Load every profile in one folder, stopping at the first invalid file (used for the built-in set and tests).
public func loadProfiles(from directory: URL) throws -> [GameProfile] {
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
    return try names.filter { $0.hasSuffix(".json") }.sorted().map { try loadProfileFile(directory / $0) }
}

/// Where your own profiles go: ~/Library/Application Support/MacWin/profiles.
public func userProfileDir(_ paths: AppPaths = AppPaths()) -> URL { paths.appSupport / "profiles" }

public struct ProfileProblem: Equatable {
    public let file: String
    public let message: String
}

/// The built-in profiles plus your own. A profile of yours with the same id replaces the built-in one.
/// A file that can't be loaded is skipped and reported, so one typo never hides the other games.
public func loadAllProfiles(builtIn: URL = profileDir(), user: URL? = userProfileDir()) -> (profiles: [GameProfile], problems: [ProfileProblem]) {
    var byID: [String: GameProfile] = [:]
    var problems: [ProfileProblem] = []
    for dir in [builtIn] + (user.map { [$0] } ?? []) {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        for name in names {
            do {
                let profile = try loadProfileFile(dir / name)
                byID[profile.id] = profile
            } catch {
                problems.append(ProfileProblem(file: name, message: "\(error)".replacingOccurrences(of: (dir / name).path + ": ", with: "")))
            }
        }
    }
    return (byID.values.sorted { $0.id < $1.id }, problems)
}

/// Every profile that loads; problems are skipped (see loadAllProfiles to report them).
public func loadProfiles() -> [GameProfile] { loadAllProfiles().profiles }

public func findProfile(_ id: String) throws -> GameProfile {
    let profiles = loadProfiles()
    if let profile = profiles.first(where: { $0.id == id }) { return profile }
    let valid = profiles.isEmpty ? "none" : profiles.map(\.id).joined(separator: ", ")
    throw MacWinError("Unknown profile '\(id)'. Valid profiles: \(valid)")
}

public func validateProfileData(_ data: JSONValue, _ path: String) throws {
    for key in ["id", "name", "steam_app_ids", "platform_status", "compatibility"] where data[key] == nil {
        throw MacWinError("\(path): missing required key '\(key)'")
    }
    guard let ids = data["steam_app_ids"]?.objectPairs, !ids.isEmpty else {
        throw MacWinError("\(path): steam_app_ids must be a non-empty object")
    }
    if ids.contains(where: { $0.1.int == nil }) { throw MacWinError("\(path): steam_app_ids must map strings to integers") }
    let platform = data["platform_status"]!
    if platform["native_macos"] == nil { throw MacWinError("\(path): platform_status.native_macos is required") }
    if platform["listed_windows_requirement"] == nil {
        throw MacWinError("\(path): platform_status.listed_windows_requirement is required")
    }
    let compatibility = data["compatibility"]!
    if compatibility["preferred_backend"] == nil { throw MacWinError("\(path): compatibility.preferred_backend is required") }
    if compatibility["graphics"]?.array == nil { throw MacWinError("\(path): compatibility.graphics must be a list") }
    if let launch = data["launch"] {
        guard launch.objectPairs != nil else { throw MacWinError("\(path): launch must be an object when present") }
        if let env = launch["env"], env.objectPairs == nil { throw MacWinError("\(path): launch.env must be an object") }
    }
    for fix in data["fixes"]?.array ?? [] { try validateFix(fix, path) }
}

func validateFix(_ fix: JSONValue, _ path: String) throws {
    for key in ["id", "title", "type"] where (fix[key]?.string ?? "").isEmpty {
        throw MacWinError("\(path): every fix needs a string '\(key)'")
    }
    let name = "\(path): fix '\(fix["id"]!.string!)'"
    let type = fix["type"]!.string!
    guard let fields = fixFields.first(where: { $0.0 == type })?.1 else {
        throw MacWinError("\(name): unknown type '\(type)'. Use one of: \(fixFields.map(\.0).joined(separator: ", "))")
    }
    for key in fields where fix[key] == nil { throw MacWinError("\(name): '\(type)' needs '\(key)'") }
    if type == "copy-files" && (fix["files"]?.array ?? []).isEmpty {
        throw MacWinError("\(name): 'files' must be a non-empty list")
    }
    for key in fixPathFields {
        guard let value = fix[key]?.string else { continue }
        let regex = try! NSRegularExpression(pattern: "\\{[^}]*\\}")
        let ns = value as NSString
        let found = Set(regex.matches(in: value, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) })
        let unknown = found.subtracting(placeholders)
        if !unknown.isEmpty { throw MacWinError("\(name): unknown placeholder \(unknown.sorted().joined(separator: ", "))") }
        if value.contains("{documents}") && !value.hasPrefix("{documents}/") {
            throw MacWinError("\(name): {documents} must start the path")
        }
    }
}

/// A profile for a game MacWin has no profile for: Steam starts it with its own defaults.
public func untestedProfile(appID: Int, name: String) -> GameProfile {
    GameProfile(id: "steam-\(appID)", name: name.isEmpty ? "App \(appID)" : name, steamAppIDs: [("game", appID)],
                nativeMacOS: false, listedWindowsRequirement: "", preferredBackend: "sikarugir", graphics: [], riskNotes: [],
                status: nil, launch: nil, fixes: [])
}

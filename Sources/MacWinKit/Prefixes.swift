import Foundation

public struct PrefixStatus: Equatable {
    public let id: String
    public let path: URL
    public let exists: Bool
    public let steamExe: URL?
    public var ready: Bool { exists && steamExe != nil }
}

/// `macwin-prefix.json`, the same file the Python release reads and writes.
public struct PrefixRecord: Equatable {
    public var id: String
    public var path: URL
    public var createdAt: String
    public var runnerID: String?
    public var purpose: String
    public var wrapperPath: URL?
    public var wrapperPrefixPath: URL?

    public var effectivePath: URL { wrapperPrefixPath ?? path }
}

public func prefixPath(_ id: String, _ paths: AppPaths) -> URL { paths.prefixes / id }
func metadataPath(_ prefix: URL) -> URL { prefix / "macwin-prefix.json" }

public func validatePrefixID(_ id: String) throws {
    if id.isEmpty { throw MacWinError("Prefix id cannot be empty") }
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
    if id.contains(where: { !allowed.contains($0) }) {
        throw MacWinError("Prefix id must use lowercase letters, numbers, and hyphens only")
    }
    if id.hasPrefix("-") || id.hasSuffix("-") || id.contains("--") {
        throw MacWinError("Prefix id cannot start, end, or repeat hyphens")
    }
}

public func findWindowsSteam(_ prefix: URL) -> URL? {
    [prefix / "drive_c/Program Files (x86)/Steam/steam.exe", prefix / "drive_c/Program Files/Steam/steam.exe"].first(where: \.exists)
}

public func sikarugirPrefixPath(_ wrapper: URL) -> URL { wrapper / "Contents/SharedSupport/prefix" }

func findSikarugirWrapper(_ name: String = "MacWin.app") -> URL? {
    let home = FileManager.default.homeDirectoryForCurrentUser
    return [home / "Applications/Sikarugir" / name, home / "Applications" / name, URL(fileURLWithPath: "/Applications") / name]
        .first(where: \.exists)
}

public func readPrefixRecord(_ prefix: URL) throws -> PrefixRecord? {
    let file = metadataPath(prefix)
    guard file.exists else { return nil }
    let data = try JSONValue.parse(Data(contentsOf: file))
    func url(_ key: String) -> URL? { data[key]?.string.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) } }
    return PrefixRecord(
        id: data["id"]?.string ?? "",
        path: url("path") ?? prefix,
        createdAt: data["created_at"]?.string ?? "",
        runnerID: data["runner_id"]?.string,
        purpose: data["purpose"]?.string ?? "windows-steam-prefix",
        wrapperPath: url("wrapper_path"),
        wrapperPrefixPath: url("wrapper_prefix_path")
    )
}

public func writePrefixRecord(_ record: PrefixRecord) throws {
    func optional(_ value: String?) -> JSONValue { value.map(JSONValue.string) ?? .null }
    let json = JSONValue.object([
        ("created_at", .string(record.createdAt)), ("id", .string(record.id)), ("path", .string(record.path.path)),
        ("purpose", .string(record.purpose)), ("runner_id", optional(record.runnerID)),
        ("wrapper_path", optional(record.wrapperPath?.path)), ("wrapper_prefix_path", optional(record.wrapperPrefixPath?.path)),
    ])
    try writeText(json.dumps(), to: metadataPath(record.path))
}

public func prefixStatus(_ id: String = defaultPrefixID, _ paths: AppPaths = AppPaths()) throws -> PrefixStatus {
    let path = prefixPath(id, paths)
    let effective = try readPrefixRecord(path)?.effectivePath ?? path
    return PrefixStatus(id: id, path: effective, exists: effective.exists, steamExe: findWindowsSteam(effective))
}

func utcTimestamp() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: Date()).replacingOccurrences(of: "Z", with: "+00:00")
}

@discardableResult
public func createPrefix(_ id: String = defaultPrefixID, _ paths: AppPaths = AppPaths(), runnerID: String? = nil) throws -> PrefixRecord {
    try validatePrefixID(id)
    let path = prefixPath(id, paths)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    let record = PrefixRecord(id: id, path: path, createdAt: utcTimestamp(), runnerID: runnerID, purpose: "windows-steam-prefix")
    try writePrefixRecord(record)
    return record
}

@discardableResult
public func attachSikarugirWrapper(_ id: String = defaultPrefixID, wrapper: URL? = nil, _ paths: AppPaths = AppPaths()) throws -> PrefixRecord {
    try validatePrefixID(id)
    var record = try readPrefixRecord(prefixPath(id, paths)) ?? createPrefix(id, paths, runnerID: "sikarugir")
    guard let resolved = wrapper ?? findSikarugirWrapper(), resolved.exists else {
        throw MacWinError("Sikarugir wrapper not found. Expected ~/Applications/Sikarugir/MacWin.app")
    }
    record.runnerID = "sikarugir"
    record.wrapperPath = resolved
    record.wrapperPrefixPath = sikarugirPrefixPath(resolved)
    try writePrefixRecord(record)
    return record
}

public func listPrefixRecords(_ paths: AppPaths = AppPaths()) throws -> [PrefixRecord] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: paths.prefixes.path)) ?? []
    return try names.sorted().map { paths.prefixes / $0 }.filter(\.isDirectory).compactMap(readPrefixRecord)
}

public func formatPrefixRecord(_ record: PrefixRecord) -> String {
    [
        "Prefix created: \(record.id)",
        "Path: \(record.path.path)",
        "Metadata: \(metadataPath(record.path).path)",
        "Runner: \(record.runnerID ?? "not selected")",
        "Wrapper: \(record.wrapperPath?.path ?? "not linked")",
        "Wrapper prefix: \(record.wrapperPrefixPath?.path ?? "not linked")",
        "Purpose: \(record.purpose)",
    ].joined(separator: "\n")
}

public func formatPrefixList(_ records: [PrefixRecord]) -> String {
    if records.isEmpty { return "No prefixes recorded." }
    var lines = ["Recorded prefixes", "================="]
    for record in records {
        lines += ["", record.id, "Path: \(record.path.path)", "Created: \(record.createdAt)", "Runner: \(record.runnerID ?? "not selected")"]
        if let wrapper = record.wrapperPath { lines.append("Wrapper: \(wrapper.path)") }
        let effective = record.effectivePath
        let steam = findWindowsSteam(effective)
        lines += [
            "Effective prefix: \(effective.path)",
            "Windows Steam: \(steam != nil ? "found" : "missing")",
            "Ready: \(effective.exists && steam != nil ? "yes" : "no")",
        ]
    }
    return lines.joined(separator: "\n")
}

public func formatPrefixStatus(_ status: PrefixStatus) -> String {
    [
        "Prefix: \(status.id)",
        String(repeating: "=", count: status.id.count + 8),
        "Path: \(status.path.path)",
        "Exists: \(status.exists ? "yes" : "no")",
        "Windows Steam: \(status.steamExe?.path ?? "missing")",
        "Ready: \(status.ready ? "yes" : "no")",
    ].joined(separator: "\n")
}

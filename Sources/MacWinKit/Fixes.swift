import Foundation

/// Apply and undo the fixes a profile declares (see docs/profile-schema.md):
/// - ini-set: set `key=value` in a settings file after backing it up.
/// - copy-files: copy named files into a folder and record a manifest, so undo
///   removes only what was copied.
public struct FixAction {
    public let id: String
    public let title: String
    public let description: String
    public let kind: String
    public let experimental: Bool
    /// A fix found to do harm. Never applied again; MacWin undoes it where it's applied.
    public let retired: Bool
    public let target: URL
    public let backup: URL
    public let available: Bool
    public let applied: Bool
    public let reason: String
    public let spec: JSONValue
    public let source: URL?
}

struct Placeholders {
    let prefix: URL
    let wrapper: URL?
    let game: URL?
}

func placeholderValues(_ profile: GameProfile, _ prefixID: String, _ paths: AppPaths) throws -> Placeholders {
    let prefix = try prefixStatus(prefixID, paths).path
    var game: URL?
    if let id = profile.appID("base_game") ?? profile.appID("game") {
        game = try appStatus(prefix: prefix, appID: id).installDir
    }
    return Placeholders(prefix: prefix, wrapper: try wrapperPath(prefixID, paths), game: game)
}

/// Fill in placeholders. Returns the path, or nil and the reason it can't be found.
func resolvePath(_ template: String, _ values: Placeholders) -> (URL?, String) {
    if template.hasPrefix("{documents}/") {
        let rest = String(template.dropFirst("{documents}/".count))
        let users = values.prefix / "drive_c/users"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: users.path)) ?? []
        // Wine users often symlink to one Documents folder, so compare real paths.
        let matches = Set(names.filter { !$0.hasPrefix(".") }.sorted().map { users / $0 / "Documents" / rest }.filter(\.exists).map { $0.resolvingSymlinksInPath().path })
        if matches.count == 1 { return (URL(fileURLWithPath: matches.first!), "") }
        if !matches.isEmpty { return (nil, "\(rest) exists under several Wine users; edit the intended file manually.") }
        return (nil, "\(rest) not found. Run the game once to create it.")
    }
    var path = template
    for (name, value) in [("prefix", values.prefix as URL?), ("wrapper", values.wrapper), ("game", values.game)] {
        let token = "{\(name)}"
        guard path.contains(token) else { continue }
        guard let value else { return (nil, "The \(name) folder was not found.") }
        path = path.replacingOccurrences(of: token, with: value.path)
    }
    return (URL(fileURLWithPath: path), "")
}

func planFix(_ spec: JSONValue, _ values: Placeholders) -> FixAction {
    let id = spec["id"]!.string!, type = spec["type"]!.string!
    func action(target: URL, backup: URL, available: Bool, applied: Bool, reason: String = "", source: URL? = nil) -> FixAction {
        FixAction(id: id, title: spec["title"]!.string!, description: spec["description"]?.string ?? "", kind: type,
                  experimental: spec["experimental"]?.truthy ?? false, retired: spec["retired"]?.truthy ?? false, target: target, backup: backup,
                  available: available, applied: applied, reason: reason, spec: spec, source: source)
    }
    if type == "ini-set" {
        let file = spec["file"]!.string!
        let (target, reason) = resolvePath(file, values)
        guard let target else {
            let placeholder = unresolved(file)
            return action(target: placeholder, backup: placeholder, available: false, applied: false, reason: reason)
        }
        let line = "\(spec["key"]!.string ?? "")=\(valueText(spec["value"]!))"
        let applied = target.exists && splitLines(readText(target) ?? "").contains(line)
        let backup = target.deletingLastPathComponent() / (target.lastPathComponent + (spec["backup_suffix"]?.string ?? ".macwin-backup"))
        return action(target: target, backup: backup, available: target.exists, applied: applied)
    }
    let (source, sourceReason) = resolvePath(spec["from"]!.string!, values)
    let (destination, destinationReason) = resolvePath(spec["to"]!.string!, values)
    guard let source, let destination else {
        let placeholder = unresolved(spec["to"]!.string!)
        return action(target: placeholder, backup: placeholder, available: false, applied: false,
                      reason: sourceReason.isEmpty ? destinationReason : sourceReason)
    }
    let manifest = destination / (spec["manifest"]?.string ?? ".macwin-\(id).json")
    let files = (spec["files"]?.array ?? []).compactMap(\.string)
    let missing = files.filter { !(source / $0).exists && !(destination / $0).exists }
    var reason = missing.isEmpty ? "" : "Missing files in \(source.path): \(missing.joined(separator: ", "))"
    if !destination.isDirectory { reason = "\(destination.path) does not exist." }
    return action(target: manifest, backup: manifest, available: destination.isDirectory && missing.isEmpty,
                  applied: manifest.exists, reason: reason, source: source)
}

/// A path whose placeholders couldn't be filled, shown as written (not made absolute).
func unresolved(_ template: String) -> URL {
    URL(string: template.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "") ?? URL(fileURLWithPath: template)
}

func valueText(_ value: JSONValue) -> String {
    switch value {
    case let .string(s): return s
    case let .bool(b): return b ? "True" : "False"
    default: return value.dumps()
    }
}

public func planFixes(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths()) throws -> [FixAction] {
    if profile.fixes.isEmpty { return [] }
    let values = try placeholderValues(profile, prefixID, paths)
    return profile.fixes.map { planFix($0, values) }
}

/// Lines split like Python's `str.splitlines()` for the line endings settings files use.
func splitLines(_ text: String) -> [String] {
    var lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
    if text.hasSuffix("\n") { lines.removeLast() }
    return text.isEmpty ? [] : lines
}

func copyItem(_ from: URL, _ to: URL) throws {
    try FileManager.default.copyItem(at: from, to: to)
}

public func applyFix(_ fix: FixAction) throws -> String {
    if fix.applied { return "\(fix.id): already applied" }
    if fix.kind == "ini-set" {
        if fix.backup.exists { return "\(fix.id): backup already exists" }
        let key = fix.spec["key"]!.string ?? ""
        let text = readText(fix.target) ?? ""
        let lines = splitLines(text)
        if !lines.contains(where: { $0.hasPrefix("\(key)=") }) { return "\(fix.id): \(key) setting missing" }
        try copyItem(fix.target, fix.backup)
        let updated = lines.map { $0.hasPrefix("\(key)=") ? "\(key)=\(valueText(fix.spec["value"]!))" : $0 }.joined(separator: "\n")
        try writeText(updated + (text.hasSuffix("\n") ? "\n" : ""), to: fix.target)
        return "\(fix.id): applied"
    }
    let destination = fix.target.deletingLastPathComponent()
    var copied: [String] = [], skipped: [String] = []
    for name in (fix.spec["files"]?.array ?? []).compactMap(\.string) {
        if (destination / name).exists { skipped.append(name); continue }
        try copyItem(fix.source! / name, destination / name)
        copied.append(name)
    }
    let manifest = JSONValue.object([
        ("fix_id", .string(fix.id)), ("copied", .array(copied.map(JSONValue.string))),
        ("skipped_existing", .array(skipped.map(JSONValue.string))),
    ])
    try writeText(manifest.dumps(sortKeys: false), to: fix.target)
    return "\(fix.id): applied (\(copied.count) copied, \(skipped.count) already present)"
}

public func undoFix(_ fix: FixAction) throws -> String {
    let fm = FileManager.default
    if fix.kind == "ini-set" {
        if !fix.backup.exists { return "\(fix.id): backup missing" }
        try fm.removeItem(at: fix.target)
        try copyItem(fix.backup, fix.target)
        try fm.removeItem(at: fix.backup)
        return "\(fix.id): undone"
    }
    if !fix.target.exists { return "\(fix.id): manifest missing" }
    let data = try JSONValue.parse(Data(contentsOf: fix.target))
    var removed = 0
    for name in (data["copied"]?.array ?? []).compactMap(\.string) {
        let copied = fix.target.deletingLastPathComponent() / name
        if copied.exists { try fm.removeItem(at: copied); removed += 1 }
    }
    try fm.removeItem(at: fix.target)
    return "\(fix.id): undone (\(removed) removed)"
}

public func formatFixes(_ fixes: [FixAction]) -> String {
    if fixes.isEmpty { return "No fixes available." }
    var lines = ["Available fixes", "==============="]
    for fix in fixes {
        lines += ["", fix.id + (fix.retired ? " (retired: undo only)" : fix.experimental ? " (experimental)" : ""), "Title: \(fix.title)", "Available: \(fix.available ? "yes" : "no")"]
        if !fix.reason.isEmpty { lines.append("Reason: \(fix.reason)") }
        lines += ["Applied: \(fix.applied ? "yes" : "no")", "Target: \(fix.target.path)"]
        if fix.backup != fix.target { lines.append("Backup: \(fix.backup.path)") }
        lines.append("Description: \(fix.description)")
    }
    return lines.joined(separator: "\n")
}

public func selectFixes(_ fixes: [FixAction], id: String?, undo: Bool = false) throws -> [FixAction] {
    if let id {
        let selected = fixes.filter { $0.id == id }
        if selected.isEmpty { throw MacWinError("Unknown fix '\(id)'. Inspect available ids with `macwin fixes plan`.") }
        if !undo, let fix = selected.first, fix.retired { throw MacWinError("'\(fix.title)' is retired because it breaks the game. It can only be undone.") }
        return selected
    }
    return fixes.filter { undo || (!$0.experimental && !$0.retired) }
}

/// Undo retired fixes that are still applied to this game (for example one that put DXMT's DLLs next to the
/// game, overriding D3DMetal). Returns the titles of what was undone.
@discardableResult
public func undoRetiredFixes(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths()) -> [String] {
    guard profile.fixes.contains(where: { $0["retired"]?.truthy ?? false }) else { return [] }
    let applied = ((try? planFixes(profile, prefixID: prefixID, paths: paths)) ?? []).filter { $0.retired && $0.applied }
    return applied.compactMap { fix in (try? undoFixes(profile, prefixID: prefixID, paths: paths, id: fix.id)).map { _ in fix.title } }
}

public func applyFixes(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), id: String? = nil) throws -> String {
    let results = try selectFixes(planFixes(profile, prefixID: prefixID, paths: paths), id: id).filter(\.available).map(applyFix)
    return results.isEmpty ? "No applicable fixes." : results.joined(separator: "\n")
}

public func undoFixes(_ profile: GameProfile, prefixID: String = defaultPrefixID, paths: AppPaths = AppPaths(), id: String? = nil) throws -> String {
    let results = try selectFixes(planFixes(profile, prefixID: prefixID, paths: paths), id: id, undo: true)
        .filter { $0.available || $0.applied }.map(undoFix)
    return results.isEmpty ? "No applicable fixes." : results.joined(separator: "\n")
}

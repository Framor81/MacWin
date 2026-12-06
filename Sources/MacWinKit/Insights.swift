import Darwin
import Foundation

// Checks before Setup, per-game display settings, and the pieces of Diagnose.

// MARK: before Setup

/// Something about this Mac that Setup should mention. Blocking ones stop Setup from starting.
public struct PreflightIssue: Equatable {
    public let title: String
    public let detail: String
    public let blocking: Bool
}

/// Free space on the home folder's disk, as macOS counts it for things the person asked for.
public func freeDiskSpace(_ url: URL = URL(fileURLWithPath: NSHomeDirectory())) -> Int64? {
    (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
}

/// True on M1 and later, also when MacWin itself runs under Rosetta.
public func isAppleSilicon() -> Bool {
    var value: Int32 = 0
    var size = MemoryLayout<Int32>.size
    return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
}

/// What to know before setting up: Apple silicon, disk space, and the macOS version games were tested on.
public func preflightIssues(freeBytes: Int64? = freeDiskSpace(), appleSilicon: Bool = isAppleSilicon(),
                            macOSMajor: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> [PreflightIssue] {
    var issues: [PreflightIssue] = []
    if !appleSilicon {
        issues.append(PreflightIssue(title: "This Mac has an Intel processor",
                                     detail: "D3DMetal, the graphics layer most games need, only runs on Macs with Apple silicon (M1 or later).",
                                     blocking: true))
    }
    if let free = freeBytes {
        let gb = Double(free) / 1_000_000_000
        if gb < 5 {
            issues.append(PreflightIssue(title: String(format: "Only %.1f GB free", gb),
                                         detail: "Setup needs about 5 GB for Wine, Windows Steam and Steam's first update. Free up space, then click Set Up.",
                                         blocking: true))
        } else if gb < 25 {
            issues.append(PreflightIssue(title: String(format: "%.0f GB free", gb),
                                         detail: "Enough for Setup, but games need room too: most supported games take 5 to 20 GB each.",
                                         blocking: false))
        }
    }
    if macOSMajor < 15 {
        issues.append(PreflightIssue(title: "macOS \(macOSMajor)",
                                     detail: "Games were tested on macOS 15 Sequoia or later. Older versions may lack graphics features some games need.",
                                     blocking: false))
    }
    return issues
}

// MARK: Retina

/// Whether Wine draws at the screen's full Retina resolution in this prefix (the Mac driver's RetinaMode).
public func retinaModeOn(_ prefix: URL) -> Bool {
    guard let text = readText(prefix / "user.reg") else { return false }
    var inSection = false
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        if line.hasPrefix("[") { inSection = line.hasPrefix(#"[Software\\Wine\\Mac Driver]"#); continue }
        if inSection, line.hasPrefix(#""RetinaMode"="#) { return line.lowercased().contains(#"="y""#) }
    }
    return false
}

/// Marks that MacWin turned Retina mode on, so it's MacWin's to turn off again.
func retinaMarker(_ prefix: URL) -> URL { prefix / ".macwin-retina" }

/// Apply a game's Retina choice right before it starts. Retina mode is one setting for the whole prefix, so
/// MacWin turns it on for games that ask, and back off only if MacWin turned it on: someone who switched it on
/// in Sikarugir's own settings keeps it.
func applyRetina(_ wanted: Bool, prefix: URL, setMode: (Bool) -> Void) {
    let marker = retinaMarker(prefix)
    switch (wanted, retinaModeOn(prefix)) {
    case (true, false):
        setMode(true)
        try? writeText("Retina mode was turned on by MacWin for a game that asks for it.\n", to: marker)
    case (false, true) where marker.exists:
        setMode(false)
        try? FileManager.default.removeItem(at: marker)
    default:
        break
    }
}

/// Set the Wine Mac driver's RetinaMode for the prefix.
func setRetinaMode(_ on: Bool, wine: String, env: Env) {
    _ = run([wine, "reg", "add", #"HKCU\Software\Wine\Mac Driver"#, "/v", "RetinaMode", "/t", "REG_SZ", "/d", on ? "y" : "n", "/f"],
            env: env.dictionary, timeout: 30)
}

// MARK: Diagnose

/// Direct3D files that, next to a game's program, load instead of the graphics layer MacWin chose.
public let overridingDLLs = ["d3d9.dll", "d3d10core.dll", "d3d11.dll", "d3d12.dll", "dxgi.dll"]

/// Graphics DLLs sitting next to the game's program. (A game's own `D3D12/` subfolder holds Microsoft's
/// DirectX 12 runtime update and is fine.)
public func appLocalGraphicsDLLs(beside program: URL) -> [String] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: program.deletingLastPathComponent().path)) ?? []
    return names.filter { overridingDLLs.contains($0.lowercased()) }.sorted()
}

/// Wine's error lines from a game's log, without repeats, redacted, newest last.
public func logErrors(_ url: URL, limit: Int = 4) -> [String] {
    guard let text = readText(url) else { return [] }
    var seen = Set<String>(), out: [String] = []
    // Wine prints these on every start; they say nothing about a game's problem.
    let routine = ["kerberos", "ntlm", "winediag"]
    for line in text.split(separator: "\n") where line.contains(":err:") && !routine.contains(where: line.contains) {
        // Drop the thread id prefix ("0024:err:...") so repeats from other threads count as repeats.
        let message = String(line.drop { $0 != ":" }.dropFirst()).trimmingCharacters(in: .whitespaces)
        if seen.insert(message).inserted { out.append(redact(message)) }
    }
    return Array(out.suffix(limit))
}

/// One line of a diagnosis: ok true, false for a problem, nil for information.
public struct DiagnosisLine: Equatable {
    public let ok: Bool?
    public let title: String
    public let detail: String
    public init(ok: Bool?, title: String, detail: String) { self.ok = ok; self.title = title; self.detail = detail }
}

/// The diagnosis as a message to paste into Discord or a GitHub issue. Personal details removed.
public func diagnosisText(game: String, lines: [DiagnosisLine], verdict: String, mac: String = macDescription(),
                          setup: String) -> String {
    var out = ["**MacWin diagnosis: \(game)**", "Mac: \(mac)", "MacWin \(version); \(setup)", ""]
    out += lines.map { "\($0.ok == true ? "✅" : $0.ok == false ? "⚠️" : "ℹ️") \($0.title): \($0.detail)" }
    out += ["", "**Verdict:** \(verdict)"]
    return redact(out.joined(separator: "\n"))
}

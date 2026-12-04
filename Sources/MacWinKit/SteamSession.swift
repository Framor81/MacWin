import Foundation

// Only the connection state is read from Steam's log; account ids are ignored.
let stateLine = try! NSRegularExpression(pattern: "^\\[(\\d{4}-\\d\\d-\\d\\d \\d\\d:\\d\\d:\\d\\d)\\] \\[([A-Za-z ]+),")
let steamEnvKeys: Set<String> = ["WINEPREFIX", "DYLD_FALLBACK_LIBRARY_PATH", "WINEESYNC", "WINEMSYNC"]

func connectionLog(_ prefix: URL) -> URL { prefix / "drive_c/Program Files (x86)/Steam/logs/connection_log.txt" }

let logTimeFormat: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter
}()

public func lastLoginState(_ text: String, since: Date? = nil) -> String? {
    var state: String?
    // Steam writes CRLF, which Swift treats as one Character, so split on any newline.
    for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
        let line = String(line)
        let ns = line as NSString
        guard let match = stateLine.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
        if let since, let time = logTimeFormat.date(from: ns.substring(with: match.range(at: 1))), time < since { continue }
        state = ns.substring(with: match.range(at: 2))
    }
    return state
}

/// True if this prefix's steam.exe is running, not another wrapper's.
public func steamRunning(_ prefix: URL, run: ([String]) -> String = { run($0).output }) -> Bool {
    let steamDir = (prefix / "drive_c/Program Files (x86)/Steam").path + "/"
    for line in run(["/bin/ps", "-axo", "pid=,command="]).split(separator: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let space = trimmed.firstIndex(of: " ") else { continue }
        let pid = String(trimmed[..<space])
        let command = trimmed[trimmed.index(after: space)...].lowercased()
        if command.contains(steamDir.lowercased() + "steam.exe") { return true }
        // After updating itself Steam restarts under its Windows path, which every
        // wrapper shares; the files it has open show which prefix it belongs to.
        if command.contains("\\steam\\steam.exe"), run(["/usr/sbin/lsof", "-Fn", "-p", pid]).contains(steamDir) {
            return true
        }
    }
    return false
}

/// True if Steam's window process is alive. Steam can lose it (for example after its window is closed
/// while Wine is busy) and keep running in the background, and then no steam:// link can open a window.
/// The main steamwebhelper is the one without a `--type=` argument; the others are its helpers.
public func steamUIRunning(run: ([String]) -> String = { run($0).output }) -> Bool {
    run(["/bin/ps", "-axo", "command="]).split(separator: "\n").contains { line in
        let command = line.lowercased()
        return command.contains("\\steamwebhelper.exe") && !command.contains("--type=")
    }
}

public func steamSignedIn(_ prefix: URL, since: Date? = nil) -> Bool {
    guard steamRunning(prefix), let text = readText(connectionLog(prefix)) else { return false }
    return lastLoginState(text, since: since) == "Logged On"
}

/// Start Windows Steam if needed and wait for sign-in. Returns a blocker or nil.
public func ensureSteamSignedIn(prefix: URL, wine: String, steamExe: URL, launchEnv: Env, log: URL,
                                timeout: TimeInterval = 180, say: (String) -> Void = { print($0) }) -> String? {
    var since: Date?
    if !steamRunning(prefix) {
        since = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let env = launchEnv.dictionary.filter { steamEnvKeys.contains($0.key) }
        do {
            _ = try spawnDetached([wine, steamExe.path, "-silent"], env: env, cwd: prefix, log: log)
        } catch {
            return "Could not start Windows Steam: \(error)"
        }
        say("Started Windows Steam. Waiting for it to sign in; if a Steam window asks, sign in there.")
    } else if !steamSignedIn(prefix) {
        say("Windows Steam is open but not signed in. Sign in there; waiting.")
    }
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if steamSignedIn(prefix, since: since) { return nil }
        Thread.sleep(forTimeInterval: 2)
    }
    return "Windows Steam is not signed in. Sign in to Steam in the wrapper, then launch again."
}

/// Process ids of games running from this prefix, keyed by install folder.
///
/// Steam starts games under their Windows path (`C:\...\steamapps\common\<game>\`), which
/// every wrapper shares, so a Windows-path match also has to hold files open in this
/// prefix's copy of the folder. Games MacWin starts directly show their Mac path.
public func runningGames(prefix: URL, installDirs: [URL], run: ([String]) -> String = { run($0).output }) -> [URL: [Int32]] {
    guard !installDirs.isEmpty else { return [:] }
    var found: [URL: [Int32]] = [:]
    for line in run(["/bin/ps", "-axo", "pid=,command="]).split(separator: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let space = trimmed.firstIndex(of: " "), let pid = Int32(trimmed[..<space]) else { continue }
        let command = trimmed[trimmed.index(after: space)...].lowercased()
        for dir in installDirs {
            let mac = dir.path.lowercased() + "/"
            let windows = "\\steamapps\\common\\" + dir.lastPathComponent.lowercased() + "\\"
            if command.contains(mac) || (command.contains(windows)
                && run(["/usr/sbin/lsof", "-Fn", "-p", String(pid)]).contains(dir.path + "/")) {
                found[dir, default: []].append(pid)
            }
        }
    }
    return found
}

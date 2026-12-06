import Foundation
import MacWinKit

setvbuf(stdout, nil, _IOLBF, 0)

let usage = """
usage: macwin <command> [options]

  sikarugir install [--to FOLDER]        Download Sikarugir's template and Wine engine (the tested versions).
  setup [--name NAME] [--prefix ID]      Create a Sikarugir wrapper with Windows Steam and sign in.
  list                                   List supported games.
  doctor [--json]                        Check this Mac's prerequisites.
  launch run GAME [--prefix ID]          Launch a game and write logs.
  launch dry-run GAME [--prefix ID]      Show the launch command without running it.
  launch summary GAME                    Show the latest launch summary.
  launch stop [--prefix ID]              Stop Wine, Steam and every game in the prefix.
  diagnose GAME [--prefix ID] [--seconds N] [--log FILE]
                                         Launch briefly and report which graphics layer loaded.
  fixes plan|apply|undo GAME [--prefix ID] [--fix-id ID]
                                         Plan, apply or undo a game's fixes.
  prefix attach-sikarugir [ID] [--wrapper APP] | status [ID] | list | create [ID] [--runner R]
  steam apps [ID]                        Show which supported games are installed.
  repair [--prefix ID]                   Restore missing graphics layers (D3DMetal, DXMT, DXVK), downloading if needed.
  report [GAME]                          Print a GitHub issue link filled in for a problem (personal details removed).
  profile GAME                           Print a game's profile as JSON.
  profile check FILE                     Check a profile you wrote and explain any mistake.
"""

struct Arguments {
    var positional: [String] = []
    var options: [String: String] = [:]
    var flags: Set<String> = []

    init(_ args: ArraySlice<String>, valued: Set<String>, flags allowed: Set<String>) throws {
        var rest = args
        while let arg = rest.popFirst() {
            if arg.hasPrefix("--") {
                let parts = arg.split(separator: "=", maxSplits: 1).map(String.init)
                if allowed.contains(parts[0]) { flags.insert(parts[0]); continue }
                guard valued.contains(parts[0]) else { throw UsageError("unrecognized argument: \(arg)") }
                if parts.count == 2 { options[parts[0]] = parts[1]; continue }
                guard let value = rest.popFirst() else { throw UsageError("argument \(arg): expected one argument") }
                options[parts[0]] = value
            } else {
                positional.append(arg)
            }
        }
    }

    func value(_ name: String, default fallback: String) -> String { options[name] ?? fallback }
    var prefix: String { value("--prefix", default: defaultPrefixID) }

    func game() throws -> GameProfile {
        guard positional.count == 1 else { throw UsageError("expected one game id, for example: repentance") }
        return try findProfile(positional[0])
    }

    func optionalID() throws -> String {
        guard positional.count <= 1 else { throw UsageError("unrecognized arguments: \(positional.dropFirst().joined(separator: " "))") }
        return positional.first ?? defaultPrefixID
    }
}

struct UsageError: Error { let message: String; init(_ m: String) { message = m } }

func command(_ argv: [String]) throws {
    guard let name = argv.first else { throw UsageError("a command is required") }
    let rest = argv.dropFirst()
    func args(_ valued: Set<String> = [], flags: Set<String> = []) throws -> Arguments {
        try Arguments(rest.dropFirst(), valued: valued, flags: flags)
    }
    let sub = rest.first ?? ""
    switch (name, sub) {
    case ("setup", _):
        let a = try Arguments(rest, valued: ["--name", "--prefix"], flags: [])
        if !a.positional.isEmpty { throw UsageError("unrecognized arguments: \(a.positional.joined(separator: " "))") }
        let done = try runSetup(name: a.value("--name", default: "MacWin Steam"), prefixID: a.prefix) { event in
            switch event {
            case let .step(n, title): print("[\(n)/6] \(title)...", terminator: " "); fflush(stdout)
            case let .result(text), let .note(text): print(text)
            }
        }
        print(done)
    case ("list", _):
        let all = loadAllProfiles()
        for problem in all.problems { FileHandle.standardError.write(Data("Skipped \(problem.file): \(problem.message)\n".utf8)) }
        for profile in all.profiles {
            print("\(profile.id): \(profile.name) (\(profile.steamAppIDs.map { "\($0.0): \($0.1)" }.joined(separator: ", ")))")
        }
    case ("doctor", _):
        let a = try Arguments(rest, valued: [], flags: ["--json"])
        let diagnostics = collectDiagnostics()
        print(a.flags.contains("--json") ? diagnosticsJSON(diagnostics) : formatDiagnostics(diagnostics))
    case ("profile", "check"):
        let a = try args()
        guard a.positional.count == 1 else { throw UsageError("expected a profile file, for example: macwin profile check my-game.json") }
        let url = URL(fileURLWithPath: (a.positional[0] as NSString).expandingTildeInPath)
        let profile = try loadProfileFile(url)
        let expected = url.deletingPathExtension().lastPathComponent
        if profile.id != expected {
            throw MacWinError("\(url.lastPathComponent): the id \"\(profile.id)\" should match the file name. Rename the file to \(profile.id).json, or set the id to \"\(expected)\".")
        }
        let launch = profile.defaultExecutable.map { "starts \($0) directly" } ?? "starts through Steam"
        print("✓ \(url.lastPathComponent) is valid: \(profile.name) (Steam app \(profile.primaryAppID)), \(launch), renderer: \(profile.renderer ?? "Wine's default").")
        print("Put it in \(userProfileDir().path) to try it in MacWin.")
    case ("profile", _):
        print(try Arguments(rest, valued: [], flags: []).game().toJSON())
    case ("launch", "run"):
        let a = try args(["--prefix"])
        print(formatLaunchResult(try launchProfile(a.game(), prefixID: a.prefix)))
    case ("launch", "dry-run"):
        let a = try args(["--prefix"])
        print(formatDryRun(try buildDryRun(a.game(), prefixID: a.prefix)))
    case ("launch", "summary"):
        let game = try args().game()
        let path = latestSummaryPath(game.id, AppPaths())
        if let data = try? Data(contentsOf: path) { print(try JSONValue.parse(data).dumps()) } else { print("No launch summary found at \(path.path)") }
    case ("launch", "stop"):
        print(formatStopResult(try stopPrefix(try args(["--prefix"]).prefix)))
    case ("diagnose", _):
        let a = try Arguments(rest, valued: ["--prefix", "--seconds", "--log"], flags: [])
        let game = try a.game()
        if let log = a.options["--log"] {
            let url = URL(fileURLWithPath: (log as NSString).expandingTildeInPath)
            guard let text = readText(url) else { throw MacWinError("Cannot read \(url.path)") }
            print(formatDiagnosis(game.name, analyzeLog(text, renderer: game.renderer), log: url))
        } else {
            guard let seconds = Double(a.value("--seconds", default: "45")) else { throw UsageError("--seconds must be a number") }
            let (diagnosis, log) = try runDiagnose(game, prefixID: a.prefix, seconds: seconds)
            print(formatDiagnosis(game.name, diagnosis, log: log))
        }
    case ("fixes", "plan"):
        let a = try args(["--prefix"])
        print(formatFixes(try planFixes(a.game(), prefixID: a.prefix)))
    case ("fixes", "apply"):
        let a = try args(["--prefix", "--fix-id"])
        print(try applyFixes(a.game(), prefixID: a.prefix, id: a.options["--fix-id"]))
    case ("fixes", "undo"):
        let a = try args(["--prefix", "--fix-id"])
        print(try undoFixes(a.game(), prefixID: a.prefix, id: a.options["--fix-id"]))
    case ("prefix", "attach-sikarugir"):
        let a = try args(["--wrapper"])
        let wrapper = a.options["--wrapper"].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        print(formatPrefixRecord(try attachSikarugirWrapper(a.optionalID(), wrapper: wrapper)))
    case ("prefix", "status"):
        print(formatPrefixStatus(try prefixStatus(try args().optionalID())))
    case ("prefix", "list"):
        print(formatPrefixList(try listPrefixRecords()))
    case ("prefix", "create"):
        let a = try args(["--runner"])
        print(formatPrefixRecord(try createPrefix(a.optionalID(), runnerID: a.options["--runner"])))
    case ("sikarugir", "install"):
        let a = try args(["--to"])
        try downloadSikarugirFiles(into: a.options["--to"].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? sikarugirFiles)
    case ("repair", _):
        let prefixID = try args(["--prefix"]).prefix
        guard let wrapper = try wrapperPath(prefixID, AppPaths()) else { throw MacWinError("No Sikarugir wrapper is attached to '\(prefixID)'. Run `macwin setup` first.") }
        let (repaired, missing) = try repairRenderersDownloadingIfNeeded(wrapper)
        print(missing.isEmpty ? (repaired.isEmpty ? "All graphics layers are in place." : "Restored: \(repaired.joined(separator: ", ")).")
              : "Still missing: \(missing.joined(separator: ", ")). Please report it: macwin report")
    case ("report", _):
        let game = try (argv.count > 1 ? argv[1] : nil).map { id in
            guard let profile = loadProfiles().first(where: { $0.id == id }) else { throw UsageError("unknown game: \(id)") }
            return profile
        }
        let prefix = try? prefixStatus(defaultPrefixID)
        let steam = prefix.map { steamRunning($0.path) ? (steamSignedIn($0.path) ? "Signed in" : "Not signed in") : "Closed" } ?? "Not set up"
        print(problemReportURL(game: game, steam: steam).absoluteString)
    case ("steam", "apps"):
        let id = try args().optionalID()
        print(try formatSteamApps(prefixID: id, prefix: prefixStatus(id).path, profiles: loadProfiles()))
    default:
        throw UsageError("unknown command: \(argv.prefix(2).joined(separator: " "))")
    }
}

let argv = Array(CommandLine.arguments.dropFirst())
if argv.first == "--version" {
    print("MacWin \(MacWinKit.version)")
} else if argv.isEmpty || argv.contains("-h") || argv.contains("--help") {
    print(usage)
} else {
    do {
        try command(argv)
    } catch let error as UsageError {
        FileHandle.standardError.write(Data("macwin: error: \(error.message)\n\nRun `macwin --help` for usage.\n".utf8))
        exit(2)
    } catch {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
        exit(1)
    }
}

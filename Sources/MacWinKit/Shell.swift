import Darwin
import Foundation

public struct RunResult {
    public let status: Int32
    public let output: String
}

public enum Output {
    case capture
    case file(URL)
    /// For Wine: its background wineserver inherits stdout, so a pipe would never close.
    case discard
}

/// Run a program and wait. Only `.capture` collects output into the result.
@discardableResult
public func run(_ argv: [String], env: [String: String]? = nil, cwd: URL? = nil, output: Output = .capture,
                timeout: TimeInterval? = nil) -> RunResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: argv[0])
    process.arguments = Array(argv.dropFirst())
    if let env { process.environment = ProcessInfo.processInfo.environment.merging(env) { $1 } }
    if let cwd { process.currentDirectoryURL = cwd }
    process.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    var file: FileHandle?
    switch output {
    case .capture:
        process.standardOutput = pipe
        process.standardError = pipe
    case let .file(url):
        FileManager.default.createFile(atPath: url.path, contents: nil)
        file = try? FileHandle(forWritingTo: url)
        process.standardOutput = file ?? FileHandle.nullDevice
        process.standardError = file ?? FileHandle.nullDevice
    case .discard:
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
    }
    do { try process.run() } catch { return RunResult(status: -1, output: "\(error)") }
    var data = Data()
    if case .capture = output { data = pipe.fileHandleForReading.readDataToEndOfFile() }
    if let timeout {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { usleep(100_000) }
        if process.isRunning { process.terminate() }
    }
    process.waitUntilExit()
    try? file?.close()
    return RunResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
}

/// Start a program in its own session (like Python's `start_new_session=True`),
/// writing its output to `log`. Returns the process id; the caller does not wait.
public func spawnDetached(_ argv: [String], env: [String: String], cwd: URL, log: URL) throws -> pid_t {
    try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    defer { posix_spawn_file_actions_destroy(&actions) }
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
    posix_spawn_file_actions_addopen(&actions, 1, log.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
    posix_spawn_file_actions_adddup2(&actions, 1, 2)
    posix_spawn_file_actions_addchdir_np(&actions, cwd.path)
    var attributes: posix_spawnattr_t?
    posix_spawnattr_init(&attributes)
    defer { posix_spawnattr_destroy(&attributes) }
    posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))

    let merged = ProcessInfo.processInfo.environment.merging(env) { $1 }
    let cArgs = argv.map { strdup($0) } + [nil]
    let cEnv = merged.map { strdup("\($0.key)=\($0.value)") } + [nil]
    defer { (cArgs + cEnv).forEach { free($0) } }
    var pid: pid_t = 0
    let status = posix_spawn(&pid, argv[0], &actions, &attributes, cArgs, cEnv)
    guard status == 0 else { throw MacWinError("Could not start \(argv[0]): \(String(cString: strerror(status)))") }
    return pid
}

public func which(_ name: String) -> String? {
    let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
    for dir in path.split(separator: ":") {
        let candidate = "\(dir)/\(name)"
        if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
    }
    return nil
}

extension URL {
    /// `path / "a/b"` like pathlib.
    public static func / (lhs: URL, rhs: String) -> URL { lhs.appendingPathComponent(rhs) }
    public var exists: Bool { FileManager.default.fileExists(atPath: path) }
    public var isDirectory: Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &dir) && dir.boolValue
    }
    public var isFile: Bool { exists && !isDirectory }
}

public func readText(_ url: URL) -> String? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return String(decoding: data, as: UTF8.self)
}

public func writeText(_ text: String, to url: URL) throws {
    try Data(text.utf8).write(to: url)
}

import CryptoKit
import Foundation

/// The two Sikarugir files MacWin builds a wrapper from, pinned to the versions every supported game was
/// tested with, and checked against the checksums GitHub publishes for them. Downloading them here means
/// nobody has to open Sikarugir Creator or choose an engine. (Sikarugir's own installer warns that other
/// sites offering "Sikarugir" are not the project's.)
public struct SikarugirDownload: Equatable {
    public let name: String
    public let url: URL
    public let size: Int64
    public let sha256: String
}

public let testedTemplate = SikarugirDownload(
    name: "Template-1.0.11",
    url: URL(string: "https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.11.tar.xz")!,
    size: 84_533_420, sha256: "9fa15479e7ff6abd99c1d07be285fb95f41fc6991586502427152b1f7d6ccb8a")

public let testedEngine = SikarugirDownload(
    name: "WS12WineSikarugir10.0_6",
    url: URL(string: "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS12WineSikarugir10.0_6.tar.xz")!,
    size: 166_304_096, sha256: "9da7ee0cbf386522f3a9906943726d9c3c125dbbd9ab120e3cde80e88d6091b2")

/// What still has to be downloaded into `root` (Sikarugir's Application Support folder).
public func missingSikarugirFiles(_ root: URL = sikarugirFiles) -> [SikarugirDownload] {
    (try? findSikarugirFiles(root)) != nil ? [] : [
        children(root / "Template") { $0.hasPrefix("Template-") && $0.hasSuffix(".app") }.contains(where: hasRenderers) ? nil : testedTemplate,
        hasChild(root / "Engines", { $0.hasSuffix(".tar.xz") }) ? nil : testedEngine,
    ].compactMap { $0 }
}

func hasChild(_ dir: URL, _ match: (String) -> Bool) -> Bool {
    ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).contains(where: match)
}

/// Download whatever is missing, check each file, and put it where Sikarugir keeps it:
/// the template unpacked in `Template/`, the engine as-is in `Engines/`.
public func downloadSikarugirFiles(into root: URL = sikarugirFiles, say: @escaping (String) -> Void = { print($0) }) throws {
    let needed = missingSikarugirFiles(root)
    if needed.isEmpty { return say("Sikarugir's template and Wine engine are already here.") }
    let total = needed.reduce(Int64(0)) { $0 + $1.size }
    var before: Int64 = 0
    for file in needed {
        try fetchSikarugirFile(file, into: root) { written in say("Downloading Sikarugir… \(megabytes(before + written)) of \(megabytes(total))") }
        before += file.size
        if file == testedTemplate { say("Unpacking the template…") }
    }
    _ = try findSikarugirFiles(root)  // fails with a clear message if the files aren't usable
    say("Sikarugir is ready.")
}

/// Where MacWin's tested files sit in Sikarugir's folder. Other templates and engines there are Sikarugir's
/// or the person's own, and MacWin leaves them alone.
public func testedFiles(_ root: URL = sikarugirFiles) -> (template: URL, engine: URL) {
    (root / "Template" / (testedTemplate.name + ".app"), root / "Engines" / testedEngine.url.lastPathComponent)
}

/// Download the tested template and engine if they aren't there, even when other versions are.
public func downloadTestedSikarugirFiles(into root: URL = sikarugirFiles, say: @escaping (String) -> Void = { print($0) }) throws {
    let (template, engine) = testedFiles(root)
    let needed = [template.exists ? nil : testedTemplate, engine.exists ? nil : testedEngine].compactMap { $0 }
    let total = needed.reduce(Int64(0)) { $0 + $1.size }
    var before: Int64 = 0
    for file in needed {
        try fetchSikarugirFile(file, into: root) { written in say("Downloading Sikarugir… \(megabytes(before + written)) of \(megabytes(total))") }
        before += file.size
    }
}

/// Fresh Setup's first step: download new copies of the tested template and engine into a folder beside
/// Sikarugir's, and check them, before anything old is removed. If the download fails, nothing has changed.
/// `prepareFreshSetup(replacement:)` moves them into place.
public func downloadFreshTestedFiles(into root: URL = sikarugirFiles, say: @escaping (String) -> Void = { print($0) }) throws -> URL {
    let staging = root / ".macwin-fresh"
    try? FileManager.default.removeItem(at: staging)  // a download an earlier Fresh Setup didn't finish
    let total = testedTemplate.size + testedEngine.size
    var before: Int64 = 0
    do {
        for file in [testedTemplate, testedEngine] {
            try fetchSikarugirFile(file, into: staging) { written in say("Downloading Sikarugir… \(megabytes(before + written)) of \(megabytes(total))") }
            before += file.size
        }
    } catch {
        try? FileManager.default.removeItem(at: staging)
        throw error
    }
    return staging
}

/// The tested Wine engine's archive, downloading it if it isn't in Sikarugir's Engines folder yet.
public func testedEngineArchive(_ root: URL = sikarugirFiles, say: @escaping (String) -> Void = { print($0) }) throws -> URL {
    let archive = root / "Engines" / testedEngine.url.lastPathComponent
    if archive.exists { return archive }
    try fetchSikarugirFile(testedEngine, into: root) { say("Downloading the tested Wine engine… \(megabytes($0)) of \(megabytes(testedEngine.size))") }
    return archive
}

/// Download one Sikarugir file, check it against its checksum, and put it in place.
func fetchSikarugirFile(_ file: SikarugirDownload, into root: URL, progress: @escaping (Int64) -> Void) throws {
    let work = FileManager.default.temporaryDirectory / "macwin-sikarugir-\(UUID().uuidString)"
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }
    let archive = work / file.url.lastPathComponent
    try download(file.url, to: archive, whenGone: """
        Sikarugir's GitHub no longer has \(file.url.lastPathComponent), the tested version MacWin builds from. \
        Your current setup keeps working. Check https://github.com/Framor81/MacWin/releases for a MacWin that \
        uses Sikarugir's newer files, or open an issue there.
        """, progress: progress)
    guard try fileSHA256(archive) == file.sha256 else {
        throw MacWinError("\(file.url.lastPathComponent) doesn't match the checksum GitHub lists for it, so MacWin didn't use it. Try again.")
    }
    if file == testedEngine {
        let engines = root / "Engines"
        try FileManager.default.createDirectory(at: engines, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: archive, to: engines / archive.lastPathComponent)
    } else {
        let templates = root / "Template"
        try FileManager.default.createDirectory(at: templates, withIntermediateDirectories: true)
        let tar = run(["/usr/bin/tar", "-xJf", archive.path, "-C", templates.path])
        guard tar.status == 0 else { throw MacWinError("Couldn't unpack \(archive.lastPathComponent): \(tar.output)") }
    }
}

func megabytes(_ bytes: Int64) -> String { "\(bytes / 1_000_000) MB" }

func fileSHA256(_ url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hasher = SHA256()
    while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

/// Download a file to `destination`, reporting bytes written as it goes. `whenGone` replaces the usual
/// message when the server says the file isn't there any more (404 or 410).
func download(_ url: URL, to destination: URL, whenGone: String? = nil, progress: @escaping (Int64) -> Void) throws {
    final class Delegate: NSObject, URLSessionDownloadDelegate {
        let destination: URL, whenGone: String?, progress: (Int64) -> Void
        let done = DispatchSemaphore(value: 0)
        var failure: Error?
        var lastReport = Date.distantPast
        init(_ destination: URL, _ whenGone: String?, _ progress: @escaping (Int64) -> Void) {
            self.destination = destination; self.whenGone = whenGone; self.progress = progress
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                        totalBytesWritten written: Int64, totalBytesExpectedToWrite _: Int64) {
            if Date().timeIntervalSince(lastReport) > 0.5 { lastReport = Date(); progress(written) }
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            if let code = (downloadTask.response as? HTTPURLResponse)?.statusCode, code != 200 {
                if let whenGone, [404, 410].contains(code) { failure = MacWinError(whenGone); return }
                failure = MacWinError("GitHub answered \(code) for \(downloadTask.originalRequest?.url?.lastPathComponent ?? "a download"). Try again later.")
                return
            }
            do { try FileManager.default.moveItem(at: location, to: destination) } catch { failure = error }
        }
        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error { failure = MacWinError("The download stopped: \(error.localizedDescription) Check your connection and try again.") }
            done.signal()
        }
    }
    let delegate = Delegate(destination, whenGone, progress)
    let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
    session.downloadTask(with: url).resume()
    delegate.done.wait()
    session.finishTasksAndInvalidate()
    if let failure = delegate.failure { throw failure }
}

/// Install Rosetta 2. macOS asks for an administrator password in its own window.
public func installRosetta() throws {
    let script = "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"
    let result = run(["/usr/bin/osascript", "-e", script])
    if result.status != 0 {
        if result.output.contains("-128") { throw MacWinError("Rosetta wasn't installed: the password window was cancelled.") }
        throw MacWinError("Rosetta didn't install: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
}

import CryptoKit
import Foundation

/// Sikarugir Creator, downloaded from its official releases. (Its own installer warns that other sites
/// offering "Sikarugir" are not the project's.)
public let creatorReleasesPage = "https://github.com/Sikarugir-App/Creator/releases/latest"
let creatorLatestAPI = URL(string: "https://api.github.com/repos/Sikarugir-App/Creator/releases/latest")!

public struct CreatorRelease: Equatable {
    public let version: String
    public let url: URL
    public let size: Int
    public let sha256: String?
}

/// The newest Creator release: its one `Creator-v<version>.tar.xz` file and that file's checksum.
public func parseCreatorRelease(_ data: Data) throws -> CreatorRelease {
    guard let release = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let tag = release["tag_name"] as? String,
          let assets = release["assets"] as? [[String: Any]] else {
        throw MacWinError("GitHub sent an unexpected answer about Sikarugir's releases.")
    }
    for asset in assets {
        guard let name = asset["name"] as? String, name.hasPrefix("Creator-"), name.hasSuffix(".tar.xz"),
              let link = asset["browser_download_url"] as? String, let url = URL(string: link),
              url.host == "github.com", url.path.hasPrefix("/Sikarugir-App/Creator/") else { continue }
        let digest = (asset["digest"] as? String).flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil }
        return CreatorRelease(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, url: url,
                              size: asset["size"] as? Int ?? 0, sha256: digest)
    }
    throw MacWinError("Sikarugir's latest release (\(tag)) has no Creator download.")
}

func fetchData(_ url: URL, timeout: TimeInterval = 30) throws -> Data {
    var request = URLRequest(url: url, timeoutInterval: timeout)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("MacWin", forHTTPHeaderField: "User-Agent")
    let done = DispatchSemaphore(value: 0)
    var result: Result<Data, Error> = .failure(MacWinError("No answer from \(url.host ?? "the server")."))
    URLSession.shared.dataTask(with: request) { data, response, error in
        if let error { result = .failure(error) }
        else if let code = (response as? HTTPURLResponse)?.statusCode, code != 200 {
            result = .failure(MacWinError("\(url.host ?? "The server") answered \(code). Check your internet connection and try again."))
        } else if let data { result = .success(data) }
        done.signal()
    }.resume()
    done.wait()
    return try result.get()
}

public func latestCreatorRelease() throws -> CreatorRelease {
    try parseCreatorRelease(fetchData(creatorLatestAPI))
}

public func installedCreator() -> URL? {
    [URL(fileURLWithPath: "/Applications/Sikarugir Creator.app"), URL(fileURLWithPath: NSHomeDirectory()) / "Applications/Sikarugir Creator.app"]
        .first(where: \.exists)
}

/// Download Creator, check it against GitHub's checksum, and put it in Applications
/// (or `~/Applications` when /Applications isn't writable). Returns the installed app.
@discardableResult
public func installCreator(_ release: CreatorRelease, into applications: URL? = nil, say: (String) -> Void = { print($0) }) throws -> URL {
    let work = FileManager.default.temporaryDirectory / "macwin-creator-\(UUID().uuidString)"
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }

    say("Downloading Sikarugir Creator \(release.version)…")
    let archive = work / release.url.lastPathComponent
    try fetchData(release.url, timeout: 300).write(to: archive)
    let data = try Data(contentsOf: archive)
    if release.size > 0, data.count != release.size {
        throw MacWinError("The download was incomplete (\(data.count) of \(release.size) bytes). Try again.")
    }
    if let expected = release.sha256 {
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == expected.lowercased() else {
            throw MacWinError("The download doesn't match the checksum GitHub lists for it, so MacWin didn't install it.")
        }
    }

    say("Installing…")
    let unpacked = work / "unpacked"
    try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
    let tar = run(["/usr/bin/tar", "-xJf", archive.path, "-C", unpacked.path])
    guard tar.status == 0 else { throw MacWinError("Couldn't unpack the download: \(tar.output)") }
    guard let app = FileManager.default.enumerator(at: unpacked, includingPropertiesForKeys: nil)?
        .compactMap({ $0 as? URL }).first(where: { $0.lastPathComponent == "Sikarugir Creator.app" }) else {
        throw MacWinError("The download doesn't contain Sikarugir Creator.app.")
    }
    // Creator ships ad-hoc signed; if unpacking left the signature invalid, re-sign it the way its own installer does.
    if run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app.path]).status != 0 {
        let sign = run(["/usr/bin/codesign", "--force", "--deep", "--sign", "-", app.path])
        guard sign.status == 0 else { throw MacWinError("Couldn't prepare Sikarugir Creator: \(sign.output)") }
    }

    let home = URL(fileURLWithPath: NSHomeDirectory())
    let system = URL(fileURLWithPath: "/Applications")
    let folder = applications ?? (FileManager.default.isWritableFile(atPath: system.path) ? system : home / "Applications")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let destination = folder / "Sikarugir Creator.app"
    if destination.exists { try FileManager.default.trashItem(at: destination, resultingItemURL: nil) }
    try FileManager.default.moveItem(at: app, to: destination)
    if applications == nil {  // Creator keeps its wrappers here
        try FileManager.default.createDirectory(at: home / "Applications/Sikarugir", withIntermediateDirectories: true)
    }
    say("Installed Sikarugir Creator \(release.version) in \(tildePath(destination.path)).")
    return destination
}

func tildePath(_ path: String) -> String {  // "/Users/me/x" → "~/x"
    path.hasPrefix(NSHomeDirectory()) ? "~" + path.dropFirst(NSHomeDirectory().count) : path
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

import Foundation

/// Updating MacWin itself from its GitHub releases. Only the app is replaced: settings, your profiles,
/// logs and the Windows Steam wrapper live in your Library and Applications folders and stay as they are.
public let releasesAPI = URL(string: "https://api.github.com/repos/Framor81/MacWin/releases/latest")!
public let appBundleID = "io.github.framor81.macwin"

public struct AppRelease: Equatable {
    public let version: String
    public let title: String
    public let notes: String
    public let page: URL
    public let zip: URL
    public let size: Int64
    public let sha256: String
}

/// Read GitHub's "latest release" answer: the version, its notes, and the MacWin zip with its checksum.
public func parseAppRelease(_ data: Data) throws -> AppRelease {
    guard let release = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let tag = release["tag_name"] as? String,
          let page = (release["html_url"] as? String).flatMap(URL.init(string:)),
          let assets = release["assets"] as? [[String: Any]] else {
        throw MacWinError("GitHub sent an unexpected answer about MacWin's releases.")
    }
    for asset in assets {
        guard let name = asset["name"] as? String, name.hasPrefix("MacWin-"), name.hasSuffix(".zip"),
              let link = (asset["browser_download_url"] as? String).flatMap(URL.init(string:)),
              link.host == "github.com", link.path.hasPrefix("/Framor81/MacWin/releases/download/"),
              let digest = asset["digest"] as? String, digest.hasPrefix("sha256:") else { continue }
        return AppRelease(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag,
                          title: release["name"] as? String ?? tag, notes: release["body"] as? String ?? "",
                          page: page, zip: link, size: (asset["size"] as? NSNumber)?.int64Value ?? 0,
                          sha256: String(digest.dropFirst(7)))
    }
    throw MacWinError("MacWin's latest release (\(tag)) has no download with a checksum.")
}

/// True when `candidate` is a later version than `current` ("0.2.10" is later than "0.2.9").
public func isNewer(_ candidate: String, than current: String) -> Bool {
    let a = versionKey(candidate), b = versionKey(current)
    return b.lexicographicallyPrecedes(a) && a != b
}

func fetchJSON(_ url: URL) throws -> Data {
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("MacWin/\(version)", forHTTPHeaderField: "User-Agent")
    let done = DispatchSemaphore(value: 0)
    var result: Result<Data, Error> = .failure(MacWinError("GitHub didn't answer. Check your internet connection and try again."))
    URLSession.shared.dataTask(with: request) { data, response, error in
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if let data, error == nil, code == 200 { result = .success(data) }
        else if code == 403 || code == 429 { result = .failure(MacWinError("GitHub is limiting requests right now. Try again in a few minutes.")) }
        done.signal()
    }.resume()
    done.wait()
    return try result.get()
}

public func latestAppRelease() throws -> AppRelease { try parseAppRelease(fetchJSON(releasesAPI)) }

/// Download a release, check it against GitHub's checksum, unpack it, and check it is MacWin.
/// Returns the unpacked MacWin.app in a temporary folder.
public func downloadUpdate(_ release: AppRelease, progress: @escaping (Int64) -> Void = { _ in }) throws -> URL {
    let work = FileManager.default.temporaryDirectory / "macwin-update-\(UUID().uuidString)"
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    let zip = work / release.zip.lastPathComponent
    try download(release.zip, to: zip, progress: progress)
    guard try fileSHA256(zip) == release.sha256.lowercased() else {
        throw MacWinError("The download doesn't match the checksum GitHub lists for it, so MacWin didn't install it.")
    }
    let unpack = run(["/usr/bin/ditto", "-x", "-k", zip.path, work.path])
    guard unpack.status == 0 else { throw MacWinError("Couldn't unpack the update: \(unpack.output)") }
    let app = work / "MacWin.app"
    let id = (NSDictionary(contentsOf: app / "Contents/Info.plist")?["CFBundleIdentifier"] as? String) ?? ""
    guard id == appBundleID, run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app.path]).status == 0 else {
        throw MacWinError("The download isn't a valid copy of MacWin, so MacWin didn't install it.")
    }
    return app
}

/// Put the new app where the current one is. The old copy goes to the Trash, so it can be put back.
public func installUpdate(_ newApp: URL, replacing current: URL) throws {
    let fm = FileManager.default
    guard fm.isWritableFile(atPath: current.deletingLastPathComponent().path) else {
        throw MacWinError("MacWin can't replace itself in \(current.deletingLastPathComponent().path). "
            + "Drag the new MacWin into Applications yourself; your settings stay.")
    }
    var trashed: NSURL?
    try fm.trashItem(at: current, resultingItemURL: &trashed)
    do {
        try fm.moveItem(at: newApp, to: current)
    } catch {
        if let old = trashed as URL? { try? fm.moveItem(at: old, to: current) }  // put the old copy back
        throw error
    }
}

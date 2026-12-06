import Foundation
@testable import MacWinKit

/// A temporary folder removed when the value is released.
final class TempDir {
    let url: URL
    init() {
        url = FileManager.default.temporaryDirectory / "macwin-tests-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }

    var paths: AppPaths { AppPaths(home: url) }

    @discardableResult
    func write(_ relative: String, _ text: String = "") -> URL {
        let file = url / relative
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! writeText(text, to: file)
        return file
    }

    @discardableResult
    func mkdir(_ relative: String) -> URL {
        let dir = url / relative
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

func read(_ url: URL) -> String { readText(url) ?? "" }

extension TempDir {
    /// Give an app (wrapper or template) working copies of graphics layers: the files MacWin checks for.
    func renderers(_ app: String, _ names: [String] = ["d3dmetal", "dxmt", "dxvk"]) {
        for name in names { for file in rendererFiles(name) { write("\(app)/Contents/Frameworks/renderer/\(name)/\(file)", "x") } }
    }
}

func writePlist(_ values: [String: Any], to app: URL) {
    try! FileManager.default.createDirectory(at: app / "Contents", withIntermediateDirectories: true)
    try! PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: app / "Contents/Info.plist")
}

/// The profiles shipped in this repository, independent of MACWIN_PROFILE_DIR.
let shippedProfiles: URL = {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return repo / "profiles"
}()

func shipped(_ id: String) -> GameProfile { try! loadProfileFile(shippedProfiles / "\(id).json") }

func profile(id: String = "game", name: String = "Game", ids: [(String, Int)] = [("game", 1)], launch: JSONValue? = nil) -> GameProfile {
    GameProfile(id: id, name: name, steamAppIDs: ids, nativeMacOS: false, listedWindowsRequirement: "Windows 10",
                preferredBackend: "sikarugir", graphics: [], riskNotes: [], status: nil, launch: launch, fixes: [])
}

func acf(_ appID: Int, _ installDir: String, name: String = "") -> String {
    "\"AppState\"\n{\n \"appid\" \"\(appID)\"\n \"name\" \"\(name)\"\n \"installdir\" \"\(installDir)\"\n \"StateFlags\" \"4\"\n}\n"
}

let sikarugir = Runner(id: "sikarugir", name: "Sikarugir", path: URL(fileURLWithPath: "/Applications/Sikarugir Creator.app"), warnings: [])

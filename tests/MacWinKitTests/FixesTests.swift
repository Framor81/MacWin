import Foundation
import Testing
@testable import MacWinKit

@Suite struct FixesTests {
    let temp = TempDir()
    let prefix: URL
    let steamapps: URL
    var paths: AppPaths { temp.paths }
    let isaac = shipped("repentance")
    let meccha = shipped("meccha-chameleon")

    init() throws {
        prefix = try createPrefix("steam-main", temp.paths).path
        steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
        try FileManager.default.createDirectory(at: steamapps, withIntermediateDirectories: true)
    }

    @discardableResult
    func writeOptions(user: String = "Isaac", _ text: String = "[Options]\nEnableMods=1\nVSync=1\n") -> URL {
        let options = prefix / "drive_c/users/\(user)/Documents/My Games/Binding of Isaac Repentance/options.ini"
        try! FileManager.default.createDirectory(at: options.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! writeText(text, to: options)
        return options
    }

    func installMeccha() -> URL {
        try! writeText(acf(4704690, "MECCHA CHAMELEON"), to: steamapps / "appmanifest_4704690.acf")
        let game = steamapps / "common/MECCHA CHAMELEON"
        try! FileManager.default.createDirectory(at: game / "Chameleon/Binaries/Win64", withIntermediateDirectories: true)
        return game
    }

    // ini-set

    @Test func iniSetApplyAndUndo() throws {
        let options = writeOptions()
        let backup = options.deletingLastPathComponent() / "options.ini.macwin-mods-backup"
        #expect(try applyFixes(isaac, paths: paths) == "isaac-disable-mods: applied")
        #expect(read(options) == "[Options]\nEnableMods=0\nVSync=1\n")
        #expect(backup.exists)
        #expect(try planFixes(isaac, paths: paths)[0].applied)
        #expect(try applyFixes(isaac, paths: paths) == "isaac-disable-mods: already applied")
        #expect(try undoFixes(isaac, paths: paths) == "isaac-disable-mods: undone")
        #expect(read(options).contains("EnableMods=1"))
        #expect(!backup.exists)
    }

    @Test func iniSetRefusesExistingBackupAndMissingKey() throws {
        let options = writeOptions()
        try writeText("older", to: options.deletingLastPathComponent() / "options.ini.macwin-mods-backup")
        #expect(try applyFixes(isaac, paths: paths) == "isaac-disable-mods: backup already exists")
        #expect(read(options).contains("EnableMods=1"))
        writeOptions(user: "Isaac", "[Options]\nVSync=1\n")
        try FileManager.default.removeItem(at: options.deletingLastPathComponent() / "options.ini.macwin-mods-backup")
        #expect(try applyFixes(isaac, paths: paths) == "isaac-disable-mods: EnableMods setting missing")
    }

    @Test func missingSettingsFileIsNotCreated() throws {
        let fix = try planFixes(isaac, paths: paths)[0]
        #expect(!fix.available && fix.reason.contains("Run the game once"))
        #expect(try applyFixes(isaac, paths: paths) == "No applicable fixes.")
        #expect(!(prefix / "drive_c/users").exists)
    }

    @Test func severalWineUsersAreNotModified() throws {
        let settings = [writeOptions(user: "alice"), writeOptions(user: "bob")]
        #expect(try planFixes(isaac, paths: paths)[0].reason.contains("several Wine users"))
        #expect(try applyFixes(isaac, paths: paths) == "No applicable fixes.")
        #expect(settings.allSatisfy { read($0).contains("EnableMods=1") })
    }

    @Test func symlinkedWineUsersCountAsOne() throws {
        let options = writeOptions(user: "Sikarugir")
        let users = prefix / "drive_c/users"
        try FileManager.default.createSymbolicLink(at: users / "crossover", withDestinationURL: users / "Sikarugir")
        #expect(try applyFixes(isaac, paths: paths) == "isaac-disable-mods: applied")
        #expect(read(options).contains("EnableMods=0"))
    }

    // copy-files

    @Test func copyFilesKeepsPreexistingFiles() throws {
        let game = installMeccha()
        let system32 = prefix / "drive_c/windows/system32"
        try FileManager.default.createDirectory(at: system32, withIntermediateDirectories: true)
        let files = meccha.fixes[0]["files"]!.array!.compactMap(\.string)
        for name in files { try writeText("runtime", to: system32 / name) }
        try writeText("shipped with the game", to: game / files[0])

        #expect(try applyFixes(meccha, paths: paths) == "meccha-app-local-vcrun2022-x64: applied (\(files.count - 1) copied, 1 already present)")
        #expect(files.allSatisfy { (game / $0).exists })
        #expect(try undoFixes(meccha, paths: paths, id: "meccha-app-local-vcrun2022-x64").contains("undone"))
        #expect(read(game / files[0]) == "shipped with the game")
        #expect(!files.dropFirst().contains { (game / $0).exists })
        #expect(!(game / ".macwin-vcrun2022-x64.json").exists)
    }

    @Test func copyFilesUnavailableWhenSourcesMissing() throws {
        _ = installMeccha()
        let fix = try planFixes(meccha, paths: paths)[0]
        #expect(!fix.available && fix.reason.contains("Missing files"))
    }

    @Test func retiredFixIsNeverAppliedAndGetsUndone() throws {
        let wrapper = temp.url / "MacWin.app"
        let dxmt = temp.mkdir("MacWin.app/Contents/Frameworks/renderer/dxmt/wine/x86_64-windows")
        let files = meccha.fixes[1]["files"]!.array!.compactMap(\.string)
        for name in files { try writeText("dxmt", to: dxmt / name) }
        try attachSikarugirWrapper("steam-main", wrapper: wrapper, paths)
        let apps = "MacWin.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steamapps"
        let shipping = temp.mkdir("\(apps)/common/MECCHA CHAMELEON/Chameleon/Binaries/Win64")
        temp.write("\(apps)/appmanifest_4704690.acf", acf(4704690, "MECCHA CHAMELEON"))

        #expect(try applyFixes(meccha, paths: paths) == "No applicable fixes.")
        #expect(throws: MacWinError.self) { try applyFixes(meccha, paths: self.paths, id: "meccha-app-local-dxmt-renderer") }
        #expect(!(shipping / "d3d11.dll").exists)

        // Applied by an earlier MacWin: DXMT's DLLs sit next to the game and override D3DMetal.
        for name in files { try writeText("dxmt", to: shipping / name) }
        let copied = files.map { "\"\($0)\"" }.joined(separator: ", ")
        try writeText(#"{"fix_id": "meccha-app-local-dxmt-renderer", "copied": [\#(copied)], "skipped_existing": []}"#,
                      to: shipping / ".macwin-dxmt-renderer.json")
        #expect(try planFixes(meccha, paths: paths)[1].applied)
        #expect(undoRetiredFixes(meccha, paths: paths) == [meccha.fixes[1]["title"]!.string!])
        #expect(!(shipping / "d3d11.dll").exists && !(shipping / "dxgi.dll").exists)
        #expect(undoRetiredFixes(meccha, paths: paths).isEmpty)
    }

    @Test func savedGameSettingsStillGetRetiredFixesUndone() throws {
        // Game Settings saved before the DXMT fix was retired: a copy of MECCHA's fixes without "retired".
        var draft = ProfileDraft(meccha)
        draft.arguments = "-d3d12 -windowed"
        let old = draft.profileJSON().dumps(sortKeys: false).replacingOccurrences(of: "\"retired\": true", with: "\"retired\": false")
        let user = temp.mkdir("user")
        try writeText(old, to: user / "meccha-chameleon.json")
        #expect(try loadProfileFile(user / "meccha-chameleon.json").fixes[1]["retired"]?.truthy == false)

        let loaded = loadAllProfiles(builtIn: shippedProfiles, user: user).profiles.first { $0.id == "meccha-chameleon" }!
        #expect(loaded.launchArguments == ["-d3d12", "-windowed"])  // their settings still win
        #expect(loaded.fixes[1]["retired"]?.truthy == true)          // but the retired fix stays retired
    }

    @Test func d3dmetalNeedsItsDirectX12Files() throws {
        let app = temp.url / "W.app"
        temp.renderers("W.app", ["d3dmetal"])
        #expect(rendererComplete(app, "d3dmetal"))
        temp.write("W.app/Contents/Frameworks/renderer/d3dmetal/wine/x86_64-windows/d3d12.dll", "")  // a placeholder
        #expect(!rendererComplete(app, "d3dmetal"))
    }

    @Test func manifestFromAnEarlierReleaseStillUndoes() throws {
        let game = installMeccha()
        try writeText("copied by 0.1.0a1", to: game / "msvcp140.dll")
        try writeText(#"{"fix_id": "meccha-app-local-vcrun2022-x64", "copied": ["msvcp140.dll"], "skipped_existing": []}"#,
                      to: game / ".macwin-vcrun2022-x64.json")
        #expect(try planFixes(meccha, paths: paths)[0].applied)
        #expect(try undoFixes(meccha, paths: paths, id: "meccha-app-local-vcrun2022-x64").contains("undone (1 removed)"))
        #expect(!(game / "msvcp140.dll").exists)
    }

    @Test func unknownFixIsRejected() {
        #expect(throws: MacWinError("Unknown fix 'typo'. Inspect available ids with `macwin fixes plan`.")) {
            try applyFixes(isaac, paths: paths, id: "typo")
        }
    }

    @Test func engineHasNoGameSpecificCode() throws {
        let source = read(URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent() / "Sources/MacWinKit/Fixes.swift").lowercased()
        for name in ["isaac", "meccha", "repentance", "enablemods"] { #expect(!source.contains(name)) }
    }
}

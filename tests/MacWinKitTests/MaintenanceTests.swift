import Foundation
import Testing
@testable import MacWinKit

@Suite struct MaintenanceTests {
    let temp = TempDir()
    let delete: (URL) throws -> Void = { url in if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }

    /// A wrapper attached to steam-main, with a built prefix, Windows Steam and one installed game.
    func wrapper(engine: String = testedEngineVersion, madeByMacWin: Bool = true) throws -> URL {
        let app = temp.mkdir("Apps/MacWin.app")
        writePlist(["CFBundleShortVersionString": "1.0"], to: app)
        if madeByMacWin { temp.write("Apps/MacWin.app/Contents/macwin-setup", "Created by macwin setup.\n") }
        temp.write("Apps/MacWin.app/Contents/SharedSupport/wine/version", engine + "\n")
        let prefix = "Apps/MacWin.app/Contents/SharedSupport/prefix"
        for file in ["system.reg", "user.reg", "drive_c/windows/win.ini", "drive_c/Program Files (x86)/Steam/steam.exe"] { temp.write("\(prefix)/\(file)") }
        temp.write("\(prefix)/drive_c/Program Files (x86)/Steam/steamapps/appmanifest_4704690.acf", "game")
        temp.write("\(prefix)/drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe", "x")
        try attachSikarugirWrapper("steam-main", wrapper: app, temp.paths)
        return app
    }

    @Test func spotsAWrapperThatIsNotTheTestedSet() throws {
        let app = try wrapper(engine: "wine sikarugir 10.0 (revision 8)")
        let v = wrapperVersions(app)
        #expect(!v.matchesTested && v.engine == "wine sikarugir 10.0 (revision 8)")
        #expect(v.difference?.contains("Wine engine 10.0 revision 8 (tested: 10.0 revision 6)") == true)
        #expect(v.difference?.contains("Sikarugir template 1.0 (tested: 1.0.11)") == true)
    }

    @Test func freshSetupKeepsSteamAndPutsItBack() throws {
        let app = try wrapper()
        let (template, engine) = testedFiles(temp.url / "Sikarugir")
        temp.write("Sikarugir/Template/\(template.lastPathComponent)/x"); temp.write("Sikarugir/Engines/\(engine.lastPathComponent)")
        temp.write("Sikarugir/Template/Template-1.0.2.app/x")  // someone's own Sikarugir template
        let name = try prepareFreshSetup(paths: temp.paths, keepSteam: true, files: temp.url / "Sikarugir", remove: delete, say: { _ in })
        #expect(name == "MacWin" && !app.exists)
        // Only MacWin's tested copies go; Sikarugir's other files stay, and an emptied folder goes too.
        #expect(!template.exists && !engine.exists && !(temp.url / "Sikarugir/Engines").exists)
        #expect((temp.url / "Sikarugir/Template/Template-1.0.2.app/x").exists)
        // The record still names the wrapper that's now in the Trash. Setup must not refuse because of it.
        try checkPrefixAvailable(defaultPrefixID, for: temp.url / "Elsewhere/MacWin Steam.app", paths: temp.paths)
        let kept = keptWindowsSteam(temp.paths)
        #expect((kept / "drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe").exists)
        // Setup builds a new wrapper with an empty prefix, then puts Steam back.
        let rebuilt = temp.mkdir("Apps/MacWin.app/Contents/SharedSupport/prefix").deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #expect(try restoreKeptWindowsSteam(into: rebuilt, paths: temp.paths))
        #expect(!kept.exists && findWindowsSteam(sikarugirPrefixPath(rebuilt)) != nil)
    }

    @Test func freshSetupCanReinstallSteamToo() throws {
        let app = try wrapper()
        _ = try prepareFreshSetup(paths: temp.paths, keepSteam: false, files: temp.url / "Sikarugir", remove: delete, say: { _ in })
        #expect(!app.exists && !keptWindowsSteam(temp.paths).exists)
    }

    @Test func uninstallCanKeepGamesAndSetupBringsThemBack() throws {
        _ = try wrapper()
        let kept = temp.url / "Kept Games"
        let at = try uninstallMacWin(paths: temp.paths, keepGames: true, keptGames: kept, files: temp.url / "Sikarugir",
                                     wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect(at == UninstallResult(keptGames: kept, leftWrapper: nil))
        #expect((kept / "common/MECCHA CHAMELEON/game.exe").exists && (kept / "appmanifest_4704690.acf").exists)
        #expect(!(temp.url / "Apps/MacWin.app").exists && !temp.paths.appSupport.exists)
        // A later Setup installs Steam into a new prefix and moves the kept games in.
        let prefix = temp.mkdir("New/prefix")
        temp.write("New/prefix/drive_c/Program Files (x86)/Steam/steam.exe")
        #expect(try restoreKeptGames(into: prefix, from: kept) == 1)
        #expect((prefix / "drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe").exists && !kept.exists)
    }

    @Test func uninstallKeepsGamesThatAStoppedFreshSetupSetAside() throws {
        _ = try wrapper()
        // Fresh Setup set Steam aside and moved the wrapper to the Trash, then stopped (no internet, say).
        _ = try prepareFreshSetup(paths: temp.paths, keepSteam: true, files: temp.url / "Sikarugir", remove: delete, say: { _ in })
        let kept = temp.url / "Kept Games"
        let at = try uninstallMacWin(paths: temp.paths, keepGames: true, keptGames: kept, files: temp.url / "Sikarugir",
                                     wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect(at.keptGames == kept && (kept / "common/MECCHA CHAMELEON/game.exe").exists && (kept / "appmanifest_4704690.acf").exists)
        #expect(!temp.paths.appSupport.exists)
    }

    @Test func uninstallLeavesAWrapperMacWinDidNotMake() throws {
        let app = try wrapper(madeByMacWin: false)  // attached with Use Existing Wrapper…
        let (template, engine) = testedFiles(temp.url / "Sikarugir")
        temp.write("Sikarugir/Template/\(template.lastPathComponent)/x"); temp.write("Sikarugir/Engines/\(engine.lastPathComponent)")
        let kept = temp.url / "Kept Games"
        let result = try uninstallMacWin(paths: temp.paths, keepGames: false, keptGames: kept, files: temp.url / "Sikarugir",
                                         wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect(result.keptGames == nil && result.leftWrapper?.standardizedFileURL.path == app.standardizedFileURL.path)
        // The wrapper, its Steam and games, and Sikarugir's files all stay; MacWin's own data goes.
        #expect((sikarugirPrefixPath(app) / "drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe").exists)
        #expect(template.exists && engine.exists && !kept.exists && !temp.paths.appSupport.exists)
    }

    @Test func uninstallCanRemoveACustomWrapperWhenAsked() throws {
        let app = try wrapper(madeByMacWin: false)
        let (template, _) = testedFiles(temp.url / "Sikarugir")
        temp.write("Sikarugir/Template/\(template.lastPathComponent)/x")
        let kept = temp.url / "Kept Games"
        let result = try uninstallMacWin(paths: temp.paths, keepGames: true, removeCustomWrapper: true, keptGames: kept,
                                         files: temp.url / "Sikarugir", wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect(result == UninstallResult(keptGames: kept, leftWrapper: nil))
        #expect(!app.exists && (kept / "common/MECCHA CHAMELEON/game.exe").exists)
        #expect(template.exists)  // Sikarugir's files came with that wrapper, not from MacWin
    }

    @Test func aWrapperOnADisconnectedDriveIsNeverReplaced() throws {
        let away = URL(fileURLWithPath: "/Volumes/MacWin-Test-Drive-\(UUID().uuidString)/Games/MacWin.app")
        #expect(disconnectedDrive(away) != nil && disconnectedDrive(temp.url / "MacWin.app") == nil)
        let record = try createPrefix(defaultPrefixID, temp.paths, runnerID: "sikarugir")
        var attached = record
        attached.wrapperPath = away
        try writePrefixRecord(attached)
        #expect(throws: MacWinError.self) { try checkPrefixAvailable(defaultPrefixID, for: self.temp.url / "New.app", paths: self.temp.paths) }
        #expect(throws: MacWinError.self) {
            try prepareFreshSetup(paths: self.temp.paths, keepSteam: true, files: self.temp.url / "Sikarugir", remove: self.delete, say: { _ in })
        }
    }

    @Test func uninstallWithoutKeepingGamesRemovesThem() throws {
        _ = try wrapper()
        let kept = temp.url / "Kept Games"
        #expect(try uninstallMacWin(paths: temp.paths, keepGames: false, keptGames: kept, files: temp.url / "Sikarugir",
                                    wrappers: temp.url / "Apps", remove: delete, say: { _ in }) == UninstallResult(keptGames: nil, leftWrapper: nil))
        #expect(!kept.exists && !(temp.url / "Apps/MacWin.app").exists)
    }

    /// A Wine engine folder with every file the check looks at.
    func engine(at wine: String) {
        for file in ["bin/wine", "bin/wineserver", "lib/wine/x86_64-unix/ntdll.so", "lib/wine/x86_64-unix/win32u.so",
                     "lib/wine/x86_64-windows/ntdll.dll", "lib/wine/x86_64-windows/kernel32.dll"] { temp.write("\(wine)/\(file)", "x") }
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: (temp.url / wine / "bin/wine").path)
    }

    @Test func engineCheckFindsMissingFilesAndAnEngineThatWontStart() throws {
        let app = try wrapper()
        let wine = "Apps/MacWin.app/Contents/SharedSupport/wine"
        engine(at: wine)
        #expect(checkEngine(app, run: { _ in RunResult(status: 0, output: "wine-10.0 (Sikarugir)\n") }) == EngineCheck(version: "wine-10.0 (Sikarugir)", problem: nil))
        #expect(checkEngine(app, run: { _ in RunResult(status: 1, output: "Bad CPU type in executable") }).problem?.contains("Bad CPU type") == true)
        temp.write("\(wine)/lib/wine/x86_64-unix/ntdll.so", "")  // an empty placeholder
        #expect(checkEngine(app, run: { _ in RunResult(status: 0, output: "wine-10.0") }).problem == "Missing or empty: ntdll.so")
    }

    @Test func replacingTheEngineKeepsSteamAndGames() throws {
        let app = try wrapper(engine: "wine sikarugir 10.0 (revision 8)")
        engine(at: "temp-engine/wswine.bundle")
        temp.write("temp-engine/wswine.bundle/version", testedEngineVersion + "\n")
        let archive = temp.url / "engine.tar.xz"
        #expect(run(["/usr/bin/tar", "-cJf", archive.path, "-C", (temp.url / "temp-engine").path, "wswine.bundle"]).status == 0)
        try replaceEngine(app, archive: archive, remove: delete, say: { _ in })
        #expect(wrapperVersions(app).engine == testedEngineVersion)
        #expect(checkEngine(app, run: { _ in RunResult(status: 0, output: "wine-10.0") }).problem == nil)
        #expect(findWindowsSteam(sikarugirPrefixPath(app)) != nil)
        #expect((sikarugirPrefixPath(app) / "drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe").exists)
        #expect(!(app / "Contents/SharedSupport/wine.macwin-new").exists)
    }
}

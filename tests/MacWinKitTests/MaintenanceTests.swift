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

    @Test func settingSteamAsideFromAnotherDiskLeavesNoHalfCopy() throws {
        let source = temp.mkdir("External/prefix"), kept = temp.url / "Support/kept-windows-steam"
        temp.write("External/prefix/drive_c/game.exe", "x")
        temp.write("External/prefix/drive_c/locked/save.dat", "y")
        let locked = source / "drive_c/locked"
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        // The copy fails partway: no partial folder is left, and the original is untouched.
        #expect(throws: MacWinError.self) { try moveWhole(source, to: kept, sameDisk: false) }
        #expect(!kept.exists && !(temp.url / "Support/kept-windows-steam.partial").exists)
        #expect((source / "drive_c/game.exe").exists)
        // Once it can copy, it moves everything and removes the original.
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
        try moveWhole(source, to: kept, sameDisk: false)
        #expect((kept / "drive_c/locked/save.dat").exists && !source.exists)
    }

    @Test func settingSteamAsideOnTheSameDiskIsARename() throws {
        let source = temp.mkdir("Wrapper/prefix"), kept = temp.url / "Support/kept-windows-steam"
        temp.write("Wrapper/prefix/drive_c/game.exe", "x")
        try moveWhole(source, to: kept)  // the temporary folder and Support are on one disk
        #expect((kept / "drive_c/game.exe").exists && !source.exists && !(temp.url / "Support/kept-windows-steam.partial").exists)
    }

    @Test func freshSetupKeepsSteamOnTheWrappersOwnDrive() throws {
        let app = try wrapper()
        let prefix = sikarugirPrefixPath(app)
        try keepWindowsSteam(prefix, of: app, paths: temp.paths, sameDisk: false)
        // It waits beside the wrapper, not in Application Support, and Setup knows to rebuild the wrapper there.
        let kept = temp.url / "Apps/MacWin kept Windows Steam"
        #expect(keptWindowsSteam(temp.paths) == kept && keptOnWrappersDrive(temp.paths) == kept)
        #expect((kept / "drive_c/Program Files (x86)/Steam/steam.exe").exists && !prefix.exists)
        // Putting it back clears the note, so the next Fresh Setup starts from Application Support again.
        try FileManager.default.removeItem(at: app)
        let rebuilt = temp.mkdir("Apps/MacWin.app/Contents/SharedSupport/prefix").deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #expect(try restoreKeptWindowsSteam(into: rebuilt, paths: temp.paths))
        #expect(!kept.exists && keptOnWrappersDrive(temp.paths) == nil && findWindowsSteam(sikarugirPrefixPath(rebuilt)) != nil)
    }

    @Test func uninstallKeepsGamesFromSteamKeptOnAnotherDrive() throws {
        let app = try wrapper()
        try keepWindowsSteam(sikarugirPrefixPath(app), of: app, paths: temp.paths, sameDisk: false)
        let keptGames = temp.url / "Kept Games"
        _ = try uninstallMacWin(paths: temp.paths, keepGames: true, keptGames: keptGames, files: temp.url / "Sikarugir",
                                wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect((keptGames / "common/MECCHA CHAMELEON/game.exe").exists)
        #expect(!(temp.url / "Apps/MacWin kept Windows Steam").exists)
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

    @Test func uninstallKeepsSavesAndWorkshopItemsAndSetupPutsThemBack() throws {
        let app = try wrapper()
        let prefix = sikarugirPrefixPath(app), steam = "drive_c/Program Files (x86)/Steam"
        let base = "Apps/MacWin.app/Contents/SharedSupport/prefix"
        temp.write("\(base)/\(steam)/steamapps/workshop/appworkshop_4704690.acf", "w")
        temp.write("\(base)/\(steam)/steamapps/workshop/content/4704690/1/map.dat", "m")
        temp.write("\(base)/\(steam)/userdata/42/4704690/remote/save.sav", "cloud")
        temp.write("\(base)/drive_c/users/Sikarugir/AppData/LocalLow/Studio/Game/save.json", "local")
        // Wine's user folders link to each other and can link out of the prefix: links move as links, never followed.
        temp.write("Outside/keep-me.txt", "mine")
        try FileManager.default.createSymbolicLink(atPath: (prefix / "drive_c/users/xmora").path, withDestinationPath: "Sikarugir")
        try FileManager.default.createSymbolicLink(atPath: (prefix / "drive_c/users/Sikarugir/Desktop").path, withDestinationPath: (temp.url / "Outside").path)
        let kept = temp.url / "Kept Games"
        _ = try uninstallMacWin(paths: temp.paths, keepGames: true, keptGames: kept, files: temp.url / "Sikarugir",
                                wrappers: temp.url / "Apps", remove: delete, say: { _ in })
        #expect((kept / "workshop/content/4704690/1/map.dat").exists && (kept / "Saves/Steam userdata/42/4704690/remote/save.sav").exists)
        #expect((kept / "Saves/Windows users/Sikarugir/AppData/LocalLow/Studio/Game/save.json").exists)
        #expect((temp.url / "Outside/keep-me.txt").exists)
        // A new install that already has its own user folders and link: saves merge in, nothing is replaced.
        let fresh = temp.mkdir("New/prefix")
        temp.write("New/prefix/\(steam)/steam.exe")
        temp.write("New/prefix/drive_c/users/Sikarugir/AppData/LocalLow/Studio/Game/settings.json", "new")
        try FileManager.default.createSymbolicLink(atPath: (fresh / "drive_c/users/xmora").path, withDestinationPath: "Sikarugir")
        #expect(try restoreKeptGames(into: fresh, from: kept) == 1)
        let game = fresh / "drive_c/users/Sikarugir/AppData/LocalLow/Studio/Game"
        #expect((game / "save.json").exists && (game / "settings.json").exists)
        #expect((fresh / "\(steam)/steamapps/workshop/content/4704690/1/map.dat").exists)
        #expect((fresh / "\(steam)/userdata/42/4704690/remote/save.sav").exists)
        #expect(!kept.exists && (temp.url / "Outside/keep-me.txt").exists)
    }

    @Test func freshSetupPutsTheNewlyDownloadedFilesWhereTheOldOnesWere() throws {
        _ = try wrapper()
        let files = temp.url / "Sikarugir", staged = files / ".macwin-fresh"
        let (oldTemplate, oldEngine) = testedFiles(files), (newTemplate, newEngine) = testedFiles(staged)
        temp.write("Sikarugir/Template/\(oldTemplate.lastPathComponent)/x", "old"); temp.write("Sikarugir/Engines/\(oldEngine.lastPathComponent)", "old")
        temp.write("Sikarugir/.macwin-fresh/Template/\(newTemplate.lastPathComponent)/x", "new")
        temp.write("Sikarugir/.macwin-fresh/Engines/\(newEngine.lastPathComponent)", "new")
        _ = try prepareFreshSetup(paths: temp.paths, keepSteam: true, files: files, replacement: staged, remove: delete, say: { _ in })
        #expect(try String(contentsOf: oldTemplate / "x", encoding: .utf8) == "new")
        #expect(try String(contentsOf: oldEngine, encoding: .utf8) == "new" && !staged.exists)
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

import Foundation
import Testing
@testable import MacWinKit

@Suite struct MaintenanceTests {
    let temp = TempDir()
    let delete: (URL) throws -> Void = { url in if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }

    /// A wrapper attached to steam-main, with a built prefix, Windows Steam and one installed game.
    func wrapper(engine: String = testedEngineVersion) throws -> URL {
        let app = temp.mkdir("Apps/MacWin.app")
        writePlist(["CFBundleShortVersionString": "1.0"], to: app)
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
        temp.write("Sikarugir/Template/Template-1.0.2.app/x"); temp.write("Sikarugir/Engines/old.tar.xz")
        let name = try prepareFreshSetup(paths: temp.paths, keepSteam: true, files: temp.url / "Sikarugir", remove: delete, say: { _ in })
        #expect(name == "MacWin" && !app.exists && !(temp.url / "Sikarugir/Template").exists)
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
        #expect(at == kept && (kept / "common/MECCHA CHAMELEON/game.exe").exists && (kept / "appmanifest_4704690.acf").exists)
        #expect(!(temp.url / "Apps/MacWin.app").exists && !temp.paths.appSupport.exists)
        // A later Setup installs Steam into a new prefix and moves the kept games in.
        let prefix = temp.mkdir("New/prefix")
        temp.write("New/prefix/drive_c/Program Files (x86)/Steam/steam.exe")
        #expect(try restoreKeptGames(into: prefix, from: kept) == 1)
        #expect((prefix / "drive_c/Program Files (x86)/Steam/steamapps/common/MECCHA CHAMELEON/game.exe").exists && !kept.exists)
    }

    @Test func uninstallWithoutKeepingGamesRemovesThem() throws {
        _ = try wrapper()
        let kept = temp.url / "Kept Games"
        #expect(try uninstallMacWin(paths: temp.paths, keepGames: false, keptGames: kept, files: temp.url / "Sikarugir",
                                    wrappers: temp.url / "Apps", remove: delete, say: { _ in }) == nil)
        #expect(!kept.exists && !(temp.url / "Apps/MacWin.app").exists)
    }
}

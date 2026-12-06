import Foundation
import Testing
@testable import MacWinKit

@Suite struct LaunchTests {
    let isaac = profile(id: "repentance", name: "Isaac", ids: [("base_game", 250900), ("dlc", 1426300)])
    let meccha = profile(id: "meccha-chameleon", name: "MECCHA", ids: [("game", 4704690)], launch: .object([
        ("default_executable", .string("Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe")),
        ("renderer", .string("d3dmetal")), ("arguments", .array([.string("-d3d11")])),
        ("env", .object([("DXVK_HUD", .string("1"))])),
    ]))

    @Test func missingPrefixIsABlocker() throws {
        let result = try buildDryRun(isaac, paths: TempDir().paths, runners: [])
        #expect(!result.ready)
        #expect(result.blockers.contains("Prefix 'steam-main' does not exist."))
    }

    @Test func blockedLaunchWritesSummary() throws {
        let temp = TempDir()
        let result = try launchProfile(isaac, paths: temp.paths, runners: [], say: { _ in })
        #expect(result.summary.status == "blocked")
        #expect(result.summaryPath.lastPathComponent == "latest.json")
        #expect(read(result.summaryPath).contains("\"status\": \"blocked\""))
    }

    @Test func plainWineUsesApplaunch() throws {
        let temp = TempDir()
        let prefix = prefixPath("steam-main", temp.paths)
        temp.write("Library/Application Support/MacWin/prefixes/steam-main/drive_c/Program Files (x86)/Steam/steam.exe")
        temp.write("Library/Application Support/MacWin/prefixes/steam-main/drive_c/Program Files (x86)/Steam/steamapps/appmanifest_250900.acf", acf(250900, "Isaac"))
        let wine = Runner(id: "wine", name: "Wine", path: URL(fileURLWithPath: "/usr/local/bin/wine"), warnings: ["Gatekeeper warning"])
        let result = try buildDryRun(isaac, paths: temp.paths, runners: [wine])
        #expect(result.ready)
        #expect(result.command!.argv.contains("-applaunch"))
        #expect(result.command!.env["WINEPREFIX"] == prefix.path)
        #expect(result.warnings == ["Gatekeeper warning"])
    }

    /// A Sikarugir wrapper with Windows Steam, attached to steam-main.
    func wrapper(_ temp: TempDir, plist: [String: Any] = [:]) throws -> URL {
        let app = temp.mkdir("MacWin.app")
        temp.write("MacWin.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe")
        temp.mkdir("MacWin.app/Contents/SharedSupport/wine/bin")
        temp.renderers("MacWin.app", ["d3dmetal"])
        writePlist(plist, to: app)
        try attachSikarugirWrapper("steam-main", wrapper: app, temp.paths)
        return app
    }

    let steamapps = "MacWin.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steamapps"

    @Test func wrapperUsesBundledWine() throws {
        let temp = TempDir()
        _ = try wrapper(temp)
        temp.write("\(steamapps)/appmanifest_250900.acf", acf(250900, "Isaac"))
        let result = try buildDryRun(isaac, paths: temp.paths, runners: [sikarugir])
        #expect(result.ready)
        #expect(result.command!.argv[0].hasSuffix("SharedSupport/wine/bin/wine"))
        #expect(result.command!.env["DYLD_FALLBACK_LIBRARY_PATH"] != nil)
    }

    @Test func directExecutableGetsRendererAndSyncEnv() throws {
        let temp = TempDir()
        let app = try wrapper(temp, plist: ["WINEESYNC": 1, "WINEMSYNC": 1, "DXVK": 0])
        temp.write("\(steamapps)/appmanifest_4704690.acf", acf(4704690, "MECCHA CHAMELEON"))
        let binary = temp.write("\(steamapps)/common/MECCHA CHAMELEON/Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe")
        let renderer = app / "Contents/Frameworks/renderer/d3dmetal/wine"
        let external = app / "Contents/Frameworks/renderer/d3dmetal/external"

        let command = try #require(try buildDryRun(meccha, paths: temp.paths, runners: [sikarugir]).command)
        #expect(!command.argv.contains("-applaunch"))
        #expect(command.argv[1] == binary.path && command.argv[2] == "-d3d11")
        #expect(command.env["SteamAppId"] == "4704690" && command.env["SteamGameId"] == "4704690")
        #expect(command.env["WINEDLLPATH_PREPEND"] == renderer.path)
        #expect(command.env["CX_D3DMETALPATH"] == external.path)
        #expect(command.env["CX_APPLEGPTK_LIBD3DSHARED_PATH"] == (external / "libd3dshared.dylib").path)
        #expect(command.env["WINEDLLPATH"] == nil && command.env["WINEDLLOVERRIDES"] == nil && command.env["DXVK"] == nil)
        #expect(command.env["WINEMSYNC"] == "1" && command.env["WINEESYNC"] == "1")
        #expect(command.env["DXVK_HUD"] == "1")
        #expect(command.env["DYLD_FALLBACK_LIBRARY_PATH"]!.contains(external.path))
        #expect(command.cwd.path == binary.deletingLastPathComponent().path)
        #expect(command.env.pairs.first?.0 == "WINEPREFIX")
    }

    @Test func missingRendererIsABlocker() throws {
        let temp = TempDir()
        let app = try wrapper(temp)
        try FileManager.default.removeItem(at: app / "Contents/Frameworks/renderer/d3dmetal")
        temp.write("\(steamapps)/appmanifest_4704690.acf", acf(4704690, "MECCHA CHAMELEON"))
        temp.write("\(steamapps)/common/MECCHA CHAMELEON/Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe")
        let result = try buildDryRun(meccha, paths: temp.paths, runners: [sikarugir])
        #expect(result.blockers.first?.contains("d3dmetal graphics layer is missing") == true)
    }

    @Test func tellsWhichGraphicsLayerARunningGameUses() {
        func lsof(_ files: String) -> ([String]) -> String { { _ in files } }
        let base = "n/Users/x/Applications/Sikarugir/MacWin.app/Contents/Frameworks/renderer"
        #expect(graphicsInUse(pids: [1], run: lsof("\(base)/d3dmetal/external/libd3dshared.dylib\n")) == .d3dmetal)
        #expect(graphicsInUse(pids: [1], run: lsof("\(base)/dxmt/wine/x86_64-unix/winemetal.so\n")) == .dxmt)
        #expect(graphicsInUse(pids: [1], run: lsof("n/x/lib/wine/x86_64-windows/wined3d.dll\n")) == .wine)
        #expect(graphicsInUse(pids: [1], run: lsof("n/usr/lib/libSystem.B.dylib\n")) == .unknown)
        #expect(GraphicsInUse(renderer: "d3dmetal") == .d3dmetal && GraphicsInUse(renderer: nil) == .wine)
    }

    @Test func repairUsesALocalTemplateWithoutDownloading() throws {
        let temp = TempDir()
        let app = try wrapper(temp)
        let files = temp.url / "Sikarugir"  // the test wrapper has D3DMetal only
        temp.renderers("Sikarugir/Template/Template-1.0.11.app")
        temp.write("Sikarugir/Engines/WS12WineSikarugir10.0_6.tar.xz")
        var said: [String] = []
        let result = try repairRenderersDownloadingIfNeeded(app, files: files) { said.append($0) }
        #expect(result.repaired == ["dxmt", "dxvk"] && result.stillMissing.isEmpty && said.isEmpty)  // nothing downloaded
        let again = try repairRenderersDownloadingIfNeeded(app, files: files) { said.append($0) }
        #expect(again.repaired.isEmpty && again.stillMissing.isEmpty)
    }

    @Test func emptyPlaceholderD3DMetalIsReplaced() throws {
        // Old Sikarugir templates have the folders but empty files; the game then can't create a D3D11 device.
        let temp = TempDir()
        let app = try wrapper(temp)
        for file in rendererFiles("d3dmetal") { temp.write("MacWin.app/Contents/Frameworks/renderer/d3dmetal/\(file)", "") }
        #expect(!rendererComplete(app, "d3dmetal"))
        temp.renderers("Sikarugir/Template/Template-1.0.11.app")
        temp.write("Sikarugir/Engines/WS12WineSikarugir10.0_6.tar.xz")
        #expect(repairRenderer(app, "d3dmetal", files: temp.url / "Sikarugir"))
        #expect(rendererComplete(app, "d3dmetal"))
    }

    @Test func repairsAMissingRendererFromATemplate() throws {
        let temp = TempDir()
        let app = try wrapper(temp)
        try FileManager.default.removeItem(at: app / "Contents/Frameworks/renderer/d3dmetal")
        let files = temp.url / "Sikarugir"
        temp.renderers("Sikarugir/Template/Template-1.0.11.app")
        temp.write("Sikarugir/Engines/WS12WineSikarugir10.0_6.tar.xz")
        #expect(repairRenderer(app, "d3dmetal", files: files))
        #expect(rendererComplete(app, "d3dmetal"))
        #expect(!repairRenderer(app, "nonexistent", files: files))
    }
}

@Suite struct SteamSessionTests {
    let log = """
    [2026-12-03 03:20:00] [Logged On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : processing complete
    [2026-12-03 03:34:00] [Logging Off, 4, 7] [U:1:1] LogOff()
    [2026-12-03 03:37:11] [Connecting, 4, 0] [U:1:1] PingWebSocketCM() starting...
    [2026-12-03 03:37:12] [Logging On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : [U:1:1] 'OK'
    [2026-12-03 03:37:12] [Logged On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : processing complete
    [2026-12-03 03:37:12] CClientJobGetClientUpdateHosts: cached version not expired
    """

    @Test func latestStateWins() {
        #expect(lastLoginState(log) == "Logged On")
        #expect(lastLoginState(log.components(separatedBy: "[2026-12-03 03:37")[0]) == "Logging Off")
        #expect(lastLoginState(log, since: logTimeFormat.date(from: "2026-12-03 03:40:00")) == nil)
        #expect(lastLoginState(log.replacingOccurrences(of: "\n", with: "\r\n")) == "Logged On")  // Steam writes CRLF
    }

    func command(_ argv: String...) -> LaunchCommand {
        LaunchCommand(env: Env(), argv: argv, cwd: URL(fileURLWithPath: "."), logPath: URL(fileURLWithPath: "log"))
    }

    @Test func onlyDirectLaunchesNeedRunningSteam() {
        #expect(needsRunningSteam(profile(launch: .object([("steam_required", .bool(true))])), command("wine", "game.exe")))
        #expect(!needsRunningSteam(profile(), command("wine", "steam.exe", "-applaunch", "1")))
        #expect(!needsRunningSteam(profile(launch: .object([("steam_required", .bool(false))])), command("wine", "game.exe")))
    }

    let prefix = URL(fileURLWithPath: "/Apps/Mine.app/Contents/SharedSupport/prefix")
    let mine = "/Apps/Mine.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/"
    let other = "/Apps/Other.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/"

    func fake(ps: String, lsof: String = "") -> ([String]) -> String { { $0[0] == "/bin/ps" ? ps : lsof } }

    @Test func steamRunningTellsWrappersApart() {
        #expect(steamRunning(prefix, run: fake(ps: "  101 \(mine)steam.exe -silent\n")))
        #expect(!steamRunning(prefix, run: fake(ps: "  101 \(other)steam.exe -silent\n  102 C:\\Program Files (x86)\\Steam\\steam.exe\n",
                                                lsof: "n\(other)steamclient.dll\n")))
        #expect(steamRunning(prefix, run: fake(ps: "  102 C:\\Program Files (x86)\\Steam\\steam.exe\n", lsof: "n\(mine)steamclient.dll\n")))
    }

    @Test func steamUIRunningNeedsTheMainWebHelper() {
        let web = "C:\\Program Files (x86)\\Steam\\bin\\cef\\cef.win64\\steamwebhelper.exe"
        #expect(steamUIRunning(run: fake(ps: "\(web) -lang=en_US -cachedir=x\n\(web) --type=renderer\n")))
        // After a crash only helpers are left, so Steam can't draw a window.
        #expect(!steamUIRunning(run: fake(ps: "\(web) --type=crashpad-handler\n\(web) --type=renderer\n")))
    }

    @Test func runningGamesFindsGamesFromThisPrefixOnly() {
        let isaac = URL(fileURLWithPath: mine + "steamapps/common/The Binding of Isaac Rebirth")
        let meccha = URL(fileURLWithPath: mine + "steamapps/common/MECCHA CHAMELEON")
        let ps = """
          201 C:\\Program Files (x86)\\Steam\\steamapps\\common\\The Binding of Isaac Rebirth\\isaac-ng.exe
          202 \(meccha.path)/Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe -d3d12
          203 C:\\Program Files (x86)\\Steam\\steam.exe -silent
        """
        let mineOpen = runningGames(prefix: prefix, installDirs: [isaac, meccha], run: fake(ps: ps, lsof: "n\(isaac.path)/resources/x.a\n"))
        #expect(mineOpen[isaac] == [201] && mineOpen[meccha] == [202])
        let otherOpen = runningGames(prefix: prefix, installDirs: [isaac], run: fake(ps: ps, lsof: "n\(other)steamapps/common/The Binding of Isaac Rebirth/x\n"))
        #expect(otherOpen.isEmpty)
    }
}

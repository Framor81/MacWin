import Foundation
import Testing
@testable import MacWinKit

@Suite struct InsightsTests {
    let temp = TempDir()

    @Test func preflightBlocksIntelAndFullDisks() {
        #expect(preflightIssues(freeBytes: 100_000_000_000, appleSilicon: true, macOSMajor: 15).isEmpty)
        let intel = preflightIssues(freeBytes: 100_000_000_000, appleSilicon: false, macOSMajor: 15)
        #expect(intel.count == 1 && intel[0].blocking && intel[0].detail.contains("Apple silicon"))
        let full = preflightIssues(freeBytes: 3_000_000_000, appleSilicon: true, macOSMajor: 15)
        #expect(full.count == 1 && full[0].blocking && full[0].title == "Only 3.0 GB free")
        let tight = preflightIssues(freeBytes: 12_000_000_000, appleSilicon: true, macOSMajor: 14)
        #expect(tight.count == 2 && !tight.contains(where: \.blocking))
    }

    @Test func readsRetinaModeFromTheRegistry() {
        let prefix = temp.mkdir("prefix")
        #expect(!retinaModeOn(prefix))
        temp.write("prefix/user.reg", """
        WINE REGISTRY Version 2

        [Software\\\\Wine\\\\Mac Driver] 1733400000
        #time=1db47a2b3c4d5e6
        "RetinaMode"="y"

        [Software\\\\Wine\\\\X11 Driver] 1733400000
        "RetinaMode"="n"
        """)
        #expect(retinaModeOn(prefix))
        temp.write("prefix/user.reg", "[Software\\\\Wine\\\\Mac Driver] 1\n\"RetinaMode\"=\"n\"\n")
        #expect(!retinaModeOn(prefix))
    }

    @Test func retinaIsTurnedOffOnlyIfMacWinTurnedItOn() {
        let prefix = temp.mkdir("prefix")
        var calls: [Bool] = []
        func registry(_ on: Bool) { temp.write("prefix/user.reg", "[Software\\\\Wine\\\\Mac Driver] 1\n\"RetinaMode\"=\"\(on ? "y" : "n")\"\n") }
        let set: (Bool) -> Void = { calls.append($0); registry($0) }

        applyRetina(true, prefix: prefix, setMode: set)    // a game asks: on, and MacWin remembers it did that
        applyRetina(true, prefix: prefix, setMode: set)    // already on: nothing to do
        applyRetina(false, prefix: prefix, setMode: set)   // MacWin turned it on, so it turns it off
        #expect(calls == [true, false] && !retinaMarker(prefix).exists)

        registry(true)                                     // switched on in Sikarugir's own settings
        calls = []
        applyRetina(false, prefix: prefix, setMode: set)
        #expect(calls.isEmpty && retinaModeOn(prefix))
    }

    @Test func findsGraphicsFilesNextToTheGame() {
        let exe = temp.write("Game/Binaries/Win64/Game-Win64-Shipping.exe")
        temp.write("Game/Binaries/Win64/dxgi.dll"); temp.write("Game/Binaries/Win64/D3D11.dll"); temp.write("Game/Binaries/Win64/tbb12.dll")
        temp.write("Game/Binaries/Win64/D3D12/D3D12Core.dll")  // Microsoft's DirectX 12 update is fine
        #expect(appLocalGraphicsDLLs(beside: exe) == ["D3D11.dll", "dxgi.dll"])
    }

    @Test func spotsGraphicsLoadedFromTheGameFolder() {
        let lsof = "p123\nn/W/renderer/d3dmetal/wine/x86_64-unix/d3d11.so\nn/W/steamapps/common/Game/Binaries/Win64/dxgi.dll\n"
        #expect(graphicsInUse(pids: [123], run: { _ in lsof }) == .gameFolder)
        let normal = "p123\nn/W/prefix/drive_c/windows/system32/dxgi.dll\nn/W/renderer/d3dmetal/external/libd3dshared.dylib\n"
        #expect(graphicsInUse(pids: [123], run: { _ in normal }) == .d3dmetal)
    }

    @Test func graphicsProblemsSayWhatToDo() {
        #expect(graphicsProblem(expected: .d3dmetal, used: .d3dmetal) == nil)
        #expect(graphicsProblem(expected: .d3dmetal, used: .unknown) == nil)
        #expect(graphicsProblem(expected: .d3dmetal, used: .wine)?.hasPrefix("D3DMetal didn't load") == true)
        #expect(graphicsProblem(expected: .d3dmetal, used: .gameFolder)?.contains("game's own folder") == true)
        #expect(graphicsProblem(expected: .d3dmetal, used: .dxmt) == "The game is using DXMT instead of D3DMetal. Check its Game Settings.")
    }

    @Test func collectsWineErrorsWithoutRepeats() {
        let log = temp.write("latest.log", """
        0024:fixme:ntdll:NtQuerySystemInformation not implemented
        0b9c:err:kerberos:kerberos_LsaApInitializePackage no Kerberos support, expect problems
        0024:err:d3d12:create_device Failed to create a device.
        0030:err:d3d12:create_device Failed to create a device.
        0024:err:module:import_dll Library steam_api64.dll not found
        """)
        #expect(logErrors(log) == ["err:d3d12:create_device Failed to create a device.", "err:module:import_dll Library steam_api64.dll not found"])
    }

    @Test func diagnosisTextIsReadyToPasteAndRedacted() {
        let text = diagnosisText(game: "PEAK", lines: [
            DiagnosisLine(ok: true, title: "Graphics in use", detail: "D3DMetal"),
            DiagnosisLine(ok: false, title: "Stays open", detail: "Closed after 8 seconds in \(NSHomeDirectory())/Games"),
        ], verdict: "Try DXMT.", mac: "Apple M4, macOS 15.6", setup: "Sikarugir template 1.0.11")
        #expect(text.hasPrefix("**MacWin diagnosis: PEAK**\nMac: Apple M4, macOS 15.6\nMacWin \(version); Sikarugir template 1.0.11"))
        #expect(text.contains("✅ Graphics in use: D3DMetal") && text.contains("⚠️ Stays open: Closed after 8 seconds in ~/Games"))
        #expect(text.hasSuffix("**Verdict:** Try DXMT."))
    }

    @Test func frameRateAndRetinaAreSavedPerGame() throws {
        var draft = ProfileDraft(appID: 3527290, name: "PEAK", programs: ["PEAK.exe"])
        draft.steamOverlay = false
        draft.fpsOverlay = true
        draft.fpsTopLeft = true
        draft.retina = true
        let url = try draft.save(to: temp.url)
        let profile = try loadProfileFile(url)
        #expect(profile.fpsOverlay && profile.retina && profile.env["MTL_HUD_ENABLED"] == "1")
        #expect(profile.fpsTopLeft && profile.env["MTL_HUD_ALIGNMENT"] == "topleft")
        #expect(overlayBlocked(profile.env["WINEDLLOVERRIDES"]))
        var back = ProfileDraft(profile)
        #expect(back.fpsOverlay && back.fpsTopLeft && back.retina)
        back.fpsTopLeft = false
        let topRight = try loadProfileFile(try back.save(to: temp.url))
        #expect(topRight.fpsOverlay && topRight.env["MTL_HUD_ALIGNMENT"] == nil)
        back.fpsOverlay = false
        back.retina = false
        let off = try loadProfileFile(try back.save(to: temp.url))
        #expect(!off.fpsOverlay && !off.retina && off.env["MTL_HUD_ENABLED"] == nil)
    }

    @Test func aGraphicsLayerCanBeTriedWithoutSaving() throws {
        let draft = ProfileDraft(appID: 3527290, name: "PEAK", programs: ["PEAK.exe"])
        let profile = try loadProfileFile(try draft.save(to: temp.url))
        let tried = profile.with(renderer: "dxmt")
        #expect(tried.renderer == "dxmt" && tried.defaultExecutable == "PEAK.exe" && profile.renderer == "d3dmetal")
        #expect(profile.with(renderer: nil).renderer == nil)
    }
}

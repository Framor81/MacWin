import Foundation
import Testing
@testable import MacWinKit

@Suite struct ProfileDraftTests {
    @Test func findsTheMainProgram() {
        let temp = TempDir()
        // Unity: the exe next to its _Data folder wins over the crash handler.
        temp.write("Unity/UnityCrashHandler64.exe"); temp.write("Unity/Lethal Company.exe"); temp.mkdir("Unity/Lethal Company_Data")
        #expect(findPrograms(in: temp.url / "Unity") == ["Lethal Company.exe"])
        // Unreal: the shipping exe deep inside wins over the launcher at the top.
        temp.write("Unreal/Game.exe"); temp.write("Unreal/Game/Binaries/Win64/Game-Win64-Shipping.exe")
        temp.write("Unreal/Engine/Binaries/Win64/CrashReportClient.exe")
        #expect(findPrograms(in: temp.url / "Unreal") == ["Game/Binaries/Win64/Game-Win64-Shipping.exe", "Game.exe"])
        // Neither: the shallowest program, skipping tools and installers.
        temp.write("Other/isaac-ng.exe"); temp.write("Other/tools/RoomEditor/RoomEditor.exe"); temp.write("Other/setup.exe")
        #expect(findPrograms(in: temp.url / "Other") == ["isaac-ng.exe"])
    }

    @Test(arguments: [("Lethal Company", "lethal-company"), ("R.E.P.O.", "repo"), ("PEAK", "peak"),
                      ("Tom Clancy's Rainbow Six: Siege", "tom-clancys-rainbow-six-siege"), ("無限", "steam-42")])
    func idsComeFromNames(name: String, id: String) {
        #expect(ProfileDraft.makeID(name, appID: 42) == id)
    }

    @Test func newGameDraftSavesAValidProfile() throws {
        let temp = TempDir()
        var draft = ProfileDraft(appID: 1966720, name: "Lethal Company", programs: ["Lethal Company.exe"])
        draft.arguments = "-force-d3d11"
        draft.tip = "Play in fullscreen."
        draft.result = .worksWithTip
        let url = try draft.save(to: temp.url)
        #expect(url.lastPathComponent == "lethal-company.json")
        let profile = try loadProfileFile(url)
        #expect(profile.defaultExecutable == "Lethal Company.exe" && profile.renderer == "d3dmetal")
        #expect(profile.launchArguments == ["-force-d3d11"] && profile.notes == ["Play in fullscreen."])
        #expect(profile.status?["rating"]?.string == "tweaks-required")
        #expect(ProfileDraft(profile) == draft)
    }

    @Test func existingProfilesRoundTripWithTheirFixes() throws {
        let temp = TempDir()
        for id in ["meccha-chameleon", "repentance", "raft"] {
            let original = shipped(id)
            let url = try ProfileDraft(original).save(to: temp.url)
            let again = try loadProfileFile(url)
            #expect(again.steamAppIDs.elementsEqual(original.steamAppIDs, by: { $0 == $1 }))
            #expect(again.fixes.count == original.fixes.count && again.defaultExecutable == original.defaultExecutable)
            #expect(again.launchArguments == original.launchArguments && again.renderer == original.renderer)
        }
    }

    @Test func throughSteamAndWineDefaultsAreValidToo() throws {
        var draft = ProfileDraft(appID: 7, name: "Some Game", programs: [])
        draft.renderer = nil
        #expect(draft.program == nil)
        let profile = try loadProfileFile(try draft.save(to: TempDir().url))
        #expect(profile.defaultExecutable == nil && profile.renderer == nil)
    }

    @Test func steamOverlayCanBeTurnedOffPerGame() throws {
        let temp = TempDir()
        var draft = ProfileDraft(appID: 648800, name: "Raft", programs: ["Raft.exe"])
        #expect(draft.steamOverlay)
        draft.steamOverlay = false
        let profile = try loadProfileFile(try draft.save(to: temp.url))
        #expect(profile.env["WINEDLLOVERRIDES"] == "gameoverlayrenderer,gameoverlayrenderer64=d")
        var again = ProfileDraft(profile)
        #expect(!again.steamOverlay && again == draft)
        again.steamOverlay = true  // back on: the override goes away
        #expect(try loadProfileFile(try again.save(to: temp.url)).env["WINEDLLOVERRIDES"] == nil)
    }

    @Test func overlaySwitchKeepsOtherOverrides() {
        #expect(withOverlay("d3d9=n", blocked: true) == "d3d9=n;gameoverlayrenderer,gameoverlayrenderer64=d")
        #expect(withOverlay("d3d9=n;gameoverlayrenderer,gameoverlayrenderer64=d", blocked: false) == "d3d9=n")
        #expect(overlayBlocked("x=n; gameoverlayrenderer,gameoverlayrenderer64=d") && !overlayBlocked(nil))
    }

    @Test func shareLinkFillsTheIssueForm() {
        let draft = ProfileDraft(appID: 1966720, name: "Lethal Company", programs: ["Lethal Company.exe"])
        let items = URLComponents(url: draft.shareURL(macOS: "15.7"), resolvingAgainstBaseURL: false)!.queryItems!
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        #expect(value("template") == "game_profile.yml")
        #expect(value("game") == "Lethal Company, 1966720")
        #expect(value("profile")?.contains("\"default_executable\": \"Lethal Company.exe\"") == true)
        #expect(value("tested")?.contains("macOS 15.7.") == true)
    }
}

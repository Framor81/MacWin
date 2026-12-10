import Foundation
import Testing
@testable import MacWinKit

struct WillItRunTests {
    @Test func aPastedStoreLinkLooksUpThatGame() throws {
        #expect(steamAppID(inLink: "https://store.steampowered.com/app/1966720/Lethal_Company/") == 1966720)
        #expect(steamAppID(inLink: "Lethal Company") == nil)
        #expect(storeRequest(for: "https://store.steampowered.com/app/1966720/")?.absoluteString.contains("appdetails?appids=1966720") == true)
        let search = try #require(storeRequest(for: " elden ring "))
        #expect(search.absoluteString.hasPrefix(storeSearchURL) && search.absoluteString.contains("term=elden%20ring"))
        #expect(storeRequest(for: "  ") == nil)
    }

    @Test func readsBothKindsOfStoreAnswer() {
        let search = #"{"total":2,"items":[{"type":"app","name":"ELDEN RING","id":1245620,"tiny_image":"https://x/1.jpg","platforms":{"windows":true,"mac":false}},{"type":"sub","name":"Bundle","id":9}]}"#
        #expect(parseStoreAnswer(Data(search.utf8)) == [StoreGame(id: 1245620, name: "ELDEN RING", hasMacVersion: false, image: URL(string: "https://x/1.jpg"))])
        let details = #"{"1966720":{"success":true,"data":{"name":"Lethal Company","steam_appid":1966720,"platforms":{"mac":false}}}}"#
        #expect(parseStoreAnswer(Data(details.utf8)).map(\.name) == ["Lethal Company"])
        #expect(parseStoreAnswer(Data("not json".utf8)).isEmpty)
    }

    @Test func verdictsPreferTestedProfilesThenAntiCheat() throws {
        let list = parseAntiCheatList(Data(#"[{"name":"Elden Ring","anticheats":["Easy Anti-Cheat"],"storeIds":{"steam":"1245620"}},{"name":"No Steam","anticheats":["BattlEye"]}]"#.utf8))
        #expect(list == [1245620: ["Easy Anti-Cheat"]])
        let profiles = loadProfiles()
        let peak = try #require(profiles.first { $0.id == "peak" })
        #expect(verdict(for: StoreGame(id: peak.primaryAppID, name: "PEAK", hasMacVersion: false, image: nil), profiles: profiles, antiCheat: list) == .works(tip: peak.notes.first))
        #expect(verdict(for: StoreGame(id: 1245620, name: "ELDEN RING", hasMacVersion: false, image: nil), profiles: profiles, antiCheat: list) == .antiCheat(["Easy Anti-Cheat"]))
        #expect(verdict(for: StoreGame(id: 1245620, name: "ELDEN RING", hasMacVersion: true, image: nil), profiles: profiles, antiCheat: list) == .macVersion)
        #expect(verdict(for: StoreGame(id: 7, name: "Other", hasMacVersion: false, image: nil), profiles: profiles, antiCheat: list) == .untested(nil))
    }

    @Test func readsWhatTheStoreSaysAboutAGame() throws {
        let battlefield = #"{"1517290":{"success":true,"data":{"type":"game","is_free":false,"categories":[{"id":1},{"id":49},{"id":36}],"drm_notice":"EA online activation and EA app software installation and background use required.","pc_requirements":{"minimum":"<strong>DirectX:</strong> Version 12<br>"}}}}"#
        let details = try #require(parseGameDetails(Data(battlefield.utf8)))
        #expect(details == GameDetails(type: "game", onlinePvP: true, launcher: "the EA app", directX: 12))
        #expect(outlook(details).chance == .poor)
        let redsec = #"{"3028330":{"success":true,"data":{"type":"game","is_free":true,"categories":[{"id":2},{"id":36}],"legal_notice":"Internet connection; EA Account; Steam Account required."}}}"#
        let free = try #require(parseGameDetails(Data(redsec.utf8)))
        #expect(free.launcher == "the EA app" && outlook(free).chance == .poor)
        let secure = #"{"1":{"success":true,"data":{"type":"game","pc_requirements":{"minimum":"Secure Boot must be enabled"},"detailed_description":"Protected by Easy Anti-Cheat."}}}"#
        #expect(parseGameDetails(Data(secure.utf8))?.antiCheat == ["Easy Anti-Cheat", "kernel anti-cheat (it needs Secure Boot)"])
        let words = #"{"1":{"success":true,"data":{"type":"game","detailed_description":"Lead the vanguard, throw a javelin, watch bullets ricochet."}}}"#
        #expect(parseGameDetails(Data(words.utf8))?.antiCheat == [])
        // Copyright lines and ordinary words that contain a launcher's name don't count.
        let copyright = #"{"1":{"success":true,"data":{"type":"game","drm_notice":"Restrictions in your area apply.","legal_notice":"© Ubisoft Entertainment. Rockstar is a trademark."}}}"#
        #expect(parseGameDetails(Data(copyright.utf8))?.launcher == nil)
        let soundtrack = #"{"598190":{"success":true,"data":{"type":"music"}}}"#
        #expect(parseGameDetails(Data(soundtrack.utf8))?.type == "music")
    }

    @Test func untestedGamesGetAnOutlookAndStorePageAntiCheatCounts() {
        let game = StoreGame(id: 7, name: "Other", hasMacVersion: false, image: nil)
        #expect(verdict(for: game, profiles: [], antiCheat: [:], details: GameDetails(type: "game", antiCheat: ["BattlEye"])) == .antiCheat(["BattlEye"]))
        let solo = GameDetails(type: "game", singlePlayer: true)
        #expect(verdict(for: game, profiles: [], antiCheat: [:], details: solo) == .untested(outlook(solo)))
        // AreWeAntiCheatYet's list wins over the store page.
        #expect(verdict(for: game, profiles: [], antiCheat: [7: ["Easy Anti-Cheat"]], details: solo) == .antiCheat(["Easy Anti-Cheat"]))
    }

    @Test func outlooksFavorSinglePlayerGames() {
        let solo = outlook(GameDetails(type: "game", singlePlayer: true, directX: 11))
        #expect(solo.chance == .good && solo.reasons.contains("Uses DirectX 11, which runs well under Wine."))
        #expect(outlook(GameDetails(type: "game", isFree: true, onlinePvP: true)).chance == .poor)
        #expect(outlook(GameDetails(type: "game", singlePlayer: true, onlinePvP: true)).chance == .fair)
        #expect(outlook(GameDetails(type: "game", isFree: true, singlePlayer: true)).reasons.last == "It's free, so trying it costs nothing.")
    }
}

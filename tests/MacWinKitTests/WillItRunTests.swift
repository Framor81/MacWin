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
        #expect(verdict(for: StoreGame(id: 7, name: "Other", hasMacVersion: false, image: nil), profiles: profiles, antiCheat: list) == .untested)
    }

    @Test func onlyNamesThatExtendAnotherResultNeedADLCCheck() {
        let games = ["ELDEN RING", "ELDEN RING NIGHTREIGN", "ELDEN RING Shadow of the Erdtree", "Eldenhold"].enumerated()
            .map { StoreGame(id: $0.offset, name: $0.element, hasMacVersion: false, image: nil) }
        #expect(possibleDLC(games).map(\.name) == ["ELDEN RING NIGHTREIGN", "ELDEN RING Shadow of the Erdtree"])
        #expect(appType(Data(#"{"2778580":{"success":true,"data":{"type":"dlc","name":"Shadow"}}}"#.utf8)) == "dlc")
    }
}

import Foundation
import Testing
@testable import MacWinKit

struct AntiCheatTests {
    let temp = TempDir()

    private func game(_ files: [String]) throws -> URL {
        let dir = temp.url / UUID().uuidString
        for file in files {
            let url = dir / file
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        return dir
    }

    @Test func findsAntiCheatByItsFiles() throws {
        #expect(detectAntiCheat(in: try game(["Game.exe", "EasyAntiCheat/Settings.json"])) == "Easy Anti-Cheat")
        #expect(detectAntiCheat(in: try game(["start_protected_game.exe"])) == "Easy Anti-Cheat")
        #expect(detectAntiCheat(in: try game(["Shooter/Binaries/Win64/BattlEye/BEClient_x64.dll"])) == "BattlEye")
    }

    @Test func plainGamesHaveNone() throws {
        #expect(detectAntiCheat(in: try game(["PEAK.exe", "PEAK_Data/level0", "MonoBleedingEdge/x.dll"])) == nil)
        #expect(detectAntiCheat(in: temp.url / "missing") == nil)
    }

    @Test func lastPlayedComesFromSteamsManifest() throws {
        let url = temp.url / "appmanifest_1.acf"
        try "\"AppState\"\n{\n\t\"appid\"\t\t\"1\"\n\t\"name\"\t\t\"PEAK\"\n\t\"LastPlayed\"\t\t\"1700000000\"\n}\n".write(to: url, atomically: true, encoding: .utf8)
        #expect(try loadAppManifest(url).lastPlayed == Date(timeIntervalSince1970: 1_700_000_000))
        try "\"AppState\"\n{\n\t\"appid\"\t\t\"1\"\n\t\"LastPlayed\"\t\t\"0\"\n}\n".write(to: url, atomically: true, encoding: .utf8)
        #expect(try loadAppManifest(url).lastPlayed == nil)
    }
}

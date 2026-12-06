import Foundation
import Testing
@testable import MacWinKit

@Suite struct ReportTests {
    @Test func removesPersonalDetails() {
        let text = """
        \(NSHomeDirectory())/Library/Logs/MacWin/raft/latest.log
        User_76561198255015850 signed in as [U:1:294750122], mail someone@example.com
        C:\\users\\\(NSUserName())\\AppData\\LocalLow
        """
        let clean = redact(text)
        #expect(!clean.contains(NSHomeDirectory()) && clean.hasPrefix("~/Library"))
        #expect(!clean.contains("76561198255015850") && clean.contains("<steam-id>"))
        #expect(!clean.contains("294750122") && !clean.contains("someone@example.com"))
        #expect(!clean.contains("users\\\(NSUserName())"))
    }

    @Test func logTailDropsWineNoiseAndStaysShort() {
        let temp = TempDir()
        let lines = (1...200).map { $0 % 2 == 0 ? "0120:fixme:ntdll:thing \($0)" : "line \($0)" }.joined(separator: "\n")
        temp.write("latest.log", lines)
        let tail = logTail(temp.url / "latest.log", lines: 5)
        #expect(!tail.contains("fixme") && tail.hasSuffix("line 199") && tail.split(separator: "\n").count == 5)
    }

    @Test func describesTheMacWithoutIdentifyingIt() {
        let mac = macDescription(macOS: "15.7")
        #expect(mac.contains(chipName()) && mac.contains(" GB memory") && mac.hasSuffix("macOS 15.7"))
        #expect(mac.range(of: #"\(\w+\d+,\d+\)"#, options: .regularExpression) != nil)  // model identifier like (Mac16,12)
        #expect(!mac.contains(Host.current().localizedName ?? "\u{0}"))  // never the computer's name
    }

    @Test func plusSignsSurviveTheLink() {
        var c = URLComponents(string: "https://github.com/x/y/issues/new")!
        c.queryItems = [URLQueryItem(name: "logs", value: "Copy VC++ 2015")]
        #expect(c.formURL.absoluteString.contains("VC%2B%2B") && !c.formURL.absoluteString.contains("++"))
    }

    @Test func gameReportUsesTheCompatibilityForm() {
        let raft = shipped("raft")
        let url = problemReportURL(game: raft, steam: "Signed in", paths: TempDir().paths, macOS: "15.7")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        #expect(value("template") == "compatibility.yml" && value("game") == "Raft, 648800")
        #expect(value("environment")?.contains("macOS 15.7") == true && value("versions")?.contains("MacWin \(version)") == true)
        #expect(value("environment")?.contains("GB memory") == true)
        #expect(value("logs")?.contains("Game settings: starts `Raft.exe`") == true)
        #expect(value("logs")?.contains("MacWin's built-in settings") == true && value("logs")?.contains("Fixes applied: none") == true)
        #expect(value("logs")?.contains("Graphics in use at last launch: not checked yet") == true)
        #expect(value("details") == nil)  // left for the person to type in
    }
}

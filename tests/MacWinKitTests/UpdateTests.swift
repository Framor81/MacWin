import Foundation
import Testing
@testable import MacWinKit

@Suite struct UpdateTests {
    func release(_ url: String, digest: String = "sha256:abc123") -> Data {
        Data(#"""
        {"tag_name": "v0.2.5", "name": "MacWin 0.2.5", "body": "Notes", "html_url": "https://github.com/Framor81/MacWin/releases/tag/v0.2.5",
         "assets": [{"name": "SHA256SUMS", "size": 83, "digest": "sha256:ffff", "browser_download_url": "https://github.com/Framor81/MacWin/releases/download/v0.2.5/SHA256SUMS"},
                    {"name": "MacWin-0.2.5.zip", "size": 1100000, "digest": "\#(digest)", "browser_download_url": "\#(url)"}]}
        """#.utf8)
    }

    @Test func readsTheReleaseAndItsChecksum() throws {
        let r = try parseAppRelease(release("https://github.com/Framor81/MacWin/releases/download/v0.2.5/MacWin-0.2.5.zip"))
        #expect(r.version == "0.2.5" && r.sha256 == "abc123" && r.size == 1_100_000)
        #expect(r.zip.lastPathComponent == "MacWin-0.2.5.zip" && r.notes == "Notes")
    }

    @Test func refusesDownloadsFromElsewhereOrWithoutAChecksum() {
        #expect(throws: (any Error).self) { try parseAppRelease(release("https://example.com/MacWin-0.2.5.zip")) }
        #expect(throws: (any Error).self) {
            try parseAppRelease(release("https://github.com/Framor81/MacWin/releases/download/v0.2.5/MacWin-0.2.5.zip", digest: ""))
        }
    }

    @Test(arguments: [("0.2.5", "0.2.4", true), ("0.2.10", "0.2.9", true), ("0.3.0", "0.2.12", true),
                      ("0.2.4", "0.2.4", false), ("0.2.3", "0.2.4", false)])
    func comparesVersionsAsNumbers(candidate: String, current: String, newer: Bool) {
        #expect(isNewer(candidate, than: current) == newer)
    }
}

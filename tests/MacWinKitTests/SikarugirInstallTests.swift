import Foundation
import Testing
@testable import MacWinKit

@Suite struct SikarugirInstallTests {
    func release(_ assets: String) -> Data { Data(#"{"tag_name": "v1.0.2", "assets": [\#(assets)]}"#.utf8) }

    @Test func picksTheCreatorDownloadAndItsChecksum() throws {
        let json = release(#"""
            {"name": "notes.txt", "size": 5, "browser_download_url": "https://github.com/Sikarugir-App/Creator/releases/download/v1.0.2/notes.txt"},
            {"name": "Creator-v1.0.2.tar.xz", "size": 792420, "digest": "sha256:e7852e78",
             "browser_download_url": "https://github.com/Sikarugir-App/Creator/releases/download/v1.0.2/Creator-v1.0.2.tar.xz"}
            """#)
        let r = try parseCreatorRelease(json)
        #expect(r.version == "1.0.2" && r.size == 792420 && r.sha256 == "e7852e78")
        #expect(r.url.lastPathComponent == "Creator-v1.0.2.tar.xz")
    }

    @Test func refusesDownloadsFromAnywhereElse() {
        let json = release(#"{"name": "Creator-v1.0.2.tar.xz", "size": 1, "browser_download_url": "https://sikarugir.example/Creator-v1.0.2.tar.xz"}"#)
        #expect(throws: (any Error).self) { try parseCreatorRelease(json) }
    }
}

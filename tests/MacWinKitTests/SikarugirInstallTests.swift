import Foundation
import Testing
@testable import MacWinKit

@Suite struct SikarugirInstallTests {
    @Test func downloadsOnlyWhatIsMissing() {
        let temp = TempDir()
        #expect(missingSikarugirFiles(temp.url) == [testedTemplate, testedEngine])
        temp.mkdir("Template/Template-1.0.2.app/Contents")  // too old: no D3DMetal, so it doesn't count
        #expect(missingSikarugirFiles(temp.url) == [testedTemplate, testedEngine])
        for renderer in ["d3dmetal", "dxmt", "dxvk"] { temp.write("Template/Template-1.0.29.app/Contents/Frameworks/renderer/\(renderer)/wine/x") }
        #expect(missingSikarugirFiles(temp.url) == [testedEngine])  // any complete template Creator left is fine
        temp.write("Engines/WS12WineSikarugir11.0_1.tar.xz")
        #expect(missingSikarugirFiles(temp.url).isEmpty)
    }

    @Test func pinnedFilesComeFromSikarugirsOwnReleases() {
        for file in [testedTemplate, testedEngine] {
            #expect(file.url.host == "github.com" && file.url.path.hasPrefix("/Sikarugir-App/"))
            #expect(file.sha256.count == 64 && file.size > 50_000_000)
        }
    }
}

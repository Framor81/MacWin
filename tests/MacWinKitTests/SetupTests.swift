import Foundation
import Testing
@testable import MacWinKit

@Suite struct SetupTests {
    let temp = TempDir()
    let files: URL
    let app: URL

    init() throws {
        files = temp.url / "Sikarugir"
        for version in ["1.0.9", "1.0.11"] {
            let template = temp.mkdir("Sikarugir/Template/Template-\(version).app")
            temp.mkdir("Sikarugir/Template/Template-\(version).app/Contents/SharedSupport")
            temp.renderers("Sikarugir/Template/Template-\(version).app")
            writePlist(["CFBundleIdentifier": "template", "Program Name and Path": "/nothing.exe"], to: template)
        }
        // A tiny engine archive with the same layout as Sikarugir's.
        let staging = temp.mkdir("staging")
        temp.write("staging/wswine.bundle/bin/wine", "#!/bin/sh\n")
        temp.mkdir("Sikarugir/Engines")
        let tar = run(["/usr/bin/tar", "-cJf", (files / "Engines/WS12WineSikarugir10.0_6.tar.xz").path, "-C", staging.path, "wswine.bundle"])
        #expect(tar.status == 0)
        app = temp.mkdir("Apps") / "Test.app"
    }

    @Test func skipsTemplatesWithoutD3DMetalAndPrefersTheTestedOne() throws {
        temp.mkdir("Sikarugir/Template/Template-1.0.2.app/Contents")  // older than D3DMetal
        temp.renderers("Sikarugir/Template/Template-1.0.29.app")
        #expect(try findSikarugirFiles(files).template.lastPathComponent == "Template-1.0.11.app")
        try FileManager.default.removeItem(at: files / "Template/Template-1.0.11.app")
        #expect(try findSikarugirFiles(files).template.lastPathComponent == "Template-1.0.29.app")
    }

    @Test func newestComparesVersionsAsNumbers() throws {
        let (template, engine) = try findSikarugirFiles(files)
        #expect(template.lastPathComponent == "Template-1.0.11.app")
        #expect(engine.lastPathComponent == "WS12WineSikarugir10.0_6.tar.xz")
    }

    @Test func missingFilesSayHowToGetThem() {
        #expect(throws: MacWinError.self) { try findSikarugirFiles(temp.url / "empty") }
        do { _ = try findSikarugirFiles(temp.url / "empty") } catch { #expect("\(error)".contains("macwin sikarugir install")) }
    }

    @Test func createsWrapperOnce() throws {
        let (template, engine) = try findSikarugirFiles(files)
        #expect(try createWrapper(template: template, engine: engine, app: app, name: "My Steam").hasPrefix("created"))
        #expect(wineBinary(app).exists)
        #expect(readPlist(app)?["CFBundleName"] as? String == "My Steam")
        #expect(madeBySetup(app))
        #expect(!(app.deletingLastPathComponent() / "Test.app.macwin-partial").exists)
        #expect(try createWrapper(template: template, engine: engine, app: app, name: "My Steam") == "already created")
    }

    @Test func refusesAnAppItDidNotMake() throws {
        let (template, engine) = try findSikarugirFiles(files)
        writePlist(["CFBundleIdentifier": "com.someone.app"], to: app)
        do {
            _ = try createWrapper(template: template, engine: engine, app: app, name: "Test")
            Issue.record("expected a refusal")
        } catch { #expect("\(error)".contains("wasn't made by")) }
    }

    @Test func refusesPrefixAttachedToAnotherWrapper() throws {
        let other = temp.mkdir("Other.app")
        try attachSikarugirWrapper("steam-main", wrapper: other, temp.paths)
        func setup() throws { _ = try runSetup(name: "Test", prefixID: "steam-main", paths: temp.paths, files: files, wrappers: app.deletingLastPathComponent()) { _ in } }
        do { try setup(); Issue.record("expected a refusal") } catch { #expect("\(error)".contains("already uses")) }
        temp.write("Other.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe", "MZ")
        do { try setup(); Issue.record("expected a refusal") } catch { #expect("\(error)".contains("Already set up")) }
        // Once that wrapper is gone (in the Trash after Fresh Setup), the record is stale and doesn't block Setup.
        try FileManager.default.removeItem(at: other)
        try checkPrefixAvailable("steam-main", for: app, paths: temp.paths)
    }

    @Test func builtPrefixIsSkipped() throws {
        temp.mkdir("Apps/Test.app/Contents/SharedSupport/prefix/drive_c/windows")
        temp.write("Apps/Test.app/Contents/SharedSupport/prefix/system.reg", "x")
        temp.write("Apps/Test.app/Contents/SharedSupport/prefix/user.reg", "x")
        // No launcher exists here, so anything but a skip would throw.
        #expect(try buildPrefix(app: app, log: temp.url / "log") == "already built")
    }

    @Test func installerValidation() throws {
        let installer = temp.url / "SteamSetup.exe"
        try Data("MZ".utf8 + Data(count: 2_000_000)).write(to: installer)
        #expect(validInstaller(installer))
        try Data("<html>".utf8 + Data(count: 2_000_000)).write(to: installer)
        #expect(!validInstaller(installer))
        try Data("MZ".utf8).write(to: installer)
        #expect(!validInstaller(installer))
    }

    @Test func savedInstallerSkipsDownloadAndBadDownloadIsNotKept() throws {
        let saved = temp.url / "SteamSetup.exe"
        try Data("MZ".utf8 + Data(count: 2_000_000)).write(to: saved)
        #expect(try getSteamInstaller(saved, download: { _, _ in Issue.record("should not download") }) == "using the saved copy")

        let fresh = temp.url / "installers/SteamSetup.exe"
        do {
            _ = try getSteamInstaller(fresh, download: { _, to in try Data("<html>error</html>".utf8).write(to: to) })
            Issue.record("expected a refusal")
        } catch { #expect("\(error)".contains("isn't a Windows installer")) }
        #expect(!fresh.exists && !(temp.url / "installers/SteamSetup.exe.part").exists)
    }

    @Test func installedSteamIsSkippedAndSetAsProgram() throws {
        let (template, engine) = try findSikarugirFiles(files)
        _ = try createWrapper(template: template, engine: engine, app: app, name: "Test")
        temp.write("Apps/Test.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe", "MZ")
        #expect(try installSteam(app: app, installer: temp.url / "missing.exe", log: temp.url / "log") == "already installed")
        #expect(readPlist(app)?["Program Name and Path"] as? String == "/Program Files (x86)/Steam/steam.exe")
    }
}
